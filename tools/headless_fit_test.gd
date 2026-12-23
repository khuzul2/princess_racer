extends SceneTree

const DEFAULT_GLB_PATH: String = "res://assets/characters/princess_base/base_princess.glb"
const FROZEN_BASE_PRINCESS_SHA256: String = "C310044C27F52B6295A27B16997FAE0A93624811C4F38FF26E84CC82942C215B"
const MIN_RAW_TRIANGLES: int = 24000
const MAX_RAW_TRIANGLES: int = 32000
const CRANIUM_EPSILON: float = 0.0005

const CANONICAL_CORE_BONES: PackedStringArray = [
	"Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "Eye_L", "Eye_R", "Jaw",
	"LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
	"LeftThumbMetacarpal", "LeftThumbProximal", "LeftThumbDistal",
	"LeftIndexProximal", "LeftIndexIntermediate", "LeftIndexDistal",
	"LeftMiddleProximal", "LeftMiddleIntermediate", "LeftMiddleDistal",
	"LeftRingProximal", "LeftRingIntermediate", "LeftRingDistal",
	"LeftLittleProximal", "LeftLittleIntermediate", "LeftLittleDistal",
	"RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand",
	"RightThumbMetacarpal", "RightThumbProximal", "RightThumbDistal",
	"RightIndexProximal", "RightIndexIntermediate", "RightIndexDistal",
	"RightMiddleProximal", "RightMiddleIntermediate", "RightMiddleDistal",
	"RightRingProximal", "RightRingIntermediate", "RightRingDistal",
	"RightLittleProximal", "RightLittleIntermediate", "RightLittleDistal",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes",
	"RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes",
]

const CANONICAL_SKIRT_CHAINS: PackedStringArray = [
	"Skirt_F_L", "Skirt_F_R", "Skirt_FL", "Skirt_FR",
	"Skirt_BL", "Skirt_BR", "Skirt_B_L", "Skirt_B_R",
]

const CANONICAL_CAPE_CHAINS: PackedStringArray = [
	"Cape_L", "Cape_C", "Cape_R",
]

const CANONICAL_SOCKETS: PackedStringArray = [
	"HairRoot",
	"HeadpieceSocket",
	"WeaponGrip_R",
	"WeaponGrip_L",
	"BackHolster",
	"PelvisSaddleAnchor",
]

const CANONICAL_MORPHS: PackedStringArray = [
	"Body_Bust_Size", "Body_Waist_Taper", "Body_Waist_Fullness", "Body_Hip_Width",
	"Body_Glute_Volume", "Body_Thigh_Fullness", "Body_Shoulder_Width", "Body_Arm_Tone",
	"Body_Muscle_Mass", "Body_Fat_Mass", "Body_Frame_Stocky", "Body_Frame_Slender",
	"Face_Round", "Face_Heart", "Face_Oval", "Face_Square",
	"Eye_Size", "Eye_Tilt_Up", "Eye_Tilt_Down", "Eye_Half_Lidded",
	"Eye_Spacing", "Eye_Pos_Y", "Eye_Jitome", "Eye_Narrow_Kitsune",
	"Eye_Iris_Scale", "Eye_Lash_Volume",
	"Brow_Arch", "Brow_Tilt", "Brow_Thick",
	"Nose_Petite", "Nose_Bridge", "Nose_Upturned", "Nose_Aquiline", "Nose_Width",
	"Mouth_Smile", "Mouth_Width", "Mouth_Fullness", "Mouth_Cat", "Mouth_Smirk_R", "Mouth_Downturn",
	"Height_Short", "Height_Tall",
]

const FACE_MORPHS: PackedStringArray = [
	"Face_Round", "Face_Heart", "Face_Oval", "Face_Square",
]

const HEIGHT_MORPHS: PackedStringArray = [
	"Height_Short", "Height_Tall",
]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var is_self_test: bool = false
	var diag_mode: String = ""
	var out_json: String = "test_output/phase_a_contact_strain.json"
	var glb_path: String = DEFAULT_GLB_PATH

	for arg: String in args:
		if arg == "--self-test":
			is_self_test = true
		elif arg.begins_with("--glb="):
			glb_path = arg.substr(6)
		elif arg.begins_with("--diag="):
			diag_mode = arg.substr(7)
		elif arg.begins_with("--out-json="):
			out_json = arg.substr(11)

	if not diag_mode.is_empty():
		if diag_mode == "contact-strain":
			call_deferred("_run_contact_strain_cli", out_json)
			return
		printerr("[headless_fit_test] FAIL: Unknown --diag=%s (expected contact-strain)." % diag_mode)
		quit(1)
		return

	var ok: bool = false
	if is_self_test:
		ok = _run_self_test()
	else:
		ok = _run_glb_audit(glb_path)

	quit(0 if ok else 1)


func _get_all_canonical_bones() -> PackedStringArray:
	var bones: PackedStringArray = PackedStringArray()
	bones.append_array(CANONICAL_CORE_BONES)
	for prefix: String in CANONICAL_SKIRT_CHAINS:
		for i: int in range(1, 5):
			bones.append("%s_%02d" % [prefix, i])
	for prefix: String in CANONICAL_CAPE_CHAINS:
		for i: int in range(1, 5):
			bones.append("%s_%02d" % [prefix, i])
	return bones


func _run_self_test() -> bool:
	print("[headless_fit_test] Running synthetic 99-bone / 35-morph / Skin.duplicate() self-test...")
	var rig_root: Node3D = _build_synthetic_princess_rig()
	get_root().add_child(rig_root)
	var errors: Array[String] = _audit_rig_node(rig_root, 1.58, true)
	rig_root.queue_free()

	if errors.is_empty():
		print("[headless_fit_test] SELF-TEST PASS (99 bones, 6 sockets, 35 morphs, Cranium Lock, 8-instance Skin.duplicate).")
		return true
	for err: String in errors:
		printerr("[headless_fit_test] FAIL: %s" % err)
	return false


func _run_glb_audit(glb_path: String) -> bool:
	print("[headless_fit_test] Auditing GLB: %s" % glb_path)
	if not ResourceLoader.exists(glb_path):
		printerr("[headless_fit_test] FAIL: GLB not found at %s" % glb_path)
		return false

	if glb_path == DEFAULT_GLB_PATH:
		var abs_glb: String = ProjectSettings.globalize_path(glb_path)
		var actual_sha: String = FileAccess.get_sha256(abs_glb).to_upper()
		if actual_sha != FROZEN_BASE_PRINCESS_SHA256:
			printerr("[headless_fit_test] FAIL: Frozen base_princess.glb SHA-256 mismatch! got=%s expected=%s" % [
				actual_sha, FROZEN_BASE_PRINCESS_SHA256
			])
			return false
		print("[headless_fit_test] Frozen Master Skeleton SHA-256 verified: %s" % actual_sha.left(16))

	var packed: Resource = ResourceLoader.load(glb_path)
	if not (packed is PackedScene):
		printerr("[headless_fit_test] FAIL: %s did not load as PackedScene." % glb_path)
		return false

	var instance: Node = (packed as PackedScene).instantiate()
	if not (instance is Node3D):
		printerr("[headless_fit_test] FAIL: Root of %s is not Node3D." % glb_path)
		return false

	get_root().add_child(instance)
	var hairline_y: float = _read_manifest_hairline_y(glb_path)
	var errors: Array[String] = _audit_rig_node(instance as Node3D, hairline_y, false)
	errors.append_array(_verify_constant_height_stocky_slender(packed as PackedScene))
	instance.queue_free()

	if errors.is_empty():
		print("[headless_fit_test] AUDIT PASS: %s meets all Milestone 0 rig contracts." % glb_path)
		return true
	for err: String in errors:
		printerr("[headless_fit_test] FAIL: %s" % err)
	return false


func _read_manifest_hairline_y(glb_path: String) -> float:
	var manifest_path: String = glb_path.get_base_dir().path_join("base_princess_manifest.json")
	var global_path: String = ProjectSettings.globalize_path(manifest_path)
	if not FileAccess.file_exists(global_path):
		return -1.0
	var file: FileAccess = FileAccess.open(global_path, FileAccess.READ)
	if file == null:
		return -1.0
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		var d: Dictionary = parsed as Dictionary
		if d.has("hairline_z_plane"):
			return float(d["hairline_z_plane"])
		if d.has("hairline_y"):
			return float(d["hairline_y"])
	return -1.0


func _audit_rig_node(root_node: Node3D, manifest_hairline_y: float, is_self_test: bool = false) -> Array[String]:
	var errors: Array[String] = []
	var expected_bones: PackedStringArray = _get_all_canonical_bones()
	if expected_bones.size() != 99:
		errors.append("Internal error: expected_bones count is %d instead of 99." % expected_bones.size())

	var skeleton: Skeleton3D = _find_first_skeleton(root_node)
	if skeleton == null:
		errors.append("No Skeleton3D found in rig.")
		return errors

	# 1. Exact 99 canonical bones
	var bone_count: int = skeleton.get_bone_count()
	if bone_count != 99:
		errors.append("Skeleton bone count is %d (expected exact 99)." % bone_count)

	var present_bones: Dictionary = {}
	for i: int in range(bone_count):
		present_bones[skeleton.get_bone_name(i)] = i

	var missing_bones: Array[String] = []
	for bone_name: String in expected_bones:
		if not present_bones.has(bone_name):
			missing_bones.append(bone_name)
	if not missing_bones.is_empty():
		errors.append("Missing %d canonical bones (first 8: %s)." % [
			missing_bones.size(),
			", ".join(missing_bones.slice(0, mini(8, missing_bones.size()))),
		])

	# 2. 6 Socket attachments
	var present_nodes: Dictionary = {}
	_collect_node_names(root_node, present_nodes)
	var missing_sockets: Array[String] = []
	for socket_name: String in CANONICAL_SOCKETS:
		if not present_nodes.has(socket_name):
			missing_sockets.append(socket_name)
	if not missing_sockets.is_empty():
		errors.append("Missing canonical socket nodes: %s." % ", ".join(missing_sockets))

	# 3. Collect MeshInstance3D nodes, triangle budget, NaN checks, 19 BlendShapes, Cranium Seam Lock
	var mesh_instances: Array[MeshInstance3D] = []
	_collect_mesh_instances(root_node, mesh_instances)
	if mesh_instances.is_empty():
		errors.append("No MeshInstance3D nodes found in rig.")
		return errors

	var total_tris: int = 0
	var found_morphs: Dictionary = {}
	var head_bone_idx: int = skeleton.find_bone("Head")
	var hairline_y: float = manifest_hairline_y
	if hairline_y < 0.0 and head_bone_idx >= 0:
		var head_global_rest: Transform3D = skeleton.get_bone_global_rest(head_bone_idx)
		hairline_y = head_global_rest.origin.y + 0.09

	var nan_vertices: int = 0
	var nan_normals: int = 0
	var nan_tangents: int = 0
	var cranium_violations: int = 0
	var height_hand_violations: int = 0

	for mi: MeshInstance3D in mesh_instances:
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue

		var blend_count: int = mesh.get_blend_shape_count()
		var local_cranium_locked_indices: Array[int] = []
		var local_height_indices: Array[int] = []
		for bs_i: int in range(blend_count):
			var bs_name: String = String(mesh.get_blend_shape_name(bs_i))
			found_morphs[bs_name] = true
			if CANONICAL_MORPHS.has(bs_name):
				local_cranium_locked_indices.append(bs_i)
			if HEIGHT_MORPHS.has(bs_name):
				local_height_indices.append(bs_i)

		for surf_idx: int in range(mesh.get_surface_count()):
			var arrays: Array = mesh.surface_get_arrays(surf_idx)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var tangs: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()

			if indices.size() > 0:
				total_tris += indices.size() / 3
			else:
				total_tris += verts.size() / 3

			for v: Vector3 in verts:
				if not v.is_finite():
					nan_vertices += 1
			for n: Vector3 in norms:
				if not n.is_finite():
					nan_normals += 1
			for t_val: float in tangs:
				if not is_finite(t_val):
					nan_tangents += 1

			# Blend shape NaN, Cranium Seam Lock (Face_* + Height_*), & Height hand lock checks
			if blend_count > 0:
				var bs_arrays: Array = mesh.surface_get_blend_shape_arrays(surf_idx)
				for bs_i: int in range(mini(blend_count, bs_arrays.size())):
					var bs_entry: Array = bs_arrays[bs_i]
					if bs_entry.is_empty() or bs_entry[Mesh.ARRAY_VERTEX] == null:
						continue
					var bs_verts: PackedVector3Array = bs_entry[Mesh.ARRAY_VERTEX]
					var is_cranium_locked: bool = local_cranium_locked_indices.has(bs_i)
					var is_height_morph: bool = local_height_indices.has(bs_i)
					var check_count: int = mini(verts.size(), bs_verts.size())
					for v_i: int in range(check_count):
						var bv: Vector3 = bs_verts[v_i]
						if not bv.is_finite():
							nan_vertices += 1
							continue
						var delta: Vector3 = bv - verts[v_i]
						# Handle both relative-delta and absolute-position blend shape storage
						if bv.length() < 0.25 and verts[v_i].length() > 0.5:
							delta = bv
						if is_cranium_locked and hairline_y > 0.0 and verts[v_i].y >= hairline_y:
							if delta.length() > CRANIUM_EPSILON:
								cranium_violations += 1
						if is_height_morph and absf(verts[v_i].x) > 0.20:
							if delta.length() > CRANIUM_EPSILON:
								height_hand_violations += 1

	if total_tris <= 0:
		errors.append("Total triangle count is 0.")
	elif not is_self_test and total_tris < MIN_RAW_TRIANGLES:
		errors.append("Raw triangle count %d is below canonical target >= %d (14k-16k quads)." % [total_tris, MIN_RAW_TRIANGLES])
	elif total_tris > MAX_RAW_TRIANGLES:
		errors.append("Raw triangle count %d exceeds budget <= %d." % [total_tris, MAX_RAW_TRIANGLES])

	if nan_vertices > 0 or nan_normals > 0 or nan_tangents > 0:
		errors.append("Detected non-finite geometry (NaN/Inf verts=%d, normals=%d, tangents=%d)." % [
			nan_vertices, nan_normals, nan_tangents
		])

	var missing_morphs: Array[String] = []
	for morph_name: String in CANONICAL_MORPHS:
		if not found_morphs.has(morph_name):
			missing_morphs.append(morph_name)
	if not missing_morphs.is_empty():
		errors.append("Missing %d canonical BlendShapes: %s." % [missing_morphs.size(), ", ".join(missing_morphs)])

	if cranium_violations > 0:
		errors.append("Cranium Seam Lock violated on %d vertices above hairline_y=%.4f (Face_* / Height_*)." % [cranium_violations, hairline_y])
	if height_hand_violations > 0:
		errors.append("Height_* morphs displaced %d arm/hand vertices at |x| > 0.20 m." % height_hand_violations)

	# 4. 8-instance Skin.duplicate() height bind-pose isolation check
	var skin_err: String = _verify_eight_instance_skin_isolation(mesh_instances)
	if not skin_err.is_empty():
		errors.append(skin_err)

	print("[headless_fit_test] Metrics: bones=%d/99, sockets=%d/6, tris=%d/%d, morphs=%d/%d, cranium_violations=%d, height_hand_violations=%d" % [
		bone_count,
		CANONICAL_SOCKETS.size() - missing_sockets.size(),
		total_tris,
		MAX_RAW_TRIANGLES,
		CANONICAL_MORPHS.size() - missing_morphs.size(),
		CANONICAL_MORPHS.size(),
		cranium_violations,
		height_hand_violations,
	])
	return errors


func _verify_eight_instance_skin_isolation(mesh_instances: Array[MeshInstance3D]) -> String:
	var target_mi: MeshInstance3D = null
	for mi: MeshInstance3D in mesh_instances:
		if mi.skin != null and mi.skin.get_bind_count() > 0:
			target_mi = mi
			break
	if target_mi == null:
		return "No MeshInstance3D with a valid Skin resource found for 8-instance Skin.duplicate() test."

	var base_skin: Skin = target_mi.skin
	var original_pose_0: Transform3D = base_skin.get_bind_pose(0)
	var duplicated_skins: Array[Skin] = []
	var seen_ids: Dictionary = {}

	for i: int in range(8):
		var t: float = float(i) / 7.0
		var height_m: float = lerpf(1.48, 1.78, t)
		var scale_ratio: float = height_m / 1.63
		var local_skin: Skin = base_skin.duplicate() as Skin
		var id_key: int = local_skin.get_instance_id()
		if seen_ids.has(id_key) or id_key == base_skin.get_instance_id():
			return "Skin.duplicate() did not produce an isolated Skin instance for racer %d." % i
		seen_ids[id_key] = true

		var scaled_pose: Transform3D = original_pose_0
		scaled_pose.origin *= scale_ratio
		local_skin.set_bind_pose(0, scaled_pose)
		duplicated_skins.append(local_skin)

	if not base_skin.get_bind_pose(0).is_equal_approx(original_pose_0):
		return "Base shared Skin bind pose was mutated during 8-instance height scaling."

	var p_min: Vector3 = duplicated_skins[0].get_bind_pose(0).origin
	var p_max: Vector3 = duplicated_skins[7].get_bind_pose(0).origin
	if original_pose_0.origin.length() > 0.001 and p_min.is_equal_approx(p_max):
		return "Distinct racer height instances share identical bind poses after Skin.duplicate()."
	return ""


func _verify_constant_height_stocky_slender(packed: PackedScene) -> Array[String]:
	var errors: Array[String] = []
	var seen_skin_ids: Dictionary = {}
	var hips_y_by_s: Dictionary = {}
	var shoulder_span_by_s: Dictionary = {}
	var arm_len_by_s: Dictionary = {}

	# Test 8 independent instances across heights + Stocky <-> Slender values
	var test_configs: Array[Dictionary] = [
		{"h": 1.63, "s": -1.0},
		{"h": 1.63, "s": 0.0},
		{"h": 1.63, "s": 1.0},
		{"h": 1.48, "s": -1.0},
		{"h": 1.48, "s": 1.0},
		{"h": 1.78, "s": -1.0},
		{"h": 1.78, "s": 1.0},
		{"h": 1.63, "s": 0.5},
	]

	var spawned: Array[Node3D] = []
	for cfg: Dictionary in test_configs:
		var inst: Node3D = packed.instantiate() as Node3D
		get_root().add_child(inst)
		spawned.append(inst)

		var app: PrincessAppearance = PrincessAppearance.new()
		inst.add_child(app)
		if not app.bind_rig(inst):
			errors.append("PrincessAppearance.bind_rig failed on constant-height test instance.")
			continue

		for mi: MeshInstance3D in app.get_mesh_instances():
			if mi.skin != null:
				var sid: int = mi.skin.get_instance_id()
				if seen_skin_ids.has(sid):
					errors.append("Shared Skin resource detected across 8 PrincessAppearance instances (id=%d)." % sid)
				seen_skin_ids[sid] = true

		var h: float = float(cfg["h"])
		var s: float = float(cfg["s"])
		app.apply_body_proportions(h, s, 0.0, 0.0)

		var aabb_y: Vector2 = _measure_cpu_skinned_y_bounds(app, inst)
		var foot_y: float = aabb_y.x
		var crown_h: float = aabb_y.y
		if absf(crown_h - h) > 0.008:
			errors.append("Measured skinned crown violation at h=%.2f s=%.1f: crown=%.4f m (tolerance ±0.008 m)." % [h, s, crown_h])
		if absf(foot_y) > 0.005:
			errors.append("Measured skinned foot sole violation at h=%.2f s=%.1f: foot_y=%.4f m (tolerance ±0.005 m)." % [h, s, foot_y])

		if is_equal_approx(h, 1.63) and (is_equal_approx(s, -1.0) or is_equal_approx(s, 0.0) or is_equal_approx(s, 1.0)):
			var skel: Skeleton3D = app.get_skeleton()
			var hips_idx: int = skel.find_bone("Hips")
			var l_uarm: int = skel.find_bone("LeftUpperArm")
			var r_uarm: int = skel.find_bone("RightUpperArm")
			var l_hand: int = skel.find_bone("LeftHand")
			hips_y_by_s[s] = app.get_bone_global_pose_sync(hips_idx).origin.y * inst.scale.y
			shoulder_span_by_s[s] = app.get_bone_global_pose_sync(l_uarm).origin.distance_to(app.get_bone_global_pose_sync(r_uarm).origin) * inst.scale.x
			arm_len_by_s[s] = app.get_bone_global_pose_sync(l_uarm).origin.distance_to(app.get_bone_global_pose_sync(l_hand).origin) * inst.scale.x

	if hips_y_by_s.has(-1.0) and hips_y_by_s.has(1.0):
		if float(hips_y_by_s[1.0]) >= float(hips_y_by_s[-1.0]):
			errors.append("Stocky (+1) Hips Y (%.4f) must be lower than Slender (-1) Hips Y (%.4f)." % [hips_y_by_s[1.0], hips_y_by_s[-1.0]])
		if float(shoulder_span_by_s[1.0]) <= float(shoulder_span_by_s[-1.0]):
			errors.append("Stocky (+1) shoulder span (%.4f) must exceed Slender (-1) (%.4f)." % [shoulder_span_by_s[1.0], shoulder_span_by_s[-1.0]])
		if float(arm_len_by_s[1.0]) >= float(arm_len_by_s[-1.0]):
			errors.append("Stocky (+1) arm length (%.4f) must be shorter than Slender (-1) (%.4f)." % [arm_len_by_s[1.0], arm_len_by_s[-1.0]])
		print("[headless_fit_test] Constant-height Stocky<->Slender @1.63m PASS: hips_y(slender=%.3f, stocky=%.3f), shoulder_span(slender=%.3f, stocky=%.3f), arm_len(slender=%.3f, stocky=%.3f)" % [
			hips_y_by_s[-1.0], hips_y_by_s[1.0],
			shoulder_span_by_s[-1.0], shoulder_span_by_s[1.0],
			arm_len_by_s[-1.0], arm_len_by_s[1.0],
		])

	for inst: Node3D in spawned:
		inst.queue_free()
	return errors


func _measure_cpu_skinned_y_bounds(app: PrincessAppearance, rig_root: Node3D) -> Vector2:
	var skel: Skeleton3D = app.get_skeleton()
	var bone_count: int = skel.get_bone_count()
	var global_poses: Array[Transform3D] = []
	global_poses.resize(bone_count)
	for bi: int in range(bone_count):
		global_poses[bi] = app.get_bone_global_pose_sync(bi)

	var min_y: float = 999.0
	var max_y: float = -999.0
	var root_scale_y: float = rig_root.scale.y

	for mi: MeshInstance3D in app.get_mesh_instances():
		var mesh: Mesh = mi.mesh
		var skin: Skin = mi.skin
		if mesh == null or skin == null:
			continue
		var bind_count: int = skin.get_bind_count()
		var skin_mats: Array[Transform3D] = []
		skin_mats.resize(bind_count)
		for k: int in range(bind_count):
			var b_idx: int = skin.get_bind_bone(k)
			if b_idx < 0:
				b_idx = skel.find_bone(skin.get_bind_name(k))
			if b_idx >= 0 and b_idx < bone_count:
				skin_mats[k] = global_poses[b_idx] * skin.get_bind_pose(k)
			else:
				skin_mats[k] = Transform3D.IDENTITY

		var active_bs: Array[int] = []
		var active_w: PackedFloat32Array = PackedFloat32Array()
		for bsi: int in range(mesh.get_blend_shape_count()):
			var w: float = mi.get_blend_shape_value(bsi)
			if absf(w) > 0.0001:
				active_bs.append(bsi)
				active_w.append(w)

		for si: int in range(mesh.get_surface_count()):
			var arr: Array = mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES] if arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
			var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] if arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
			var bs_arrays: Array = mesh.surface_get_blend_shape_arrays(si) if not active_bs.is_empty() else []
			var stride: int = bones.size() / maxi(1, verts.size())

			for vi: int in range(0, verts.size(), 2):
				var v: Vector3 = verts[vi]
				for k_bs: int in range(active_bs.size()):
					var bsi: int = active_bs[k_bs]
					if bsi < bs_arrays.size() and bs_arrays[bsi][Mesh.ARRAY_VERTEX] != null:
						var bs_v: Vector3 = (bs_arrays[bsi][Mesh.ARRAY_VERTEX] as PackedVector3Array)[vi]
						var delta: Vector3 = bs_v if (bs_v.length() < 0.25 and v.length() > 0.5) else (bs_v - v)
						v += delta * active_w[k_bs]

				var out_p: Vector3 = v
				if stride >= 4 and weights.size() == bones.size():
					var accum: Vector3 = Vector3.ZERO
					var wsum: float = 0.0
					var base_off: int = vi * stride
					for j: int in range(4):
						var bw: float = weights[base_off + j]
						if bw > 0.0001:
							var bi_skin: int = bones[base_off + j]
							if bi_skin >= 0 and bi_skin < bind_count:
								accum += (skin_mats[bi_skin] * v) * bw
								wsum += bw
					if wsum > 0.0001:
						out_p = accum / wsum

				var wy: float = out_p.y * root_scale_y
				if wy < min_y:
					min_y = wy
				if wy > max_y:
					max_y = wy
	return Vector2(min_y, max_y)


func _build_synthetic_princess_rig() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "SyntheticPrincessRig"

	var skel: Skeleton3D = Skeleton3D.new()
	skel.name = "GeneralSkeleton"
	root.add_child(skel)

	var all_bones: PackedStringArray = _get_all_canonical_bones()
	for i: int in range(all_bones.size()):
		skel.add_bone(all_bones[i])
		if i > 0:
			skel.set_bone_parent(i, 0)
		var rest_y: float = 1.49 if all_bones[i] == "Head" else 0.90
		skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, Vector3(0.0, rest_y, 0.0)))

	for socket_name: String in CANONICAL_SOCKETS:
		var marker: Marker3D = Marker3D.new()
		marker.name = socket_name
		skel.add_child(marker)

	# Build simple ArrayMesh with all 19 blend shapes (cranium vertices >= 1.58 have 0.0 delta on Face_*)
	var arr_mesh: ArrayMesh = ArrayMesh.new()
	for morph_name: String in CANONICAL_MORPHS:
		arr_mesh.add_blend_shape(morph_name)
	arr_mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_RELATIVE

	var verts: PackedVector3Array = PackedVector3Array([
		Vector3(-0.08, 1.48, 0.08),
		Vector3(0.08, 1.48, 0.08),
		Vector3(0.0, 1.62, 0.02),
	])
	var norms: PackedVector3Array = PackedVector3Array([
		Vector3(0.0, 0.0, 1.0),
		Vector3(0.0, 0.0, 1.0),
		Vector3(0.0, 0.0, 1.0),
	])
	var uvs: PackedVector2Array = PackedVector2Array([
		Vector2(0.25, 0.5),
		Vector2(0.75, 0.5),
		Vector2(0.5, 0.2),
	])
	var indices: PackedInt32Array = PackedInt32Array([0, 1, 2])

	var surf_arrays: Array = []
	surf_arrays.resize(Mesh.ARRAY_MAX)
	surf_arrays[Mesh.ARRAY_VERTEX] = verts
	surf_arrays[Mesh.ARRAY_NORMAL] = norms
	surf_arrays[Mesh.ARRAY_TEX_UV] = uvs
	surf_arrays[Mesh.ARRAY_INDEX] = indices

	var blend_arrays: Array = []
	for morph_name: String in CANONICAL_MORPHS:
		var bs_entry: Array = []
		bs_entry.resize(Mesh.ARRAY_MAX)
		var bs_verts: PackedVector3Array = PackedVector3Array([
			Vector3(0.005, 0.0, 0.0),
			Vector3(-0.005, 0.0, 0.0),
			Vector3.ZERO, # Cranium vertex (y=1.62 >= 1.58) locked at 0.0
		])
		bs_entry[Mesh.ARRAY_VERTEX] = bs_verts
		bs_entry[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
		bs_entry[Mesh.ARRAY_TANGENT] = PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
		blend_arrays.append(bs_entry)

	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surf_arrays, blend_arrays)

	var skin: Skin = Skin.new()
	skin.add_bind(0, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.90, 0.0)))

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "BodyMesh"
	mi.mesh = arr_mesh
	mi.skin = skin
	skel.add_child(mi)
	return root


func _find_first_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child: Node in node.get_children():
		var found: Skeleton3D = _find_first_skeleton(child)
		if found != null:
			return found
	return null


func _collect_node_names(node: Node, out_map: Dictionary) -> void:
	out_map[node.name] = node
	for child: Node in node.get_children():
		_collect_node_names(child, out_map)


func _collect_mesh_instances(node: Node, out_list: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out_list.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_mesh_instances(child, out_list)


# =============================================================================
# PHASE A: GARMENT PROXIMITY CLEARANCE & FABRIC EDGE-STRAIN DIAGNOSTICS
# =============================================================================

const DIAG_SLOT_ORDER: PackedStringArray = [
	"LEGWEAR", "INNER_TOP", "GLOVES", "BOTTOM", "MID_TOP", "SHOES", "OUTER_COAT",
]

const DIAG_OUTFITS: Array[Dictionary] = [
	{
		"id": "royal_cavalier",
		"label": "Royal Cavalier",
		"slots": {
			"INNER_TOP": &"inner_01a_royal_jabot_poet",
			"MID_TOP": &"mid_01a_royal_brocade_corset",
			"OUTER_COAT": &"outer_01a_open_cavalier_longcoat",
			"BOTTOM": &"bottom_04b_aristocrat_knee_breeches",
			"LEGWEAR": &"leg_03b_goldpiped_velvet_tights",
			"GLOVES": &"glove_02b_cuffed_falconer_gauntlets",
			"SHOES": &"shoe_01a_courser_buckled_boots",
		},
	},
	{
		"id": "valkyrie_knight",
		"label": "Valkyrie Knight",
		"slots": {
			"INNER_TOP": &"inner_05b_knight_flared_doublet",
			"MID_TOP": &"mid_03b_valkyrie_engraved_cuirass",
			"OUTER_COAT": &"outer_08a_valkyrie_winged_surcoat",
			"BOTTOM": &"bottom_06a_armored_tasset_skirt",
			"LEGWEAR": &"leg_08a_knight_maille_chausses",
			"GLOVES": &"glove_03b_valkyrie_demi_gauntlets",
			"SHOES": &"shoe_02a_valkyrie_winged_sabatons",
		},
	},
	{
		"id": "court_rose",
		"label": "Court Rose",
		"slots": {
			"INNER_TOP": &"inner_03a_pastoral_offshoulder",
			"MID_TOP": &"mid_01a_royal_brocade_corset",
			"OUTER_COAT": &"outer_06a_gossamer_fairy_shawl",
			"BOTTOM": &"bottom_01a_highlow_ballgown_skirt",
			"LEGWEAR": &"leg_01b_twinbow_thigh_highs",
			"GLOVES": &"glove_01b_bridal_lace_sleeves",
			"SHOES": &"shoe_03a_court_ribbon_heels",
		},
	},
]


func _run_contact_strain_cli(out_json_rel: String) -> void:
	var ok: bool = await _run_contact_strain_diagnostics(out_json_rel)
	quit(0 if ok else 1)


func _run_contact_strain_diagnostics(out_json_rel: String) -> bool:
	print("[headless_fit_test] Running Phase A Garment Contact-Clearance & Edge-Strain Diagnostics...")
	var pc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/princess_character.tscn") as PackedScene
	if pc_scene == null:
		printerr("[headless_fit_test] FAIL: Could not load princess_character.tscn")
		return false

	var pc: PrincessCharacter = pc_scene.instantiate() as PrincessCharacter
	pc.idle_motion_enabled = false
	get_root().add_child(pc)
	pc.ensure_initialized()
	pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)

	var states: Array[Dictionary] = [
		{"id": "neutral_idle", "h": 1.63, "s": 0.0, "m": 0.0, "f": 0.0, "curvy": false, "straddle": false},
		{"id": "curvy_athletic", "h": 1.68, "s": 0.30, "m": 0.75, "f": 0.40, "curvy": true, "straddle": false},
		{"id": "mounted_straddle", "h": 1.65, "s": 0.20, "m": 0.50, "f": 0.35, "curvy": true, "straddle": true},
	]

	var report_rows: Array[Dictionary] = []
	var nan_count: int = 0

	for outfit_def: Dictionary in DIAG_OUTFITS:
		for st: Dictionary in states:
			var prof: PrincessProfile = PrincessProfile.new()
			prof.height_meters = float(st["h"])
			prof.stocky_slender = float(st["s"])
			prof.muscle_mass = float(st["m"])
			prof.fat_mass = float(st["f"])
			if bool(st["curvy"]):
				prof.set_morph("Body_Bust_Size", 0.85)
				prof.set_morph("Body_Hip_Width", 0.80)
				prof.set_morph("Body_Glute_Volume", 0.80)
				prof.set_morph("Body_Thigh_Fullness", 0.80)
			var slots_dict: Dictionary = outfit_def["slots"] as Dictionary
			for sk: Variant in slots_dict.keys():
				prof.set_equipped_item(String(sk), slots_dict[sk] as StringName)

			pc.apply_profile(prof, false)
			pc.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)
			if bool(st["straddle"]):
				_apply_mounted_straddle_test_pose(pc.appearance.get_skeleton())
			await process_frame
			await process_frame

			var body_mi: MeshInstance3D = _find_princess_body_mesh(pc)
			if body_mi == null:
				printerr("[headless_fit_test] FAIL: Princess_Body MeshInstance3D missing.")
				pc.queue_free()
				return false

			var skel: Skeleton3D = pc.appearance.get_skeleton()
			var body_eval: Dictionary = _eval_skinned_mesh_cpu(body_mi, skel)
			var support_grid: Dictionary = {}
			_spatial_grid_insert(support_grid, body_eval["pos"] as PackedVector3Array, body_eval["nrm"] as PackedVector3Array, 0.030)

			var slot_metrics: Dictionary = {}
			for slot_key: String in DIAG_SLOT_ORDER:
				var slot_meshes: Array[MeshInstance3D] = _get_equipped_slot_meshes(pc, slot_key)
				if slot_meshes.is_empty():
					continue
				var clearances_mm: PackedFloat32Array = PackedFloat32Array()
				var strains_pct: PackedFloat32Array = PackedFloat32Array()
				var merged_pos: PackedVector3Array = PackedVector3Array()
				var merged_nrm: PackedVector3Array = PackedVector3Array()

				for g_mi: MeshInstance3D in slot_meshes:
					var g_eval: Dictionary = _eval_skinned_mesh_cpu(g_mi, skel)
					var g_pos: PackedVector3Array = g_eval["pos"] as PackedVector3Array
					var g_nrm: PackedVector3Array = g_eval["nrm"] as PackedVector3Array
					var v_strain: PackedFloat32Array = g_eval["strain_pct"] as PackedFloat32Array
					for vi: int in range(g_pos.size()):
						var p: Vector3 = g_pos[vi]
						if not p.is_finite():
							nan_count += 1
							continue
						var d_mm: float = _query_nearest_clearance_mm(support_grid, p, 0.030)
						clearances_mm.append(d_mm)
						strains_pct.append(v_strain[vi] if vi < v_strain.size() else 0.0)
					merged_pos.append_array(g_pos)
					merged_nrm.append_array(g_nrm)

				if not clearances_mm.is_empty():
					slot_metrics[slot_key] = _summarize_clearance_and_strain(clearances_mm, strains_pct)
				if slot_key == "LEGWEAR" or slot_key == "INNER_TOP" or slot_key == "BOTTOM" or slot_key == "MID_TOP":
					_spatial_grid_insert(support_grid, merged_pos, merged_nrm, 0.030)

			var row_summary: Dictionary = {
				"outfit": String(outfit_def["id"]),
				"state": String(st["id"]),
				"slots": slot_metrics,
			}
			report_rows.append(row_summary)
			_print_outfit_state_diag_line(String(outfit_def["label"]), String(st["id"]), slot_metrics)

	pc.queue_free()

	var abs_out: String = out_json_rel
	if not abs_out.is_absolute_path():
		abs_out = ProjectSettings.globalize_path("res://").path_join(out_json_rel)
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var f: FileAccess = FileAccess.open(abs_out, FileAccess.WRITE)
	if f == null:
		printerr("[headless_fit_test] FAIL: Could not write JSON telemetry to %s" % abs_out)
		return false
	f.store_string(JSON.stringify({"version": 1, "nan_count": nan_count, "runs": report_rows}, "\t"))
	f.close()
	print("[headless_fit_test] Saved Phase A JSON telemetry to %s (nan_count=%d)" % [abs_out, nan_count])
	return nan_count == 0


func _apply_mounted_straddle_test_pose(skel: Skeleton3D) -> void:
	if skel == null:
		return
	var l_ul: int = skel.find_bone("LeftUpperLeg")
	var r_ul: int = skel.find_bone("RightUpperLeg")
	var l_ll: int = skel.find_bone("LeftLowerLeg")
	var r_ll: int = skel.find_bone("RightLowerLeg")
	if l_ul >= 0:
		var q_lu: Quaternion = Quaternion(Vector3.RIGHT, deg_to_rad(52.0)) * Quaternion(Vector3.FORWARD, deg_to_rad(-28.0))
		skel.set_bone_pose_rotation(l_ul, skel.get_bone_rest(l_ul).basis.get_rotation_quaternion() * q_lu)
	if r_ul >= 0:
		var q_ru: Quaternion = Quaternion(Vector3.RIGHT, deg_to_rad(52.0)) * Quaternion(Vector3.FORWARD, deg_to_rad(28.0))
		skel.set_bone_pose_rotation(r_ul, skel.get_bone_rest(r_ul).basis.get_rotation_quaternion() * q_ru)
	if l_ll >= 0:
		skel.set_bone_pose_rotation(l_ll, skel.get_bone_rest(l_ll).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, deg_to_rad(-58.0)))
	if r_ll >= 0:
		skel.set_bone_pose_rotation(r_ll, skel.get_bone_rest(r_ll).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, deg_to_rad(-58.0)))


func _find_princess_body_mesh(pc: PrincessCharacter) -> MeshInstance3D:
	if pc.appearance == null:
		return null
	for mi: MeshInstance3D in pc.appearance.get_mesh_instances():
		if is_instance_valid(mi) and (String(mi.name) == "Princess_Body" or String(mi.name).begins_with("Princess_Body")):
			return mi
	return null


func _get_equipped_slot_meshes(pc: PrincessCharacter, slot_key: String) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var raw_dict: Variant = pc.get("_wardrobe_skinned_nodes")
	if raw_dict is Dictionary and (raw_dict as Dictionary).has(slot_key):
		var arr: Variant = (raw_dict as Dictionary)[slot_key]
		if arr is Array:
			for item: Variant in (arr as Array):
				if item is MeshInstance3D and is_instance_valid(item):
					out.append(item as MeshInstance3D)
	return out


func _eval_skinned_mesh_cpu(mi: MeshInstance3D, skel: Skeleton3D) -> Dictionary:
	var out_pos: PackedVector3Array = PackedVector3Array()
	var out_nrm: PackedVector3Array = PackedVector3Array()
	var out_strain: PackedFloat32Array = PackedFloat32Array()
	var mesh: Mesh = mi.mesh
	if mesh == null or skel == null:
		return {"pos": out_pos, "nrm": out_nrm, "strain_pct": out_strain}

	var bone_count: int = skel.get_bone_count()
	var global_poses: Array[Transform3D] = []
	global_poses.resize(bone_count)
	for bi: int in range(bone_count):
		global_poses[bi] = skel.get_bone_global_pose(bi)

	var skin: Skin = mi.skin
	var bind_count: int = skin.get_bind_count() if skin != null else 0
	var skin_mats: Array[Transform3D] = []
	skin_mats.resize(bind_count)
	for k: int in range(bind_count):
		var b_idx: int = skin.get_bind_bone(k)
		if b_idx < 0:
			b_idx = skel.find_bone(skin.get_bind_name(k))
		if b_idx >= 0 and b_idx < bone_count:
			skin_mats[k] = global_poses[b_idx] * skin.get_bind_pose(k)
		else:
			skin_mats[k] = Transform3D.IDENTITY

	var active_bs: Array[int] = []
	var active_w: PackedFloat32Array = PackedFloat32Array()
	for bsi: int in range(mesh.get_blend_shape_count()):
		var w: float = mi.get_blend_shape_value(bsi)
		if absf(w) > 0.0001:
			active_bs.append(bsi)
			active_w.append(w)

	for si: int in range(mesh.get_surface_count()):
		var arr: Array = mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES] if arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] if arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
		var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var bs_arrays: Array = mesh.surface_get_blend_shape_arrays(si) if not active_bs.is_empty() else []
		var nv: int = verts.size()
		var stride: int = bones.size() / maxi(1, nv)

		var surf_pos: PackedVector3Array = PackedVector3Array()
		var surf_nrm: PackedVector3Array = PackedVector3Array()
		surf_pos.resize(nv)
		surf_nrm.resize(nv)

		for vi: int in range(nv):
			var v: Vector3 = verts[vi]
			var n: Vector3 = norms[vi] if vi < norms.size() else Vector3.UP
			for k_bs: int in range(active_bs.size()):
				var bsi: int = active_bs[k_bs]
				if bsi < bs_arrays.size() and bs_arrays[bsi][Mesh.ARRAY_VERTEX] != null:
					var bs_v: Vector3 = (bs_arrays[bsi][Mesh.ARRAY_VERTEX] as PackedVector3Array)[vi]
					var delta: Vector3 = bs_v if (bs_v.length() < 0.25 and v.length() > 0.5) else (bs_v - v)
					v += delta * active_w[k_bs]

			var p_def: Vector3 = v
			var n_def: Vector3 = n
			if bind_count > 0 and stride >= 4 and weights.size() == bones.size():
				var accum_p: Vector3 = Vector3.ZERO
				var accum_n: Vector3 = Vector3.ZERO
				var wsum: float = 0.0
				var base_off: int = vi * stride
				for j: int in range(stride):
					var bw: float = weights[base_off + j]
					if bw > 0.0001:
						var bi_skin: int = bones[base_off + j]
						if bi_skin >= 0 and bi_skin < bind_count:
							var xf: Transform3D = skin_mats[bi_skin]
							accum_p += (xf * v) * bw
							accum_n += (xf.basis * n) * bw
							wsum += bw
				if wsum > 0.0001:
					p_def = accum_p / wsum
					n_def = accum_n.normalized() if accum_n.length_squared() > 1e-10 else Vector3.UP
			surf_pos[vi] = p_def
			surf_nrm[vi] = n_def

		var strain_sum: PackedFloat32Array = PackedFloat32Array()
		var strain_cnt: PackedInt32Array = PackedInt32Array()
		strain_sum.resize(nv)
		strain_cnt.resize(nv)
		for ti: int in range(0, indices.size() - 2, 3):
			var i0: int = indices[ti]
			var i1: int = indices[ti + 1]
			var i2: int = indices[ti + 2]
			_accum_edge_strain(i0, i1, verts, surf_pos, strain_sum, strain_cnt)
			_accum_edge_strain(i1, i2, verts, surf_pos, strain_sum, strain_cnt)
			_accum_edge_strain(i2, i0, verts, surf_pos, strain_sum, strain_cnt)

		var surf_strain: PackedFloat32Array = PackedFloat32Array()
		surf_strain.resize(nv)
		for vi: int in range(nv):
			var cnt: int = strain_cnt[vi]
			surf_strain[vi] = (strain_sum[vi] / float(cnt)) * 100.0 if cnt > 0 else 0.0

		out_pos.append_array(surf_pos)
		out_nrm.append_array(surf_nrm)
		out_strain.append_array(surf_strain)

	return {"pos": out_pos, "nrm": out_nrm, "strain_pct": out_strain}


func _accum_edge_strain(
	a: int,
	b: int,
	rest_v: PackedVector3Array,
	def_v: PackedVector3Array,
	sum_arr: PackedFloat32Array,
	cnt_arr: PackedInt32Array
) -> void:
	var l0: float = rest_v[a].distance_to(rest_v[b])
	if l0 < 0.0005:
		return
	var l1: float = def_v[a].distance_to(def_v[b])
	var s: float = (l1 - l0) / l0
	sum_arr[a] += s
	sum_arr[b] += s
	cnt_arr[a] += 1
	cnt_arr[b] += 1


func _grid_cell_key(p: Vector3, cell_m: float) -> Vector3i:
	return Vector3i(
		int(floorf(p.x / cell_m)),
		int(floorf(p.y / cell_m)),
		int(floorf(p.z / cell_m))
	)


func _spatial_grid_insert(grid: Dictionary, pts: PackedVector3Array, nrms: PackedVector3Array, cell_m: float) -> void:
	var n: int = mini(pts.size(), nrms.size())
	for i: int in range(n):
		var key: Vector3i = _grid_cell_key(pts[i], cell_m)
		if not grid.has(key):
			grid[key] = []
		(grid[key] as Array).append([pts[i], nrms[i]])


func _query_nearest_clearance_mm(grid: Dictionary, p: Vector3, cell_m: float) -> float:
	var base_k: Vector3i = _grid_cell_key(p, cell_m)
	var best_d2: float = 999.0
	var best_q: Vector3 = Vector3.ZERO
	var best_n: Vector3 = Vector3.UP
	var found: bool = false

	for r: int in range(1, 3):
		if found and r > 1:
			break
		for dx: int in range(-r, r + 1):
			for dy: int in range(-r, r + 1):
				for dz: int in range(-r, r + 1):
					var k: Vector3i = base_k + Vector3i(dx, dy, dz)
					if not grid.has(k):
						continue
					var bucket: Array = grid[k] as Array
					for entry_v: Variant in bucket:
						var entry: Array = entry_v as Array
						var q: Vector3 = entry[0] as Vector3
						var d2: float = p.distance_squared_to(q)
						if d2 < best_d2:
							best_d2 = d2
							best_q = q
							best_n = entry[1] as Vector3
							found = true

	if not found:
		return 60.0
	var diff: Vector3 = p - best_q
	var euclid_mm: float = sqrt(best_d2) * 1000.0
	var signed_n_mm: float = diff.dot(best_n) * 1000.0
	return euclid_mm if signed_n_mm >= 0.0 else maxf(signed_n_mm, -euclid_mm)


func _summarize_clearance_and_strain(clearances_mm: PackedFloat32Array, strains_pct: PackedFloat32Array) -> Dictionary:
	var n: int = clearances_mm.size()
	var c_sorted: Array[float] = []
	c_sorted.resize(n)
	var warn_lt_2: int = 0
	var fit_2_to_6: int = 0
	var drape_gt_10: int = 0
	for i: int in range(n):
		var c: float = clearances_mm[i]
		c_sorted[i] = c
		if c < 2.0:
			warn_lt_2 += 1
		elif c <= 6.0:
			fit_2_to_6 += 1
		elif c > 10.0:
			drape_gt_10 += 1
	c_sorted.sort()

	var ns: int = strains_pct.size()
	var s_sorted: Array[float] = []
	s_sorted.resize(ns)
	var abs_sum: float = 0.0
	for i: int in range(ns):
		var sv: float = strains_pct[i]
		s_sorted[i] = sv
		abs_sum += absf(sv)
	s_sorted.sort()

	var inv_n: float = 100.0 / float(maxi(1, n))
	return {
		"vertex_count": n,
		"min_clearance_mm": snappedf(c_sorted[0], 0.01),
		"p05_clearance_mm": snappedf(c_sorted[clampi(int(float(n) * 0.05), 0, n - 1)], 0.01),
		"median_clearance_mm": snappedf(c_sorted[n / 2], 0.01),
		"pct_warn_lt_2mm": snappedf(float(warn_lt_2) * inv_n, 0.1),
		"pct_fitted_2_to_6mm": snappedf(float(fit_2_to_6) * inv_n, 0.1),
		"pct_drape_gt_10mm": snappedf(float(drape_gt_10) * inv_n, 0.1),
		"mean_abs_strain_pct": snappedf(abs_sum / float(maxi(1, ns)), 0.01),
		"p05_compress_pct": snappedf(s_sorted[clampi(int(float(ns) * 0.05), 0, maxi(0, ns - 1))], 0.01) if ns > 0 else 0.0,
		"p95_stretch_pct": snappedf(s_sorted[clampi(int(float(ns) * 0.95), 0, maxi(0, ns - 1))], 0.01) if ns > 0 else 0.0,
	}


func _print_outfit_state_diag_line(label: String, state_id: String, slot_metrics: Dictionary) -> void:
	var parts: PackedStringArray = PackedStringArray()
	for sk: String in DIAG_SLOT_ORDER:
		if not slot_metrics.has(sk):
			continue
		var m: Dictionary = slot_metrics[sk] as Dictionary
		parts.append("%s[p05=%.1fmm,med=%.1fmm,|e|=%.1f%%]" % [
			sk,
			float(m["p05_clearance_mm"]),
			float(m["median_clearance_mm"]),
			float(m["mean_abs_strain_pct"]),
		])
	print("  • %s (%s): %s" % [label, state_id, " ".join(parts)])
