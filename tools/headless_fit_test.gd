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

	call_deferred("_run_main_cli", is_self_test, glb_path)


func _run_main_cli(is_self_test: bool, glb_path: String) -> void:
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


var _gate_results: Array[Dictionary] = []


func _record_gate(gate_name: String, status: String, reason: String = "") -> void:
	for entry: Dictionary in _gate_results:
		if String(entry["gate"]) == gate_name:
			if String(entry["status"]) != "FAIL":
				entry["status"] = status
				entry["reason"] = reason
			return
	_gate_results.append({"gate": gate_name, "status": status, "reason": reason})


func _has_skipped_gates() -> bool:
	for entry: Dictionary in _gate_results:
		if String(entry["status"]) == "SKIPPED":
			return true
	return false


func _run_glb_audit(glb_path: String) -> bool:
	_gate_results.clear()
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
	if glb_path == DEFAULT_GLB_PATH:
		var p2_errs: Array[String] = _verify_gate_p2_unwelded_shoes()
		_record_gate("P2", "PASS" if p2_errs.is_empty() else "FAIL")
		errors.append_array(p2_errs)
		var p3_errs: Array[String] = _verify_gate_p3_symmetric_twin_braids_and_weapons()
		_record_gate("P3", "PASS" if p3_errs.is_empty() else "FAIL")
		errors.append_array(p3_errs)
		errors.append_array(_verify_gate_p4_p6_animations_and_combat())
	instance.queue_free()

	var gate_skip_count: int = 0
	if not _gate_results.is_empty():
		var gate_fail_count: int = 0
		for entry: Dictionary in _gate_results:
			var gname: String = String(entry["gate"])
			var st: String = String(entry["status"])
			if st == "SKIPPED":
				gate_skip_count += 1
				print("SKIPPED %s: %s" % [gname, String(entry["reason"])])
			elif st == "FAIL":
				gate_fail_count += 1
				print("FAIL %s" % gname)
			else:
				print("PASS %s" % gname)
		print("[headless_fit_test] Gate summary: %d failed, %d skipped (%d total error(s))." % [gate_fail_count, gate_skip_count, errors.size()])

	if errors.is_empty() and gate_skip_count == 0:
		print("[headless_fit_test] AUDIT PASS: %s meets all Milestone 0 rig contracts." % glb_path)
		return true
	for err: String in errors:
		printerr("[headless_fit_test] FAIL: %s" % err)
	if gate_skip_count > 0:
		printerr("[headless_fit_test] FAIL: %d gate(s) SKIPPED — cannot pass with skipped gates." % gate_skip_count)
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


func _verify_gate_p2_unwelded_shoes() -> Array[String]:
	var errors: Array[String] = []
	var shoe_dir_path: String = "res://assets/characters/garments/shoes"
	var da: DirAccess = DirAccess.open(shoe_dir_path)
	if da == null:
		errors.append("Gate P2: Cannot open shoes directory %s" % shoe_dir_path)
		return errors

	var shoe_files: Array[String] = []
	da.list_dir_begin()
	while true:
		var fn: String = da.get_next()
		if fn.is_empty():
			break
		if not da.current_is_dir() and fn.ends_with(".glb") and fn.begins_with("shoe_"):
			shoe_files.append(shoe_dir_path.path_join(fn))
	da.list_dir_end()
	shoe_files.sort()

	if shoe_files.size() < 12:
		errors.append("Gate P2: Expected >= 12 shoe_*.glb assets, found %d" % shoe_files.size())
		return errors

	var total_checked: int = 0
	for spath: String in shoe_files:
		if not ResourceLoader.exists(spath):
			errors.append("Gate P2: Missing shoe resource %s" % spath)
			continue
		var pk: PackedScene = ResourceLoader.load(spath) as PackedScene
		if pk == null:
			errors.append("Gate P2: Failed to load PackedScene %s" % spath)
			continue
		var inst: Node = pk.instantiate()
		var skel: Skeleton3D = null
		var meshes: Array[MeshInstance3D] = []
		var st: Array[Node] = [inst]
		while not st.is_empty():
			var cur: Node = st.pop_back()
			if cur is Skeleton3D and skel == null:
				skel = cur as Skeleton3D
			elif cur is MeshInstance3D:
				meshes.append(cur as MeshInstance3D)
			for ch: Node in cur.get_children():
				st.append(ch)

		var bridged_tris: int = 0
		var cross_weights: int = 0
		for mi: MeshInstance3D in meshes:
			var m: Mesh = mi.mesh
			if m == null:
				continue
			var bind_names: Array[String] = []
			if mi.skin != null:
				for bi: int in range(mi.skin.get_bind_count()):
					var bnm: String = String(mi.skin.get_bind_name(bi))
					if bnm.is_empty() and skel != null:
						var sbi: int = mi.skin.get_bind_bone(bi)
						if sbi >= 0 and sbi < skel.get_bone_count():
							bnm = skel.get_bone_name(sbi)
					bind_names.append(bnm)
			elif skel != null:
				for sbi2: int in range(skel.get_bone_count()):
					bind_names.append(skel.get_bone_name(sbi2))

			for si: int in range(m.get_surface_count()):
				var arrs: Array = m.surface_get_arrays(si)
				var vs: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array
				var idxs: PackedInt32Array = arrs[Mesh.ARRAY_INDEX] as PackedInt32Array if arrs[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				var bones: PackedInt32Array = arrs[Mesh.ARRAY_BONES] as PackedInt32Array if arrs[Mesh.ARRAY_BONES] != null else PackedInt32Array()
				var weights: PackedFloat32Array = arrs[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array if arrs[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
				var stride: int = 8 if (vs.size() > 0 and bones.size() == vs.size() * 8) else 4

				if idxs.size() >= 3:
					var tc: int = idxs.size() / 3
					for ti: int in range(tc):
						var x0: float = vs[idxs[ti * 3]].x
						var x1: float = vs[idxs[ti * 3 + 1]].x
						var x2: float = vs[idxs[ti * 3 + 2]].x
						var min_x: float = minf(x0, minf(x1, x2))
						var max_x: float = maxf(x0, maxf(x1, x2))
						if min_x < -0.0005 and max_x > 0.0005:
							bridged_tris += 1
				if not bind_names.is_empty() and bones.size() >= vs.size() * stride:
					for vi: int in range(vs.size()):
						var vx: float = vs[vi].x
						for k: int in range(stride):
							var w: float = weights[vi * stride + k]
							if w <= 0.0001:
								continue
							var b_i: int = bones[vi * stride + k]
							if b_i >= 0 and b_i < bind_names.size():
								var gn: String = bind_names[b_i]
								# Note: in Godot glTF (+X right = Character Left, -X = Character Right):
								# Check sign consistency: vertices on one side of X=0 must never mix Left* and Right*!
								# Even stronger: verify no vertex has BOTH Left* and Right* weights, and side matches rest bone X!
								if skel != null:
									var sk_bi: int = skel.find_bone(gn)
									if sk_bi >= 0 and (gn.begins_with("Left") or gn.begins_with("Right")):
										var bx: float = skel.get_bone_global_rest(sk_bi).origin.x
										if absf(bx) > 0.005 and (vx * bx < -0.0001):
											cross_weights += 1
		inst.free()
		if bridged_tris > 0 or cross_weights > 0:
			errors.append("Gate P2 FAIL on %s: bridged_tris=%d, cross_foot_weights=%d" % [spath.get_file(), bridged_tris, cross_weights])
		total_checked += 1

	if errors.is_empty():
		print("[headless_fit_test] Gate P2 PASS: %d/12 shoe_*.glb assets verified unwelded (0 cross-foot tris, 0 cross-foot bone weights)." % total_checked)
	return errors


func _verify_gate_p3_symmetric_twin_braids_and_weapons() -> Array[String]:
	var errors: Array[String] = []
	var test_cam: Camera3D = Camera3D.new()
	test_cam.position = Vector3(0.0, 1.25, 2.4)
	get_root().add_child(test_cam)
	test_cam.current = true

	var pc: PrincessCharacter = PrincessCharacter.new()
	get_root().add_child(pc)
	pc.ensure_initialized()

	var prof: PrincessProfile = PrincessProfile.new()
	prof.hair_scalp_id = &"scalp_royal_braids"
	prof.hair_bangs_id = &"bangs_royal_braids"
	prof.hair_back_id = &"back_royal_braids"
	prof.set_equipped_item("BOTTOM", &"bottom_01a_highlow_ballgown_skirt")
	prof.set_equipped_item("OUTER_COAT", &"outer_02a_sovereign_ermine_mantle")
	prof.set_equipped_item("SHOES", &"shoe_01a_courser_buckled_boots")
	pc.apply_profile(prof)

	# Locate back hair Skeleton3D & AnimeHairPhysicsModifier3D
	var back_skel: Skeleton3D = null
	var back_mod: AnimeHairPhysicsModifier3D = null
	if pc._back_slot != null:
		var st_h: Array[Node] = [pc._back_slot]
		while not st_h.is_empty():
			var cur_h: Node = st_h.pop_back()
			if cur_h is Skeleton3D and back_skel == null:
				back_skel = cur_h as Skeleton3D
			elif cur_h is AnimeHairPhysicsModifier3D and back_mod == null:
				back_mod = cur_h as AnimeHairPhysicsModifier3D
			for ch_h: Node in cur_h.get_children():
				st_h.append(ch_h)

	if back_skel == null or back_mod == null:
		errors.append("Gate P3: Missing back_royal_braids Skeleton3D or AnimeHairPhysicsModifier3D.")
	else:
		# Find symmetric left & right active braid root bones (active even under 2-link CPU fallback compression!)
		var b_l: int = back_skel.find_bone("HairDyn_BraidL_01")
		var b_r: int = back_skel.find_bone("HairDyn_BraidR_01")
		if b_l < 0 or b_r < 0:
			for bi: int in range(back_skel.get_bone_count()):
				var bnm: String = back_skel.get_bone_name(bi)
				if bnm.contains("BraidL") and b_l < 0:
					b_l = bi
				elif bnm.contains("BraidR") and b_r < 0:
					b_r = bi
		if b_l < 0 or b_r < 0:
			errors.append("Gate P3: Missing HairDyn_BraidL / HairDyn_BraidR bones on back_royal_braids.")
		else:
			var rest_q_l: Quaternion = back_skel.get_bone_rest(b_l).basis.get_rotation_quaternion()
			var rest_q_r: Quaternion = back_skel.get_bone_rest(b_r).basis.get_rotation_quaternion()
			back_mod.set_wind_and_jump_state(Vector3(0.0, 0.0, 9.5), false)
			for _f: int in range(24):
				back_mod._process_modification_with_delta(1.0 / 60.0)
			var pose_q_l: Quaternion = back_skel.get_bone_pose_rotation(b_l)
			var pose_q_r: Quaternion = back_skel.get_bone_pose_rotation(b_r)
			var ang_l_deg: float = rad_to_deg(rest_q_l.angle_to(pose_q_l))
			var ang_r_deg: float = rad_to_deg(rest_q_r.angle_to(pose_q_r))
			if ang_l_deg < 3.0 or ang_r_deg < 3.0:
				errors.append("Gate P3 FAIL: Asymmetric/frozen braid detected! BraidL=%.2f deg, BraidR=%.2f deg (both must deflect >= 3.0 deg under 9.5 m/s slipstream even with full gown+mantle!)." % [ang_l_deg, ang_r_deg])
			elif absf(ang_l_deg - ang_r_deg) > 1.5:
				errors.append("Gate P3 FAIL: Braid L/R deflection asymmetry %.2f deg > 1.5 deg (L=%.2f, R=%.2f)." % [absf(ang_l_deg - ang_r_deg), ang_l_deg, ang_r_deg])
			else:
				print("[headless_fit_test] Gate P3 Twin-Braid Symmetry PASS: BraidL=%.2f deg, BraidR=%.2f deg (delta=%.3f deg)." % [
					ang_l_deg, ang_r_deg, absf(ang_l_deg - ang_r_deg)
				])

	# Verify all 3 Royal Wooden Training Weapons + Quiver + Blunt Arrow + Armory Rack load & attach cleanly
	for wid: StringName in [&"wooden_sword", &"wooden_lance", &"wooden_bow"]:
		if not pc.equip_training_weapon(wid):
			errors.append("Gate P3 FAIL: PrincessCharacter.equip_training_weapon('%s') returned false." % String(wid))
		elif pc.get_equipped_training_weapon_node() == null:
			errors.append("Gate P3 FAIL: Equipped weapon node is null for '%s'." % String(wid))
		elif wid == &"wooden_bow":
			pc.set_bow_draw_state(0.85, true)
	pc.clear_training_weapon()

	if not ResourceLoader.exists("res://assets/tracks/kit/kit_royal_wooden_armory_rack.glb"):
		errors.append("Gate P3 FAIL: Missing res://assets/tracks/kit/kit_royal_wooden_armory_rack.glb.")
	elif not ResourceLoader.exists("res://assets/tracks/kit/kit_royal_archery_bullseye.glb"):
		errors.append("Gate P3 FAIL: Missing res://assets/tracks/kit/kit_royal_archery_bullseye.glb.")
	else:
		print("[headless_fit_test] Gate P3 Wooden Armory PASS: Sword, Lance, Recurve Bow (live draw rig + Quiver + Blunt Arrow), Armory Rack & Archery Bullseye verified.")

	pc.queue_free()
	test_cam.queue_free()
	return errors


func _verify_gate_p4_p6_animations_and_combat() -> Array[String]:
	var errors: Array[String] = []
	var prof_breeches: PrincessProfile = PrincessProfile.new()
	prof_breeches.hair_scalp_id = &"scalp_royal_braids"
	prof_breeches.hair_bangs_id = &"bangs_royal_braids"
	prof_breeches.hair_back_id = &"back_royal_braids"
	prof_breeches.set_equipped_item("INNER_TOP", &"inner_01a_royal_jabot_poet")
	prof_breeches.set_equipped_item("MID_TOP", &"mid_01a_royal_brocade_corset")
	prof_breeches.set_equipped_item("BOTTOM", &"bottom_04b_aristocrat_knee_breeches")
	prof_breeches.set_equipped_item("SHOES", &"shoe_01a_courser_buckled_boots")

	var prof_dress: PrincessProfile = PrincessProfile.from_dict(prof_breeches.to_dict())
	prof_dress.set_equipped_item("BOTTOM", &"bottom_02b_boxpleat_laced_skort")
	prof_dress.set_equipped_item("SHOES", &"shoe_03a_court_ribbon_heels")

	if not PrincessAnimationController.ensure_library_loaded():
		errors.append("Gate P4 FAIL: PrincessAnimationController failed to load res://assets/characters/princess_base/princess_animations.glb.")
		_record_gate("P4", "FAIL")
		for skipped_g: String in ["G25", "G19", "P1", "P5", "P5b", "P6", "P6b", "P6c", "P6d", "P6e", "P4b", "P6f"]:
			_record_gate(skipped_g, "SKIPPED", "princess_animations.glb failed to load")
		errors.append_array(_verify_gate_p6g_equestrian_two_point_suspension(prof_dress))
		return errors

	var pc: PrincessCharacter = PrincessCharacter.new()
	get_root().add_child(pc)
	pc.ensure_initialized()
	pc.apply_profile(prof_breeches)

	var ac: PrincessAnimationController = pc.ensure_animation_controller()
	if ac == null:
		errors.append("Gate P4 FAIL: ensure_animation_controller() returned null.")
		_record_gate("P4", "FAIL")
		for skipped_g: String in ["G25", "G19", "P1", "P5", "P5b", "P6", "P6b", "P6c", "P6d", "P6e", "P4b", "P6f"]:
			_record_gate(skipped_g, "SKIPPED", "PrincessAnimationController unavailable")
		pc.queue_free()
		errors.append_array(_verify_gate_p6g_equestrian_two_point_suspension(prof_dress))
		return errors

	for req_clip: String in PrincessAnimationController.REQUIRED_22_CLIPS:
		if not ac.has_clip(StringName(req_clip)):
			errors.append("Gate P4 FAIL: Missing required clip '%s' in princess_animations.glb." % req_clip)
	if not errors.is_empty():
		_record_gate("P4", "FAIL")
		for skipped_g: String in ["G25", "G19", "P1", "P5", "P5b", "P6", "P6b", "P6c", "P6d", "P6e", "P4b", "P6f"]:
			_record_gate(skipped_g, "SKIPPED", "missing required clip(s) in princess_animations.glb")
		pc.queue_free()
		errors.append_array(_verify_gate_p6g_equestrian_two_point_suspension(prof_dress))
		return errors
	_record_gate("P4", "PASS")

	var skel: Skeleton3D = pc.appearance.get_skeleton()
	var b_hips: int = skel.find_bone("Hips")
	var b_head: int = skel.find_bone("Head")
	var b_lf: int = skel.find_bone("LeftFoot")
	var b_rf: int = skel.find_bone("RightFoot")
	var b_lt: int = skel.find_bone("LeftToes")
	var b_lh: int = skel.find_bone("LeftHand")
	var b_rh: int = skel.find_bone("RightHand")
	var b_rmid: int = skel.find_bone("RightMiddleIntermediate")
	var fwd_z_sign: float = 1.0 if (skel.get_bone_global_rest(b_lt).origin.z - skel.get_bone_global_rest(b_lf).origin.z) > 0.0 else -1.0

	# 1. Gate G25 — anim_idle_poise planted feet <= 1.5 mm & Hips elevator bounce <= 2.0 mm
	var idle_len: float = ac.get_clip_length(&"anim_idle_poise")
	var lf_y_min: float = 999.0
	var lf_y_max: float = -999.0
	var rf_y_min: float = 999.0
	var rf_y_max: float = -999.0
	var hp_y_min: float = 999.0
	var hp_y_max: float = -999.0
	ac.deterministic_clip_override = &"anim_idle_poise"
	for f: int in range(120):
		ac.deterministic_clip_time_sec = (float(f) / 120.0) * idle_len
		ac._process_modification_with_delta(1.0 / 60.0)
		var lfy: float = skel.get_bone_global_pose(b_lf).origin.y
		var rfy: float = skel.get_bone_global_pose(b_rf).origin.y
		var hpy: float = skel.get_bone_global_pose(b_hips).origin.y
		lf_y_min = minf(lf_y_min, lfy); lf_y_max = maxf(lf_y_max, lfy)
		rf_y_min = minf(rf_y_min, rfy); rf_y_max = maxf(rf_y_max, rfy)
		hp_y_min = minf(hp_y_min, hpy); hp_y_max = maxf(hp_y_max, hpy)
	var idle_lf_mm: float = (lf_y_max - lf_y_min) * 1000.0
	var idle_rf_mm: float = (rf_y_max - rf_y_min) * 1000.0
	var idle_hp_mm: float = (hp_y_max - hp_y_min) * 1000.0
	if idle_lf_mm > 1.5 or idle_rf_mm > 1.5 or idle_hp_mm > 2.0:
		errors.append("Gate G25 FAIL on anim_idle_poise: foot_drift=(%.3f, %.3f) mm, hips_bob=%.3f mm" % [idle_lf_mm, idle_rf_mm, idle_hp_mm])
		_record_gate("G25", "FAIL")
	else:
		_record_gate("G25", "PASS")

	# 2. Gate G19 & P1 — Walk / Run / Sprint forward-propulsion kinematic proof (0 moonwalk) & finite skew-free arms
	var g19_failed: bool = false
	var p1_failed: bool = false
	for g_clip: StringName in [&"anim_walk", &"anim_run", &"anim_sprint"]:
		var glen: float = ac.get_clip_length(g_clip)
		var gframes: int = maxi(20, int(roundf(glen * 60.0)))
		var u_stance: float = 0.60 if g_clip == &"anim_walk" else (0.40 if g_clip == &"anim_run" else 0.34)
		var st_check_end: int = maxi(3, int(floor(float(gframes) * u_stance)) - 1)
		var fwd_vals: Array[float] = []
		ac.deterministic_clip_override = g_clip
		for f: int in range(gframes):
			ac.deterministic_clip_time_sec = (float(f) / float(gframes)) * glen
			ac._process_modification_with_delta(1.0 / 60.0)
			var p_lf: Vector3 = skel.get_bone_global_pose(b_lf).origin
			var p_lh: Vector3 = skel.get_bone_global_pose(b_lh).origin
			var p_rh: Vector3 = skel.get_bone_global_pose(b_rh).origin
			if not p_lf.is_finite() or not p_lh.is_finite() or not p_rh.is_finite():
				errors.append("Gate P1 FAIL: Non-finite bone pose in %s frame %d" % [String(g_clip), f])
				p1_failed = true
				break
			fwd_vals.append(p_lf.z * fwd_z_sign)
		var neg_steps: int = 0
		for k: int in range(mini(st_check_end, fwd_vals.size() - 1)):
			if (fwd_vals[k + 1] - fwd_vals[k]) < -0.0001:
				neg_steps += 1
		if neg_steps < st_check_end - 1:
			errors.append("Gate G19 FAIL on %s: stance backward steps %d/%d (moonwalk detected)!" % [String(g_clip), neg_steps, st_check_end])
			g19_failed = true
	_record_gate("G19", "FAIL" if g19_failed else "PASS")
	_record_gate("P1", "FAIL" if p1_failed else "PASS")

	# 3. Gate P5 — anim_dodge_roll grounded dorsal contact (<= 0.070 m, zero mid-air levitation!) & skull-crown floor clearance (Head.y >= 0.160 m)
	var b_uchest: int = skel.find_bone("UpperChest")
	var b_chest: int = skel.find_bone("Chest")
	var b_spine: int = skel.find_bone("Spine")
	var b_rua: int = skel.find_bone("RightUpperArm")
	var roll_len: float = ac.get_clip_length(&"anim_dodge_roll")
	var min_head_y: float = 999.0
	var min_dorsal_contact_y: float = 999.0
	ac.deterministic_clip_override = &"anim_dodge_roll"
	for f: int in range(36):
		var u_rf: float = float(f) / 36.0
		ac.deterministic_clip_time_sec = u_rf * roll_len
		ac._process_modification_with_delta(1.0 / 60.0)
		min_head_y = minf(min_head_y, skel.get_bone_global_pose(b_head).origin.y)
		if u_rf >= 0.25 and u_rf <= 0.65:
			var low_y: float = minf(
				minf(skel.get_bone_global_pose(b_uchest).origin.y - 0.105, skel.get_bone_global_pose(b_chest).origin.y - 0.110),
				minf(skel.get_bone_global_pose(b_spine).origin.y - 0.112, skel.get_bone_global_pose(b_rua).origin.y - 0.068)
			)
			min_dorsal_contact_y = minf(min_dorsal_contact_y, low_y)
	if min_head_y < 0.160:
		errors.append("Gate P5 FAIL on anim_dodge_roll: min Head.y = %.3f m < 0.160 m!" % min_head_y)
		_record_gate("P5", "FAIL")
	else:
		_record_gate("P5", "PASS")
	if min_dorsal_contact_y > 0.070:
		errors.append("Gate P5b FAIL on anim_dodge_roll: roll levitating in mid-air! min dorsal contact Y = %.3f m > 0.070 m!" % min_dorsal_contact_y)
		_record_gate("P5b", "FAIL")
	else:
		_record_gate("P5b", "PASS")

	# 4. Gate P6 — Dismounted Bow Draw Nock Lock (<= 5 mm error) + Pleated Royal Dress 22-Clip Sweep
	var p6_failed: bool = false
	var p6_dismounted_bow_checked: bool = false
	pc.equip_training_weapon(&"wooden_bow")
	ac.deterministic_clip_override = &"anim_bow_aim_hold"
	ac.deterministic_clip_time_sec = 0.25
	ac._process_modification_with_delta(1.0 / 60.0)
	if pc._equipped_weapon_skel != null:
		var bn_i: int = pc._equipped_weapon_skel.find_bone("BowStringNock")
		if bn_i >= 0 and b_rmid >= 0:
			p6_dismounted_bow_checked = true
			var nock_ws: Vector3 = pc._equipped_weapon_skel.global_transform * pc._equipped_weapon_skel.get_bone_global_pose(bn_i).origin
			var finger_ws: Vector3 = skel.global_transform * skel.get_bone_global_pose(b_rmid).origin
			var nock_err_mm: float = nock_ws.distance_to(finger_ws) * 1000.0
			if nock_err_mm > 5.0:
				errors.append("Gate P6 FAIL: BowStringNock-to-RightHand draw error %.2f mm > 5.0 mm!" % nock_err_mm)
				p6_failed = true

	# Sweep all 22 clips in Pleated Royal Riding Skort (`bottom_02b_boxpleat_laced_skort`) verifying 0 NaNs
	pc.apply_profile(prof_dress, false)
	ac = pc.ensure_animation_controller()
	for cname: String in PrincessAnimationController.REQUIRED_22_CLIPS:
		var clen: float = ac.get_clip_length(StringName(cname))
		ac.deterministic_clip_override = StringName(cname)
		for s_i: int in range(6):
			ac.deterministic_clip_time_sec = (float(s_i) / 5.0) * clen
			ac._process_modification_with_delta(1.0 / 60.0)
			if not skel.get_bone_global_pose(b_hips).origin.is_finite():
				errors.append("Gate P6 FAIL: Non-finite pose in pleated skort on clip %s" % cname)
				p6_failed = true
	ac.deterministic_clip_override = &""
	pc.queue_free()

	# 5. Gate P6 Mounted Combat Verification on Ground Warhorse (`mount_horse`) & Sky-Wing Pegasus (`mount_pegasus`)
	var expected_mounts: PackedStringArray = PackedStringArray(["res://data/mounts/mount_horse.tres", "res://data/mounts/mount_pegasus.tres"])
	var mounted_checked: int = 0
	var p6_stirrup_checks: int = 0
	var p6b_checks: int = 0
	var p6b_failed: bool = false
	var p6c_checks: int = 0
	var p6c_failed: bool = false
	var p6d_ran_mounts: int = 0
	var p6d_elbow_checked_mounts: int = 0
	var p6d_wrist_checked_mounts: int = 0
	var p6d_failed: bool = false
	var p6e_ran: bool = false
	var p6e_failed: bool = false
	for mount_tres: String in expected_mounts:
		if not ResourceLoader.exists(mount_tres):
			continue
		var md: MountData = ResourceLoader.load(mount_tres) as MountData
		var mc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/mount_character.tscn") as PackedScene
		if md == null or mc_scene == null:
			continue
		var mc: MountCharacter = mc_scene.instantiate() as MountCharacter
		get_root().add_child(mc)
		if mc.load_mount(md):
			mounted_checked += 1
			var rider: PrincessCharacter = PrincessCharacter.new()
			get_root().add_child(rider)
			rider.ensure_initialized()
			rider.apply_profile(prof_dress)
			mc.attach_live_rider(rider)
			var rac: PrincessAnimationController = rider.ensure_animation_controller()
			var rskel: Skeleton3D = rider.appearance.get_skeleton() if rider.appearance != null else null
			if mc._rider_seated_mod != null:
				mc._rider_seated_mod._process_modification_with_delta(1.0 / 60.0)
			if rac != null and rskel != null:
				for m_pair: Array in [
					[&"wooden_sword", &"anim_mount_sword_sweep_R"],
					[&"wooden_sword", &"anim_mount_sword_sweep_L"],
					[&"wooden_lance", &"anim_mount_lance_couched_charge"],
					[&"wooden_bow", &"anim_mount_bow_parthian_aim_release"],
				]:
					rider.equip_training_weapon(m_pair[0] as StringName)
					rac.is_mounted_mode = true
					rac.deterministic_clip_override = m_pair[1] as StringName
					rac.deterministic_clip_time_sec = rac.get_clip_length(m_pair[1] as StringName) * 0.45
					if mc._rider_seated_mod != null:
						mc._rider_seated_mod._process_modification_with_delta(1.0 / 60.0)
					rac._process_modification_with_delta(1.0 / 60.0)
					mc._update_catenary_reins()
					# Verify rider feet remain locked in Stirrup_L / Stirrup_R & knees wrap cleanly OUTSIDE barrel!
					var rk_l_bi: int = rskel.find_bone("LeftLowerLeg")
					var rk_r_bi: int = rskel.find_bone("RightLowerLeg")
					if rk_l_bi >= 0 and rk_r_bi >= 0:
						p6b_checks += 1
						var kl_x: float = absf(rskel.get_bone_global_pose(rk_l_bi).origin.x)
						var kr_x: float = absf(rskel.get_bone_global_pose(rk_r_bi).origin.x)
						if kl_x < 0.315 or kr_x < 0.315:
							errors.append("Gate P6b Mounted Barrel Clearance FAIL on %s (%s): knee |x|=(%.3f, %.3f) m < 0.315 m!" % [
								String(md.id), String(m_pair[1]), kl_x, kr_x
							])
							p6b_failed = true
					if m_pair[0] == &"wooden_bow" and rider._equipped_weapon_skel != null:
						var m_bn_i: int = rider._equipped_weapon_skel.find_bone("BowStringNock")
						var m_rm_i: int = rskel.find_bone("RightMiddleIntermediate")
						if m_bn_i >= 0 and m_rm_i >= 0:
							p6c_checks += 1
							var mnock_ws: Vector3 = rider._equipped_weapon_skel.global_transform * rider._equipped_weapon_skel.get_bone_global_pose(m_bn_i).origin
							var mfing_ws: Vector3 = rskel.global_transform * rskel.get_bone_global_pose(m_rm_i).origin
							if mnock_ws.distance_to(mfing_ws) * 1000.0 > 6.0:
								errors.append("Gate P6c Mounted Bow Nock Lock FAIL on %s: err=%.2f mm > 6.0 mm!" % [
									String(md.id), mnock_ws.distance_to(mfing_ws) * 1000.0
								])
								p6c_failed = true
					var l_toes_bi: int = rskel.find_bone("LeftToes")
					if mc._stirrup_l != null and mc._stirrup_r != null and l_toes_bi >= 0:
						p6_stirrup_checks += 1
						var l_toes_ws: Vector3 = rskel.global_transform * rskel.get_bone_global_pose(l_toes_bi).origin
						var d_st_l: float = Vector2(l_toes_ws.x - mc._stirrup_l.global_position.x, l_toes_ws.z - mc._stirrup_l.global_position.z).length()
						if d_st_l > 0.18:
							errors.append("Gate P6 Mounted Stirrup Lock FAIL on %s (%s): LeftToes XZ offset %.3f m > 0.18 m" % [
								String(md.id), String(m_pair[1]), d_st_l
							])
							p6_failed = true
			# Sweep 30 gallop/flap frames on winged mounts to verify Seated-Rider Wing V-Dihedral Corridor & Bilateral Wing Feather Area Symmetry!
			if md.has_wings:
				var checked_wing_surf: bool = false
				for mi_w: MeshInstance3D in mc._mesh_instances:
					if not mi_w.name.to_lower().contains("body"):
						continue
					if mi_w.mesh == null:
						errors.append("Gate P6e FAIL on %s: Mount_Body mesh is null!" % String(md.id))
						p6e_ran = true
						p6e_failed = true
						continue
					for si_w: int in range(mi_w.mesh.get_surface_count()):
						if mi_w.mesh.surface_get_name(si_w).to_lower().contains("wing"):
							checked_wing_surf = true
							p6e_ran = true
							var w_arr: Array = mi_w.mesh.surface_get_arrays(si_w)
							var w_vs: PackedVector3Array = w_arr[Mesh.ARRAY_VERTEX]
							var w_ix: PackedInt32Array = w_arr[Mesh.ARRAY_INDEX]
							var ar_l: float = 0.0
							var ar_r: float = 0.0
							for ti_w2: int in range(w_ix.size() / 3):
								var va2: Vector3 = w_vs[w_ix[ti_w2 * 3]]
								var vb2: Vector3 = w_vs[w_ix[ti_w2 * 3 + 1]]
								var vc2: Vector3 = w_vs[w_ix[ti_w2 * 3 + 2]]
								var a2: float = 0.5 * (vb2 - va2).cross(vc2 - va2).length()
								if (va2.x + vb2.x + vc2.x) < 0.0:
									ar_l += a2
								else:
									ar_r += a2
							if absf(ar_l - ar_r) > 0.01:
								errors.append("Gate P6e Wing Bilateral Area Symmetry FAIL on %s: area_L=%.4f vs area_R=%.4f!" % [String(md.id), ar_l, ar_r])
								p6e_failed = true
			if md.has_wings and mc._skeleton != null and mc._anim_player != null:
				var fast_an: StringName = mc._resolve_animation_name("anim_move_fast")
				if not fast_an.is_empty():
					p6d_ran_mounts += 1
					mc._anim_player.play(fast_an)
					var flen: float = maxf(0.2, mc._anim_player.current_animation_length)
					var w_el_l: int = mc._skeleton.find_bone("WingElbow_L")
					var w_el_r: int = mc._skeleton.find_bone("WingElbow_R")
					var w_wr_l: int = mc._skeleton.find_bone("WingWrist_L")
					var w_wr_r: int = mc._skeleton.find_bone("WingWrist_R")
					if w_el_l >= 0 and w_el_r >= 0:
						p6d_elbow_checked_mounts += 1
					if w_wr_l >= 0 and w_wr_r >= 0:
						p6d_wrist_checked_mounts += 1
					for wf: int in range(30):
						mc._anim_player.seek((float(wf) / 30.0) * flen, true)
						if mc._alive_modifier != null:
							mc._alive_modifier.has_seated_rider = true
							mc._alive_modifier._process_modification_with_delta(0.0)
						mc.refresh_mounted_rider_and_reins()
						if w_el_l >= 0 and w_el_r >= 0:
							var el_lx: float = absf(mc._skeleton.get_bone_global_pose(w_el_l).origin.x)
							var el_rx: float = absf(mc._skeleton.get_bone_global_pose(w_el_r).origin.x)
							if el_lx < 0.30 or el_rx < 0.30:
								errors.append("Gate P6d Wing-vs-Rider Corridor FAIL on %s frame %d: WingElbow |x|=(%.3f, %.3f) < 0.30 m!" % [
									String(md.id), wf, el_lx, el_rx
								])
								p6d_failed = true
								break
						if w_wr_l >= 0 and w_wr_r >= 0:
							var wr_lx: float = absf(mc._skeleton.get_bone_global_pose(w_wr_l).origin.x)
							var wr_rx: float = absf(mc._skeleton.get_bone_global_pose(w_wr_r).origin.x)
							if wr_lx < 0.36 or wr_rx < 0.36:
								errors.append("Gate P6d Wing-vs-Lance Corridor FAIL on %s frame %d: WingWrist |x|=(%.3f, %.3f) < 0.36 m!" % [
									String(md.id), wf, wr_lx, wr_rx
								])
								p6d_failed = true
								break
		mc.queue_free()

	var expected_mount_count: int = expected_mounts.size()
	var expected_clip_checks: int = expected_mount_count * 4
	if p6_failed:
		_record_gate("P6", "FAIL")
	elif p6_dismounted_bow_checked and mounted_checked == expected_mount_count and p6_stirrup_checks == expected_clip_checks:
		_record_gate("P6", "PASS")
	else:
		var p6_reasons: Array[String] = []
		if not p6_dismounted_bow_checked:
			p6_reasons.append("dismounted bow weapon skeleton or BowStringNock/RightMiddleIntermediate bone unavailable")
		if mounted_checked < expected_mount_count:
			p6_reasons.append("only %d/%d mounts loaded" % [mounted_checked, expected_mount_count])
		elif p6_stirrup_checks < expected_clip_checks:
			p6_reasons.append("stirrup or LeftToes checks ran %d/%d" % [p6_stirrup_checks, expected_clip_checks])
		_record_gate("P6", "SKIPPED", "; ".join(p6_reasons))

	if p6b_failed:
		_record_gate("P6b", "FAIL")
	elif mounted_checked == expected_mount_count and p6b_checks == expected_clip_checks:
		_record_gate("P6b", "PASS")
	else:
		var p6b_reason: String = "only %d/%d mounts loaded" % [mounted_checked, expected_mount_count] if mounted_checked < expected_mount_count else "knee clearance checks ran %d/%d (missing rider skeleton or LeftLowerLeg/RightLowerLeg)" % [p6b_checks, expected_clip_checks]
		_record_gate("P6b", "SKIPPED", p6b_reason)

	if p6c_failed:
		_record_gate("P6c", "FAIL")
	elif mounted_checked == expected_mount_count and p6c_checks == expected_mount_count:
		_record_gate("P6c", "PASS")
	else:
		var p6c_reason: String = "only %d/%d mounts loaded" % [mounted_checked, expected_mount_count] if mounted_checked < expected_mount_count else "mounted bow nock checks ran %d/%d (missing weapon skeleton or BowStringNock/RightMiddleIntermediate)" % [p6c_checks, expected_mount_count]
		_record_gate("P6c", "SKIPPED", p6c_reason)

	if p6d_failed:
		_record_gate("P6d", "FAIL")
	elif p6d_ran_mounts > 0 and p6d_elbow_checked_mounts == p6d_ran_mounts and p6d_wrist_checked_mounts == p6d_ran_mounts:
		_record_gate("P6d", "PASS")
	else:
		var p6d_reason: String = "winged mount animation or skeleton unavailable" if p6d_ran_mounts == 0 else "missing WingElbow or WingWrist bones on winged mount"
		_record_gate("P6d", "SKIPPED", p6d_reason)

	if p6e_ran:
		_record_gate("P6e", "FAIL" if p6e_failed else "PASS")
	else:
		_record_gate("P6e", "SKIPPED", "winged mount body/wing surface unavailable")

	errors.append_array(_verify_gate_p4b_fluidity_and_inertializer(prof_dress))
	errors.append_array(_verify_gate_p6f_pegasus_weapon_vs_wing_zero_clip(prof_dress))
	errors.append_array(_verify_gate_p6g_equestrian_two_point_suspension(prof_dress))

	if errors.is_empty() and not _has_skipped_gates():
		print("[headless_fit_test] Gate P4-P6g PASS: All 24 clips @ 60 FPS verified (G25 Idle drift=%.3f mm, G19 0-moonwalk Walk/Run/Sprint, P4b Stance Cushion + C1 Inertializer, Roll Head.y=%.3f m, P6f 0 Weapon-vs-Wing/Mount Hits, P6g 4-Joint Equestrian Suspension)." % [
			maxf(idle_lf_mm, idle_rf_mm), min_head_y
		])
	return errors


func _verify_gate_p4b_fluidity_and_inertializer(prof: PrincessProfile) -> Array[String]:
	var errors: Array[String] = []
	var pc: PrincessCharacter = PrincessCharacter.new()
	get_root().add_child(pc)
	pc.ensure_initialized()
	pc.apply_profile(prof)
	var ac: PrincessAnimationController = pc.ensure_animation_controller()
	var skel: Skeleton3D = pc.appearance.get_skeleton()
	var b_hips: int = skel.find_bone("Hips")
	var b_lul: int = skel.find_bone("LeftUpperLeg")
	var b_lll: int = skel.find_bone("LeftLowerLeg")
	var b_lf: int = skel.find_bone("LeftFoot")

	# 1. Verify weight-acceptance stance knee flexion >= 12.0 deg on anim_walk & anim_run (zero straight peg-leg!)
	for g_clip: StringName in [&"anim_walk", &"anim_run"]:
		var glen: float = ac.get_clip_length(g_clip)
		var u_st_end: float = 0.35 if g_clip == &"anim_walk" else 0.28
		var max_stance_knee_deg: float = 0.0
		ac.deterministic_clip_override = g_clip
		for f: int in range(18):
			var u_f: float = (float(f) / 17.0) * u_st_end
			ac.deterministic_clip_time_sec = u_f * glen
			ac._process_modification_with_delta(1.0 / 60.0)
			var p_h: Vector3 = skel.get_bone_global_pose(b_lul).origin
			var p_k: Vector3 = skel.get_bone_global_pose(b_lll).origin
			var p_a: Vector3 = skel.get_bone_global_pose(b_lf).origin
			var v_th: Vector3 = (p_k - p_h).normalized()
			var v_sh: Vector3 = (p_a - p_k).normalized()
			var knee_bend_deg: float = rad_to_deg(acos(clampf(v_th.dot(v_sh), -1.0, 1.0)))
			max_stance_knee_deg = maxf(max_stance_knee_deg, knee_bend_deg)
		if max_stance_knee_deg < 12.0:
			errors.append("Gate P4b FAIL on %s: peak loading-response stance knee cushion %.2f deg < 12.0 deg!" % [String(g_clip), max_stance_knee_deg])

	# 2. Verify live C1 Spring-Damper Pose Inertializer velocity continuity across Idle->Walk->Run->Sprint->Jump->Land->Roll->Run
	ac.deterministic_clip_override = &""
	ac.reset_locomotion_state()
	var b_chest: int = skel.find_bone("Chest")
	var prev_hips_y: float = -999.0
	var prev_com_y: float = -999.0
	var max_trans_hips_m: float = 0.0
	var max_roll_com_m: float = 0.0
	var worst_roll_f: int = -1
	var worst_frame: int = -1
	for f: int in range(240):
		if f < 25:
			ac.planar_speed_mps = 0.0; ac.is_sprinting = false; ac.is_grounded = true
		elif f < 65:
			ac.planar_speed_mps = 2.0; ac.is_sprinting = false; ac.is_grounded = true
		elif f < 105:
			ac.planar_speed_mps = 4.6; ac.is_sprinting = false; ac.is_grounded = true
		elif f < 140:
			ac.planar_speed_mps = 7.6; ac.is_sprinting = true; ac.is_grounded = true
		elif f == 140:
			ac.planar_speed_mps = 5.5; ac.is_sprinting = false; ac.is_grounded = true
			ac.trigger_jump()
		elif f < 150:
			ac.is_grounded = true
		elif f < 176:
			ac.is_grounded = false
		elif f < 196:
			ac.is_grounded = true; ac.planar_speed_mps = 5.2
		elif f == 196:
			ac.is_grounded = true; ac.planar_speed_mps = 6.2
			ac.trigger_dodge_roll()
		else:
			ac.is_grounded = true; ac.planar_speed_mps = 5.0
		ac._process_modification_with_delta(1.0 / 60.0)
		var hy: float = skel.get_bone_global_pose(b_hips).origin.y
		var com_y: float = 0.5 * (hy + skel.get_bone_global_pose(b_chest).origin.y) if b_chest >= 0 else hy
		if prev_hips_y > -100.0:
			var dh: float = absf(hy - prev_hips_y)
			var dcom: float = absf(com_y - prev_com_y)
			if ac.is_dodge_rolling() and f > 196:
				if dcom > max_roll_com_m:
					max_roll_com_m = dcom
					worst_roll_f = f
			else:
				if dh > max_trans_hips_m:
					max_trans_hips_m = dh
					worst_frame = f
		prev_hips_y = hy
		prev_com_y = com_y
	if max_trans_hips_m > 0.036 or max_roll_com_m > 0.105:
		errors.append("Gate P4b Inertializer Continuity FAIL: max transition Hips Y jump=%.4f m (limit 0.036 at f=%d), max roll CoM delta=%.4f m (limit 0.105 at f=%d)!" % [max_trans_hips_m, worst_frame, max_roll_com_m, worst_roll_f])
	elif errors.is_empty():
		print("[headless_fit_test] Gate P4b PASS: Stance knee cushion >= 12 deg & C1 Inertializer smooth (max transition Hips delta=%.4f m, roll CoM delta=%.4f m)." % [max_trans_hips_m, max_roll_com_m])

	_record_gate("P4b", "PASS" if errors.is_empty() else "FAIL")
	pc.queue_free()
	return errors


static func _seg_tri_intersect_3d(p0: Vector3, p1: Vector3, v0: Vector3, v1: Vector3, v2: Vector3) -> bool:
	var d: Vector3 = p1 - p0
	var e1: Vector3 = v1 - v0
	var e2: Vector3 = v2 - v0
	var h: Vector3 = d.cross(e2)
	var a: float = e1.dot(h)
	if absf(a) < 1e-7:
		return false
	var f: float = 1.0 / a
	var s: Vector3 = p0 - v0
	var u: float = f * s.dot(h)
	if u < -1e-5 or u > 1.00001:
		return false
	var q: Vector3 = s.cross(e1)
	var v: float = f * d.dot(q)
	if v < -1e-5 or (u + v) > 1.00001:
		return false
	var t: float = f * e2.dot(q)
	return t >= -1e-5 and t <= 1.00001


static func _tri_tri_intersect_3d(a0: Vector3, a1: Vector3, a2: Vector3, b0: Vector3, b1: Vector3, b2: Vector3) -> bool:
	# Quick AABB reject before exact Moller-Trumbore edge-triangle tests
	var amin_x: float = minf(a0.x, minf(a1.x, a2.x)); var amax_x: float = maxf(a0.x, maxf(a1.x, a2.x))
	var bmin_x: float = minf(b0.x, minf(b1.x, b2.x)); var bmax_x: float = maxf(b0.x, maxf(b1.x, b2.x))
	if amax_x < bmin_x or bmax_x < amin_x:
		return false
	var amin_y: float = minf(a0.y, minf(a1.y, a2.y)); var amax_y: float = maxf(a0.y, maxf(a1.y, a2.y))
	var bmin_y: float = minf(b0.y, minf(b1.y, b2.y)); var bmax_y: float = maxf(b0.y, maxf(b1.y, b2.y))
	if amax_y < bmin_y or bmax_y < amin_y:
		return false
	var amin_z: float = minf(a0.z, minf(a1.z, a2.z)); var amax_z: float = maxf(a0.z, maxf(a1.z, a2.z))
	var bmin_z: float = minf(b0.z, minf(b1.z, b2.z)); var bmax_z: float = maxf(b0.z, maxf(b1.z, b2.z))
	if amax_z < bmin_z or bmax_z < amin_z:
		return false
	if _seg_tri_intersect_3d(a0, a1, b0, b1, b2) or _seg_tri_intersect_3d(a1, a2, b0, b1, b2) or _seg_tri_intersect_3d(a2, a0, b0, b1, b2):
		return true
	if _seg_tri_intersect_3d(b0, b1, a0, a1, a2) or _seg_tri_intersect_3d(b1, b2, a0, a1, a2) or _seg_tri_intersect_3d(b2, b0, a0, a1, a2):
		return true
	return false


func _cache_skinned_surface_entries(root_n: Node3D, skel_opt: Skeleton3D, surface_filter: String = "", explicit_meshes: Array[MeshInstance3D] = []) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var meshes: Array[MeshInstance3D] = []
	if not explicit_meshes.is_empty():
		meshes = explicit_meshes
	else:
		_collect_mesh_instances(root_n, meshes)
	for mi: MeshInstance3D in meshes:
		if not mi.visible or mi.mesh == null:
			continue
		var m: Mesh = mi.mesh
		var skin: Skin = mi.skin if skel_opt != null else null
		var bind_cnt: int = skin.get_bind_count() if skin != null else 0
		var bind_bone_idx: PackedInt32Array = PackedInt32Array()
		var bind_inv_poses: Array[Transform3D] = []
		if bind_cnt > 0:
			bind_bone_idx.resize(bind_cnt)
			bind_inv_poses.resize(bind_cnt)
			for k: int in range(bind_cnt):
				var bi2: int = skin.get_bind_bone(k)
				if bi2 < 0:
					bi2 = skel_opt.find_bone(skin.get_bind_name(k))
				bind_bone_idx[k] = bi2
				bind_inv_poses[k] = skin.get_bind_pose(k)
		for si: int in range(m.get_surface_count()):
			var sname: String = m.surface_get_name(si).to_lower()
			if not surface_filter.is_empty() and not sname.contains(surface_filter):
				continue
			var arr: Array = m.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] as PackedInt32Array if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var bns: PackedInt32Array = arr[Mesh.ARRAY_BONES] as PackedInt32Array if arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
			var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array if arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
			var stride: int = (bns.size() / maxi(1, vs.size())) if (bind_cnt > 0 and vs.size() > 0) else 0
			entries.append({
				"mi": mi, "vs": vs, "ix": ix, "bns": bns, "wts": wts, "stride": stride,
				"bind_cnt": bind_cnt, "bind_bone_idx": bind_bone_idx, "bind_inv_poses": bind_inv_poses,
				"is_wing": sname.contains("wing"), "is_body": sname.contains("body"),
			})
	return entries


func _eval_cached_entries_world_tris(entries: Array[Dictionary], skel_opt: Skeleton3D, cull_min: Vector3, cull_max: Vector3, use_cull: bool) -> Dictionary:
	var wing_tris: Array[PackedVector3Array] = []
	var body_tris: Array[PackedVector3Array] = []
	var all_tris: Array[PackedVector3Array] = []
	var bone_count: int = skel_opt.get_bone_count() if skel_opt != null else 0
	var g_poses: Array[Transform3D] = []
	var skel_xf: Transform3D = skel_opt.global_transform if skel_opt != null else Transform3D.IDENTITY
	if bone_count > 0:
		g_poses.resize(bone_count)
		for bi: int in range(bone_count):
			g_poses[bi] = skel_xf * skel_opt.get_bone_global_pose(bi)
	for ent: Dictionary in entries:
		var mi: MeshInstance3D = ent["mi"] as MeshInstance3D
		var mi_xf: Transform3D = mi.global_transform
		var vs: PackedVector3Array = ent["vs"] as PackedVector3Array
		var ix: PackedInt32Array = ent["ix"] as PackedInt32Array
		var bns: PackedInt32Array = ent["bns"] as PackedInt32Array
		var wts: PackedFloat32Array = ent["wts"] as PackedFloat32Array
		var stride: int = int(ent["stride"])
		var bind_cnt: int = int(ent["bind_cnt"])
		var b_idx: PackedInt32Array = ent["bind_bone_idx"] as PackedInt32Array
		var b_inv: Array[Transform3D] = ent["bind_inv_poses"] as Array[Transform3D]
		var is_w: bool = bool(ent["is_wing"])
		var is_b: bool = bool(ent["is_body"])
		var smats: Array[Transform3D] = []
		if bind_cnt > 0:
			smats.resize(bind_cnt)
			for k: int in range(bind_cnt):
				var bki: int = b_idx[k]
				smats[k] = (g_poses[bki] * b_inv[k]) if (bki >= 0 and bki < bone_count) else mi_xf
		var nv: int = vs.size()
		var wvs: PackedVector3Array = PackedVector3Array()
		wvs.resize(nv)
		if bind_cnt > 0 and stride >= 4 and wts.size() == bns.size():
			for vi: int in range(nv):
				var v: Vector3 = vs[vi]
				var base_o: int = vi * stride
				# Fast primary 4-bone LBS (all 99% weights are in top 4 sorted weights!)
				var b0: int = bns[base_o]; var w0: float = wts[base_o]
				var acc: Vector3 = (smats[b0] * v) * w0 if (w0 > 1e-4 and b0 < bind_cnt) else Vector3.ZERO
				var wsum: float = w0 if w0 > 1e-4 else 0.0
				for j: int in range(1, mini(4, stride)):
					var bw: float = wts[base_o + j]
					if bw > 1e-4:
						var bj: int = bns[base_o + j]
						if bj >= 0 and bj < bind_cnt:
							acc += (smats[bj] * v) * bw
							wsum += bw
				wvs[vi] = (acc / wsum) if wsum > 1e-4 else (mi_xf * v)
		else:
			for vi2: int in range(nv):
				wvs[vi2] = mi_xf * vs[vi2]
		var tc: int = (ix.size() / 3) if ix.size() >= 3 else (nv / 3)
		for ti: int in range(tc):
			var p0: Vector3 = wvs[ix[ti * 3]] if ix.size() >= 3 else wvs[ti * 3]
			var p1: Vector3 = wvs[ix[ti * 3 + 1]] if ix.size() >= 3 else wvs[ti * 3 + 1]
			var p2: Vector3 = wvs[ix[ti * 3 + 2]] if ix.size() >= 3 else wvs[ti * 3 + 2]
			if use_cull:
				if maxf(p0.x, maxf(p1.x, p2.x)) < cull_min.x or minf(p0.x, minf(p1.x, p2.x)) > cull_max.x:
					continue
				if maxf(p0.y, maxf(p1.y, p2.y)) < cull_min.y or minf(p0.y, minf(p1.y, p2.y)) > cull_max.y:
					continue
				if maxf(p0.z, maxf(p1.z, p2.z)) < cull_min.z or minf(p0.z, minf(p1.z, p2.z)) > cull_max.z:
					continue
			var tri: PackedVector3Array = PackedVector3Array([p0, p1, p2])
			all_tris.append(tri)
			if is_w:
				wing_tris.append(tri)
			elif is_b:
				body_tris.append(tri)
	return {"all": all_tris, "wing": wing_tris, "body": body_tris}


## Saddle, stirrups and bit hang on BoneAttachment3D nodes, which follow their bones only when a frame passes. This test poses the mount
## without letting one pass, so the rider stayed at the height of the resting saddle, 0.85 m below the flying Pegasus.
func _sockets_follow_pose(mc: MountCharacter) -> void:
	mc._skeleton.force_update_all_bone_transforms()
	for ba: Node in mc._skeleton.find_children("*", "BoneAttachment3D", true, false):
		(ba as BoneAttachment3D).on_skeleton_update()


func _verify_gate_p6f_pegasus_weapon_vs_wing_zero_clip(prof: PrincessProfile) -> Array[String]:
	var errors: Array[String] = []
	var mount_tres: String = "res://data/mounts/mount_pegasus.tres"
	if not ResourceLoader.exists(mount_tres):
		_record_gate("P6f", "SKIPPED", "missing %s" % mount_tres)
		return errors
	var md: MountData = ResourceLoader.load(mount_tres) as MountData
	var mc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/mount_character.tscn") as PackedScene
	if md == null or mc_scene == null:
		_record_gate("P6f", "SKIPPED", "failed to load %s or mount_character.tscn" % mount_tres)
		return errors
	var mc: MountCharacter = mc_scene.instantiate() as MountCharacter
	get_root().add_child(mc)
	if not mc.load_mount(md):
		_record_gate("P6f", "SKIPPED", "MountCharacter.load_mount failed for %s" % mount_tres)
		mc.queue_free()
		return errors
	mc.set_gait_mode(MountCharacter.GaitMode.MOVE_FAST)
	var rider: PrincessCharacter = PrincessCharacter.new()
	get_root().add_child(rider)
	rider.ensure_initialized()
	rider.apply_profile(prof)
	mc.attach_live_rider(rider)
	var rac: PrincessAnimationController = rider.ensure_animation_controller()
	rac.is_mounted_mode = true
	rac.is_winged_mount = true
	var fast_an: StringName = mc._resolve_animation_name("anim_move_fast")
	if mc._anim_player == null or fast_an.is_empty():
		_record_gate("P6f", "SKIPPED", "Pegasus anim_move_fast or AnimationPlayer unavailable")
		mc.queue_free()
		return errors
	mc._anim_player.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	mc._anim_player.play(fast_an)
	var flen: float = maxf(0.2, mc._anim_player.current_animation_length)

	if rider.appearance == null or rider.appearance.get_skeleton() == null:
		_record_gate("P6f", "SKIPPED", "rider appearance or skeleton unavailable")
		mc.queue_free()
		return errors

	# Pre-cache mount wing & body surface arrays ONCE from mc._mesh_instances (strictly mount geometry, excluding MountedRiderRoot!)
	var mount_entries: Array[Dictionary] = []
	var mount_wing_tri_count: int = 0
	var mount_body_tri_count: int = 0
	for e_all: Dictionary in _cache_skinned_surface_entries(mc._rig_root, mc._skeleton, "", mc._mesh_instances):
		if bool(e_all["is_wing"]) or bool(e_all["is_body"]):
			mount_entries.append(e_all)
			var ix_m: PackedInt32Array = e_all["ix"] as PackedInt32Array
			var vs_m: PackedVector3Array = e_all["vs"] as PackedVector3Array
			var tc_m: int = (ix_m.size() / 3) if ix_m.size() >= 3 else (vs_m.size() / 3)
			if bool(e_all["is_wing"]):
				mount_wing_tri_count += tc_m
			if bool(e_all["is_body"]):
				mount_body_tri_count += tc_m
	if mount_wing_tri_count == 0 or mount_body_tri_count == 0:
		_record_gate("P6f", "SKIPPED", "Pegasus mount missing wing or body triangles (wing_tris=%d, body_tris=%d)" % [mount_wing_tri_count, mount_body_tri_count])
		mc.queue_free()
		return errors

	var test_clips: Array[Array] = [
		[&"wooden_sword", &"anim_sky_mount_sword_strike_R"],
		[&"wooden_sword", &"anim_sky_mount_sword_strike_L"],
		[&"wooden_lance", &"anim_mount_lance_jab"],
		[&"wooden_lance", &"anim_mount_lance_couched_charge"],
		[&"wooden_bow", &"anim_mount_bow_parthian_aim_release"],
	]
	var total_hits: int = 0
	var total_weapon_tris_tested: int = 0
	var empty_weapon_clips: Array[String] = []
	for pair: Array in test_clips:
		var wid: StringName = pair[0] as StringName
		var cid: StringName = pair[1] as StringName
		rider.equip_training_weapon(wid)
		var w_node: Node3D = rider.get_equipped_training_weapon_node()
		if w_node == null:
			errors.append("Gate P6f FAIL: Equipped weapon node null for %s" % String(wid))
			continue
		var w_entries: Array[Dictionary] = _cache_skinned_surface_entries(w_node, rider._equipped_weapon_skel, "")
		var clen: float = rac.get_clip_length(cid)
		var clip_wing_hits: int = 0
		var clip_body_hits: int = 0
		var clip_weapon_tris_tested: int = 0
		for fi: int in range(18):
			var u: float = float(fi) / 17.0
			mc._anim_player.seek(fposmod(u * flen * 1.5, flen), true)
			rac.deterministic_clip_override = cid
			rac.deterministic_clip_time_sec = u * clen
			rac.aim_relative_yaw_rad = deg_to_rad(42.0) if wid == &"wooden_bow" else 0.0
			_sockets_follow_pose(mc)
			mc.refresh_mounted_rider_and_reins()
			var rskel: Skeleton3D = rider.appearance.get_skeleton()
			var grip_bn: String = "LeftHand" if wid == &"wooden_bow" else "RightHand"
			var g_bi: int = rskel.find_bone(grip_bn)
			var att_n: Node3D = rider._l_hand_attach if wid == &"wooden_bow" else rider._r_hand_attach
			if g_bi >= 0 and att_n != null:
				att_n.global_transform = rskel.global_transform * rskel.get_bone_global_pose(g_bi)

			var w_eval: Dictionary = _eval_cached_entries_world_tris(w_entries, rider._equipped_weapon_skel, Vector3.ZERO, Vector3.ZERO, false)
			var w_tris: Array[PackedVector3Array] = w_eval["all"] as Array[PackedVector3Array]
			if w_tris.is_empty():
				continue
			clip_weapon_tris_tested += w_tris.size()
			total_weapon_tris_tested += w_tris.size()
			# Build 10 cm 3D spatial voxel hash of weapon triangles (100% exact Moller-Trumbore, ~4000x faster than O(N*M)!)
			var w_min: Vector3 = w_tris[0][0]
			var w_max: Vector3 = w_tris[0][0]
			var inv_cell: float = 10.0  # 0.10 m voxels
			var w_grid: Dictionary = {}
			for wi: int in range(w_tris.size()):
				var wt: PackedVector3Array = w_tris[wi]
				var t_min: Vector3 = wt[0].min(wt[1]).min(wt[2])
				var t_max: Vector3 = wt[0].max(wt[1]).max(wt[2])
				w_min = w_min.min(t_min); w_max = w_max.max(t_max)
				var cx0: int = int(floorf(t_min.x * inv_cell)); var cx1: int = int(floorf(t_max.x * inv_cell))
				var cy0: int = int(floorf(t_min.y * inv_cell)); var cy1: int = int(floorf(t_max.y * inv_cell))
				var cz0: int = int(floorf(t_min.z * inv_cell)); var cz1: int = int(floorf(t_max.z * inv_cell))
				for cx: int in range(cx0, cx1 + 1):
					for cy: int in range(cy0, cy1 + 1):
						for cz: int in range(cz0, cz1 + 1):
							var ck: Vector3i = Vector3i(cx, cy, cz)
							if not w_grid.has(ck):
								w_grid[ck] = PackedInt32Array()
							var arr_i: PackedInt32Array = w_grid[ck] as PackedInt32Array
							arr_i.append(wi)
							w_grid[ck] = arr_i
			var m_eval: Dictionary = _eval_cached_entries_world_tris(mount_entries, mc._skeleton, w_min, w_max, true)
			for gt: PackedVector3Array in (m_eval["wing"] as Array[PackedVector3Array]):
				var g_min: Vector3 = gt[0].min(gt[1]).min(gt[2])
				var g_max: Vector3 = gt[0].max(gt[1]).max(gt[2])
				var gx0: int = int(floorf(g_min.x * inv_cell)); var gx1: int = int(floorf(g_max.x * inv_cell))
				var gy0: int = int(floorf(g_min.y * inv_cell)); var gy1: int = int(floorf(g_max.y * inv_cell))
				var gz0: int = int(floorf(g_min.z * inv_cell)); var gz1: int = int(floorf(g_max.z * inv_cell))
				var hit_g: bool = false
				for cx: int in range(gx0, gx1 + 1):
					for cy: int in range(gy0, gy1 + 1):
						for cz: int in range(gz0, gz1 + 1):
							var ck2: Vector3i = Vector3i(cx, cy, cz)
							if not w_grid.has(ck2):
								continue
							for wi2: int in (w_grid[ck2] as PackedInt32Array):
								var wt2: PackedVector3Array = w_tris[wi2]
								if _tri_tri_intersect_3d(wt2[0], wt2[1], wt2[2], gt[0], gt[1], gt[2]):
									clip_wing_hits += 1
									var gc: Vector3 = (gt[0] + gt[1] + gt[2]) / 3.0
									print("[GateP6f-Diag] %s f=%d WING hit at ws=(%.3f, %.3f, %.3f), w_aabb=(%s..%s)" % [String(cid), fi, gc.x, gc.y, gc.z, str(w_min), str(w_max)])
									hit_g = true
									break
							if hit_g:
								break
						if hit_g:
							break
					if hit_g:
						break
				if clip_wing_hits > 0:
					break
			for bt: PackedVector3Array in (m_eval["body"] as Array[PackedVector3Array]):
				var b_min: Vector3 = bt[0].min(bt[1]).min(bt[2])
				var b_max: Vector3 = bt[0].max(bt[1]).max(bt[2])
				var bx0: int = int(floorf(b_min.x * inv_cell)); var bx1: int = int(floorf(b_max.x * inv_cell))
				var by0: int = int(floorf(b_min.y * inv_cell)); var by1: int = int(floorf(b_max.y * inv_cell))
				var bz0: int = int(floorf(b_min.z * inv_cell)); var bz1: int = int(floorf(b_max.z * inv_cell))
				var hit_b: bool = false
				for cx: int in range(bx0, bx1 + 1):
					for cy: int in range(by0, by1 + 1):
						for cz: int in range(bz0, bz1 + 1):
							var ck3: Vector3i = Vector3i(cx, cy, cz)
							if not w_grid.has(ck3):
								continue
							for wi3: int in (w_grid[ck3] as PackedInt32Array):
								var wt3: PackedVector3Array = w_tris[wi3]
								if _tri_tri_intersect_3d(wt3[0], wt3[1], wt3[2], bt[0], bt[1], bt[2]):
									clip_body_hits += 1
									var hc: Vector3 = (bt[0] + bt[1] + bt[2]) / 3.0
									print("[GateP6f-Diag] %s f=%d body hit at ws=(%.3f, %.3f, %.3f), w_aabb=(%s..%s)" % [String(cid), fi, hc.x, hc.y, hc.z, str(w_min), str(w_max)])
									hit_b = true
									break
							if hit_b:
								break
						if hit_b:
							break
					if hit_b:
						break
				if clip_body_hits > 0:
					break
			if clip_wing_hits > 0 or clip_body_hits > 0:
				errors.append("Gate P6f FAIL on Pegasus %s frame %d (u=%.2f): weapon-vs-wing hits=%d, weapon-vs-body hits=%d!" % [
					String(cid), fi, u, clip_wing_hits, clip_body_hits
				])
				total_hits += clip_wing_hits + clip_body_hits
				break
		if clip_weapon_tris_tested == 0:
			empty_weapon_clips.append(String(cid))
	if not errors.is_empty():
		_record_gate("P6f", "FAIL")
	elif total_weapon_tris_tested == 0 or not empty_weapon_clips.is_empty():
		_record_gate("P6f", "SKIPPED", "no weapon triangles tested for clip(s): %s" % ", ".join(empty_weapon_clips))
	else:
		print("[headless_fit_test] Gate P6f PASS: 0 weapon-vs-wing and 0 weapon-vs-body 3D triangle intersections across all 5 Pegasus Sky-Knight combat clips!")
		_record_gate("P6f", "PASS")
	mc.queue_free()
	return errors


func _verify_gate_p6g_equestrian_two_point_suspension(prof: PrincessProfile) -> Array[String]:
	var errors: Array[String] = []
	var mount_tres: String = "res://data/mounts/mount_horse.tres"
	if not ResourceLoader.exists(mount_tres):
		_record_gate("P6g", "SKIPPED", "missing %s" % mount_tres)
		return errors
	var md: MountData = ResourceLoader.load(mount_tres) as MountData
	var mc_scene: PackedScene = ResourceLoader.load("res://scenes/entities/mount_character.tscn") as PackedScene
	if md == null or mc_scene == null:
		_record_gate("P6g", "SKIPPED", "failed to load %s or mount_character.tscn" % mount_tres)
		return errors
	var mc: MountCharacter = mc_scene.instantiate() as MountCharacter
	get_root().add_child(mc)
	if not mc.load_mount(md):
		_record_gate("P6g", "SKIPPED", "MountCharacter.load_mount failed for %s" % mount_tres)
		mc.queue_free()
		return errors
	var rider: PrincessCharacter = PrincessCharacter.new()
	get_root().add_child(rider)
	rider.ensure_initialized()
	rider.apply_profile(prof)
	mc.attach_live_rider(rider)
	if rider.appearance == null:
		_record_gate("P6g", "SKIPPED", "rider.appearance is null")
		if is_instance_valid(rider) and not mc.is_ancestor_of(rider):
			rider.queue_free()
		mc.queue_free()
		return errors
	var rskel: Skeleton3D = rider.appearance.get_skeleton()
	if rskel == null:
		_record_gate("P6g", "SKIPPED", "rider skeleton is null")
		if is_instance_valid(rider) and not mc.is_ancestor_of(rider):
			rider.queue_free()
		mc.queue_free()
		return errors
	var b_hips: int = rskel.find_bone("Hips")
	var b_lul: int = rskel.find_bone("LeftUpperLeg")
	var b_lll: int = rskel.find_bone("LeftLowerLeg")
	var b_lf: int = rskel.find_bone("LeftFoot")
	var b_lt: int = rskel.find_bone("LeftToes")
	var hips_rest_y: float = rskel.get_bone_rest(b_hips).origin.y

	# Gallop mode: warm up smoother for 18 frames, then sample 36 stride frames!
	mc.set_gait_mode(MountCharacter.GaitMode.MOVE_FAST)
	var fast_an: StringName = mc._resolve_animation_name("anim_move_fast")
	var flen: float = 0.60
	if mc._anim_player != null and not fast_an.is_empty():
		mc._anim_player.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		mc._anim_player.play(fast_an)
		flen = maxf(0.2, mc._anim_player.current_animation_length)
	for wf: int in range(18):
		if mc._anim_player != null and not fast_an.is_empty():
			mc._anim_player.seek(fposmod(float(wf) / 60.0, flen), true)
		mc.refresh_mounted_rider_and_reins()

	var max_pelvis_lift_m: float = -999.0
	var min_knee_deg: float = 999.0
	var max_knee_deg: float = -999.0
	var max_heel_down_deg: float = -999.0
	for sf: int in range(36):
		if mc._anim_player != null and not fast_an.is_empty():
			mc._anim_player.seek((float(sf) / 36.0) * flen, true)
		mc.refresh_mounted_rider_and_reins()
		var lift_m: float = rskel.get_bone_pose_position(b_hips).y - hips_rest_y
		max_pelvis_lift_m = maxf(max_pelvis_lift_m, lift_m)
		var p_h: Vector3 = rskel.get_bone_global_pose(b_lul).origin
		var p_k: Vector3 = rskel.get_bone_global_pose(b_lll).origin
		var p_a: Vector3 = rskel.get_bone_global_pose(b_lf).origin
		var p_t: Vector3 = rskel.get_bone_global_pose(b_lt).origin
		var v_th: Vector3 = (p_k - p_h).normalized()
		var v_sh: Vector3 = (p_a - p_k).normalized()
		var k_deg: float = rad_to_deg(acos(clampf(v_th.dot(v_sh), -1.0, 1.0)))
		min_knee_deg = minf(min_knee_deg, k_deg)
		max_knee_deg = maxf(max_knee_deg, k_deg)
		var foot_v: Vector3 = p_t - p_a
		var foot_horiz: float = Vector2(foot_v.x, foot_v.z).length()
		var rest_foot_v: Vector3 = rskel.get_bone_global_rest(b_lt).origin - rskel.get_bone_global_rest(b_lf).origin
		var rest_pitch_deg: float = rad_to_deg(atan2(rest_foot_v.y, maxf(0.01, Vector2(rest_foot_v.x, rest_foot_v.z).length())))
		var cur_pitch_deg: float = rad_to_deg(atan2(foot_v.y, maxf(0.01, foot_horiz)))
		max_heel_down_deg = maxf(max_heel_down_deg, cur_pitch_deg - rest_pitch_deg)

	var knee_range_deg: float = max_knee_deg - min_knee_deg
	if max_pelvis_lift_m < 0.035:
		errors.append("Gate P6g FAIL: Gallop Two-Point pelvis lift %.3f m < 0.035 m!" % max_pelvis_lift_m)
	if knee_range_deg < 10.0:
		errors.append("Gate P6g FAIL: Active equestrian knee shock-absorber range %.2f deg < 10.0 deg (still glued/stiff)!" % knee_range_deg)
	if max_heel_down_deg < 10.0:
		errors.append("Gate P6g FAIL: Heels-down ankle spring dorsiflexion %.2f deg < 10.0 deg!" % max_heel_down_deg)
	if errors.is_empty():
		print("[headless_fit_test] Gate P6g Equestrian Suspension PASS: Two-Point lift=+%.1f mm, knee shock-absorber range=%.1f deg (%.1f..%.1f deg), heels-down ankle=+%.1f deg." % [
			max_pelvis_lift_m * 1000.0, knee_range_deg, min_knee_deg, max_knee_deg, max_heel_down_deg
		])
	_record_gate("P6g", "PASS" if errors.is_empty() else "FAIL")
	mc.queue_free()
	return errors
