extends SceneTree

# The quiver has to lie on her right hip. It must not float behind her, and it must not sink into her or her clothes.
# Measured on the finished pose with different clothes and bodies, on foot and in the saddle, while she draws the bow.
# The clothes are measured without wind and cloth simulation. A ball gown billows up in the saddle, so it is only
# measured on foot.

## At the strap, between the tube and her clothes.
const MAX_GAP_M: float = 0.07
const MAX_SINK_M: float = 0.04
const HABIT: Dictionary = {
	"INNER_TOP": &"inner_01a_royal_jabot_poet", "MID_TOP": &"mid_01a_royal_brocade_corset", "OUTER_COAT": &"outer_03b_cropped_matador_bolero",
	"BOTTOM": &"bottom_02b_boxpleat_laced_skort", "LEGWEAR": &"leg_01b_twinbow_thigh_highs", "SHOES": &"shoe_01a_courser_buckled_boots",
}
# Name, other clothes than the riding habit, body
const CASES: Array[Array] = [
	["riding habit", {}, {}],
	["no jacket", {"OUTER_COAT": &"none"}, {}],
	["long coat", {"OUTER_COAT": &"outer_01a_open_cavalier_longcoat"}, {}],
	["trousers", {"BOTTOM": &"bottom_08a_swashbuckler_sash_trousers"}, {}],
	["ball gown", {"BOTTOM": &"bottom_01a_highlow_ballgown_skirt"}, {}],
	["curvy", {}, {"height_meters": 1.62, "stocky_slender": 0.15, "fat_mass": 0.92}],
	["strong and tall", {}, {"height_meters": 1.78, "muscle_mass": 0.92}],
	["small and slender", {}, {"height_meters": 1.48, "stocky_slender": -0.8}],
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
			var mount: MountCharacter = (load("res://scenes/entities/mount_character.tscn") as PackedScene).instantiate() as MountCharacter
			get_root().add_child(mount)
			mount.load_mount(load("res://data/mounts/%s.tres" % mount_id) as MountData)
			mount.attach_live_rider(pc)
		pc.equip_training_weapon(&"wooden_bow")
		var anim: PrincessAnimationController = pc.ensure_animation_controller()
		anim.is_mounted_mode = not mount_id.is_empty()
		anim.deterministic_clip_override = &"anim_mount_bow_parthian_aim_release" if anim.is_mounted_mode else &"anim_bow_aim_hold"
		anim.deterministic_clip_time_sec = anim.get_clip_length(anim.deterministic_clip_override) * 0.45
		for row: Array in CASES:
			if anim.is_mounted_mode and row[0] == "ball gown":
				continue
			var label: String = "%s, %s" % [row[0], "on foot" if mount_id.is_empty() else "in the saddle"]
			pc.apply_profile(_profile(row[1] as Dictionary, row[2] as Dictionary))
			for _i: int in range(12):
				await process_frame
			var gap: float = await _gap_at_the_strap(pc)
			var is_good: bool = gap <= MAX_GAP_M and gap >= -MAX_SINK_M
			print("[headless_quiver_verify] %s: %s, %.1f cm %s" % [
				"PASS" if is_good else "FAIL", label, absf(gap) * 100.0, "off her clothes" if gap >= 0.0 else "inside her clothes"
			])
			if not is_good:
				errors.append(label)
	print("[headless_quiver_verify] %s" % ("PASS: the quiver lies on her hip in all cases" if errors.is_empty() else "FAIL: " + "; ".join(errors)))
	quit(0 if errors.is_empty() else 1)


func _profile(clothes: Dictionary, body: Dictionary) -> PrincessProfile:
	var prof: PrincessProfile = PrincessProfile.new()
	for slot: String in HABIT:
		prof.set_equipped_item(slot, clothes.get(slot, HABIT[slot]) as StringName)
	for key: String in body:
		prof.set(key, body[key])
	return prof


## The finished pose can only be read while the skeleton reports it.
func _gap_at_the_strap(pc: PrincessCharacter) -> float:
	var skel: Skeleton3D = pc.appearance.get_skeleton()
	var found: Array[float] = []
	var on_pose: Callable = func() -> void:
		if found.is_empty():
			found.append(_measure(pc, skel))
	skel.skeleton_updated.connect(on_pose)
	while found.is_empty():
		await process_frame
	skel.skeleton_updated.disconnect(on_pose)
	return found[0]


func _measure(pc: PrincessCharacter, skel: Skeleton3D) -> float:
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
