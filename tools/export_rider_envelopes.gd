extends SceneTree
## Rider envelope exporter (Wave R9): seats the SAME default clothed Princess rider that
## `headless_mount_audit.gd` G23/G24 use, then writes the rider triangles (Blender axes) so Blender
## can solve wing/tack clearance against the REAL rider instead of hand-guessed boxes.
##
## Usage: godot --headless --path <proj> --script res://tools/export_rider_envelopes.gd [-- --mount=mount_lion,mount_horse --diag --gait=fast|idle|signature]
##
## Output: res://assets/mounts/rider_envelopes/<id>_rider_env.bin  (little-endian, format v2)
##   int32   version (=2)
##   int32   n_sets
##   int32   n_wing_tris        (G23 semantics: rider body excl. 0.125 m stirrup spheres + ALL garments)
##   int32   n_tack_tris        (G24 semantics: rider body excl. 0.135 m stirrup + 3 saddle-seat spheres, no garments)
##   float32 saddle_rest_bl[3]  SaddleAnchor origin at rest
##   float32 stirrup_l_bl[3], stirrup_r_bl[3]  Stirrup sockets at rest
##   float32 wing_tris[n_wing_tris*9]   rider triangles at the REST set, Blender axes bl=(x,-z,y), mount-char local space
##   float32 tack_tris[n_tack_tris*9]
##   n_sets x { int32 name_len, utf8 name ("rest","anim_idle@f00",...), float32 A[12], float32 saddle_bl[3] }
##     A = row-major 3x4 affine (Blender axes) mapping the REST triangles to this set:  p' = A[:, :3] @ p + A[:, 3]
##     (the rider is rigid to the SaddleAnchor bone, exactly as in the audit, so only the saddle pose differs per set;
##      this is the exact same data as 97 full copies but ~97x smaller).
## Only triangles with saddle-local y < SaddleAnchor.y + 0.70 m are kept.

const MOUNT_CHAR_SCENE_PATH: String = "res://scenes/entities/mount_character.tscn"
const OUT_DIR: String = "res://assets/mounts/rider_envelopes"
const ENV_VERSION: int = 2
const KEEP_BELOW_SADDLE_Y: float = 0.70
const FRAMES_PER_CLIP: int = 24
const ALL_IDS: PackedStringArray = [
	"mount_pony", "mount_horse", "mount_unicorn", "mount_kirin", "mount_lion",
	"mount_pegasus", "mount_griffin", "mount_wyvern", "mount_alicorn", "mount_dragon",
]
const CLIPS: PackedStringArray = ["anim_idle", "anim_move_slow", "anim_move_fast", "anim_signature"]

var _diag: bool = false
var _gait: MountCharacter.GaitMode = MountCharacter.GaitMode.MOVE_FAST


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var filter_ids: PackedStringArray = PackedStringArray()
	for ua: String in OS.get_cmdline_user_args():
		if ua.begins_with("--mount="):
			filter_ids = ua.substr("--mount=".length()).split(",", false)
		elif ua == "--diag":
			_diag = true
		elif ua.begins_with("--gait="):
			var g: String = ua.substr("--gait=".length()).to_lower()
			if g == "idle":
				_gait = MountCharacter.GaitMode.IDLE
			elif g == "signature":
				_gait = MountCharacter.GaitMode.SIGNATURE
			elif g == "slow":
				_gait = MountCharacter.GaitMode.MOVE_SLOW
	var abs_dir: String = ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var gdi: FileAccess = FileAccess.open(OUT_DIR + "/.gdignore", FileAccess.WRITE)
	if gdi != null:
		gdi.store_string("")
		gdi.close()

	var scene: PackedScene = ResourceLoader.load(MOUNT_CHAR_SCENE_PATH) as PackedScene
	var root_node: Node3D = Node3D.new()
	root_node.name = "EnvExportRoot"
	root.add_child(root_node)
	var n_ok: int = 0
	var failures: int = 0
	for id_str: String in ALL_IDS:
		if not filter_ids.is_empty() and not filter_ids.has(id_str):
			continue
		var md: MountData = ResourceLoader.load("res://data/mounts/%s.tres" % id_str) as MountData
		if md == null:
			printerr("[export_rider_envelopes] FAIL: cannot load MountData %s" % id_str)
			failures += 1
			continue
		var mc: MountCharacter = scene.instantiate() as MountCharacter
		root_node.add_child(mc)
		if not mc.load_mount(md, md.default_config):
			printerr("[export_rider_envelopes] FAIL: load_mount %s" % id_str)
			failures += 1
			mc.queue_free()
			continue
		var res: Dictionary = await _export_one(mc, md)
		if bool(res.get("ok", false)):
			n_ok += 1
		else:
			failures += 1
		root_node.remove_child(mc)
		mc.free()
		await process_frame
	print("[export_rider_envelopes] DONE ok=%d failures=%d" % [n_ok, failures])
	quit(0 if failures == 0 else 1)


func _export_one(mc: MountCharacter, md: MountData) -> Dictionary:
	var id_str: String = String(md.id)
	var skel: Skeleton3D = mc.get_skeleton()
	var ap: AnimationPlayer = mc.get_animation_player()
	if skel == null or ap == null:
		printerr("[export_rider_envelopes] FAIL: %s missing skeleton/animation player" % id_str)
		return {"ok": false}
	var inv_mc: Transform3D = mc.global_transform.affine_inverse()

	# Same preparation as headless_mount_audit.gd G23/G24 (gait MOVE_FAST seat offset, frozen alive modifier, rest pose).
	mc.set_gait_mode(_gait)
	mc.set_frozen_for_turntable(true)
	ap.stop()
	skel.reset_bone_poses()
	skel.force_update_all_bone_transforms()
	var r_prof: PrincessProfile = PrincessProfile.new()
	mc.set_rider_visible(true, r_prof)
	await process_frame
	ap.stop()
	skel.reset_bone_poses()
	skel.force_update_all_bone_transforms()
	await process_frame

	var saddle_node: Node3D = mc.find_child("SaddleAnchor", true, false) as Node3D
	var rider_char: PrincessCharacter = mc.get_rider_character()
	var rider_skel: Skeleton3D = rider_char.appearance.get_skeleton() if (rider_char != null and rider_char.appearance != null) else null
	if saddle_node == null or rider_char == null or rider_skel == null:
		printerr("[export_rider_envelopes] FAIL: %s missing SaddleAnchor/rider" % id_str)
		return {"ok": false}

	# Saddle bone attachment (identical to the audit)
	var saddle_bone_idx: int = -1
	var saddle_local_in_bone: Transform3D = Transform3D.IDENTITY
	var ba_node: BoneAttachment3D = saddle_node as BoneAttachment3D
	if ba_node == null and saddle_node.get_parent() is BoneAttachment3D:
		ba_node = saddle_node.get_parent() as BoneAttachment3D
	if ba_node != null and not String(ba_node.bone_name).is_empty():
		saddle_bone_idx = skel.find_bone(String(ba_node.bone_name))
	if saddle_bone_idx < 0:
		for cand_sb: String in ["Spine_02", "Spine2", "Spine_03", "Chest"]:
			var cbi: int = skel.find_bone(cand_sb)
			if cbi >= 0:
				saddle_bone_idx = cbi
				break
	if saddle_bone_idx >= 0:
		saddle_local_in_bone = (skel.global_transform * skel.get_bone_global_pose(saddle_bone_idx)).affine_inverse() * saddle_node.global_transform

	# Rider pose: reset + analytical seated/IK modifier, exactly as the audit does
	rider_skel.reset_bone_poses()
	var smod: Node = rider_skel.get_node_or_null("RiderSeatedModifier3D")
	if smod != null and smod.has_method("_process_modification_with_delta"):
		smod.call("_process_modification_with_delta", 1.0 / 60.0)
	rider_skel.force_update_all_bone_transforms()

	var inv_saddle: Transform3D = saddle_node.global_transform.affine_inverse()
	var stirrup_excl: PackedVector3Array = PackedVector3Array()
	var st_bl: Array[Vector3] = []
	for st_name: String in ["Stirrup_L", "Stirrup_R"]:
		var st_n: Node3D = mc.find_child(st_name, true, false) as Node3D
		if st_n != null:
			stirrup_excl.append(inv_saddle * st_n.global_position)
			st_bl.append(_to_bl(inv_mc * st_n.global_position))
		else:
			st_bl.append(Vector3.ZERO)

	# Partition rider surfaces (copy of the audit's rider_surfs / rider_garment_surfs_g23 logic)
	var rider_surfs: Array[Dictionary] = []
	var garment_surfs: Array[Dictionary] = []
	var cloth_cage_bones: Dictionary = {}
	for bi: int in range(rider_skel.get_bone_count()):
		var bnl: String = rider_skel.get_bone_name(bi).to_lower()
		if bnl.begins_with("skirt_") or bnl.begins_with("cape_") or bnl.begins_with("coat_"):
			cloth_cage_bones[bi] = true
	for rmi: MeshInstance3D in rider_char.appearance.get_mesh_instances():
		if rmi.mesh == null or not rmi.visible:
			continue
		var rnl: String = rmi.name.to_lower()
		if rnl.contains("hair") or rnl.contains("bangs") or rnl.contains("scalp") or rnl.contains("eyelash") or rnl.contains("brow"):
			continue
		if rnl.contains("body") or rnl.contains("face"):
			for s: int in range(rmi.mesh.get_surface_count()):
				var smat: Material = rmi.get_active_material(s)
				var rsc: Dictionary = _extract_cache(rmi, s, rider_skel)
				if rsc.is_empty():
					continue
				var is_cloth: bool = false
				if smat is ShaderMaterial:
					var cl_blend: Variant = (smat as ShaderMaterial).get_shader_parameter("cloth_lattice_blend")
					if cl_blend is float and float(cl_blend) > 0.01:
						is_cloth = true
				if (not is_cloth) and bool(rsc["is_skinned"]) and not cloth_cage_bones.is_empty():
					var bind_to_skel: PackedInt32Array = rsc["bind_to_skel"] as PackedInt32Array
					var rbones: PackedInt32Array = rsc["bones"] as PackedInt32Array
					var rweights: PackedFloat32Array = rsc["weights"] as PackedFloat32Array
					var rstride: int = int(rsc["stride"])
					var rverts: PackedVector3Array = rsc["verts"] as PackedVector3Array
					var cloth_v: int = 0
					for vi: int in range(rverts.size()):
						var cw: float = 0.0
						var b0: int = vi * rstride
						for k: int in range(rstride):
							var w: float = rweights[b0 + k]
							if w > 0.0001:
								var bi2: int = rbones[b0 + k]
								if bi2 >= 0 and bi2 < bind_to_skel.size() and cloth_cage_bones.has(bind_to_skel[bi2]):
									cw += w
						if cw >= 0.25:
							cloth_v += 1
					if rverts.size() > 0 and float(cloth_v) / float(rverts.size()) >= 0.25:
						is_cloth = true
				if not is_cloth:
					rider_surfs.append(rsc)
				else:
					garment_surfs.append(rsc)
		else:
			for s: int in range(rmi.mesh.get_surface_count()):
				var rsc2: Dictionary = _extract_cache(rmi, s, rider_skel)
				if not rsc2.is_empty():
					garment_surfs.append(rsc2)

	var g24_excl: PackedVector3Array = PackedVector3Array(stirrup_excl)
	g24_excl.append(Vector3(0.0, 0.05, 0.0))
	g24_excl.append(Vector3(-0.16, 0.03, -0.06))
	g24_excl.append(Vector3(0.16, 0.03, -0.06))
	var wing_saddle: PackedVector3Array = _collect(rider_surfs, rider_skel, inv_saddle, stirrup_excl, 0.125)
	wing_saddle.append_array(_collect(garment_surfs, rider_skel, inv_saddle))
	var tack_saddle: PackedVector3Array = _collect(rider_surfs, rider_skel, inv_saddle, g24_excl, 0.135)
	wing_saddle = _keep_below(wing_saddle)
	tack_saddle = _keep_below(tack_saddle)

	# Wave R9.2: Union posed rider hand/arm/boot triangles at t=0.0 and t=0.5*len of all 4 clips
	# back into SaddleAnchor-rest space (keeps Format v2 100% identical while covering live ReinBit/Stirrup IK!).
	var r_pose_bones: PackedInt32Array = PackedInt32Array()
	for rbn: String in ["LeftHand", "RightHand", "LeftLowerArm", "RightLowerArm", "LeftFoot", "RightFoot"]:
		var rbi: int = rider_skel.find_bone(rbn)
		if rbi >= 0:
			r_pose_bones.append(rbi)
	var posed_rad2: float = 0.24 * 0.24
	for aname: String in CLIPS:
		if not ap.has_animation(aname):
			continue
		var anim_p: Animation = ap.get_animation(aname)
		for frac: float in [0.0, 0.5]:
			ap.play(aname, 0.0)
			ap.seek(anim_p.length * frac, true)
			skel.force_update_all_bone_transforms()
			rider_skel.reset_bone_poses()
			mc.refresh_mounted_rider_and_reins()
			var live_s: Transform3D = (skel.global_transform * skel.get_bone_global_pose(saddle_bone_idx) * saddle_local_in_bone) if saddle_bone_idx >= 0 else saddle_node.global_transform
			var inv_live_s: Transform3D = live_s.affine_inverse()
			var live_anchors: PackedVector3Array = PackedVector3Array()
			for rbi: int in r_pose_bones:
				live_anchors.append(inv_live_s * (rider_skel.global_transform * rider_skel.get_bone_global_pose(rbi).origin))
			var live_st_excl: PackedVector3Array = PackedVector3Array()
			for st_name: String in ["Stirrup_L", "Stirrup_R"]:
				var st_n: Node3D = mc.find_child(st_name, true, false) as Node3D
				if st_n != null:
					live_st_excl.append(inv_live_s * st_n.global_position)
			var p_tris: PackedVector3Array = _collect(rider_surfs, rider_skel, inv_live_s, live_st_excl, 0.125)
			p_tris.append_array(_collect(garment_surfs, rider_skel, inv_live_s))
			for ti: int in range(p_tris.size() / 3):
				var a: Vector3 = p_tris[ti * 3]
				var b: Vector3 = p_tris[ti * 3 + 1]
				var c: Vector3 = p_tris[ti * 3 + 2]
				var cent: Vector3 = (a + b + c) * (1.0 / 3.0)
				if cent.y >= KEEP_BELOW_SADDLE_Y:
					continue
				var near_limb: bool = false
				for anc: Vector3 in live_anchors:
					if cent.distance_squared_to(anc) <= posed_rad2:
						near_limb = true
						break
				if near_limb:
					wing_saddle.append(a)
					wing_saddle.append(b)
					wing_saddle.append(c)
	ap.stop()
	skel.reset_bone_poses()
	skel.force_update_all_bone_transforms()
	rider_skel.reset_bone_poses()
	mc.refresh_mounted_rider_and_reins()

	if _diag:
		_print_diag(id_str, mc, rider_char, rider_skel, inv_saddle, inv_mc, saddle_node)

	# Rest-set rider in mc space -> Blender axes
	var live0: Transform3D = (skel.global_transform * skel.get_bone_global_pose(saddle_bone_idx) * saddle_local_in_bone) if saddle_bone_idx >= 0 else saddle_node.global_transform
	var p0: Transform3D = (live0.affine_inverse() * mc.global_transform).affine_inverse()
	var wing_bl: PackedFloat32Array = _tris_to_bl_floats(wing_saddle, p0)
	var tack_bl: PackedFloat32Array = _tris_to_bl_floats(tack_saddle, p0)
	var saddle_rest_bl: Vector3 = _to_bl(inv_mc * saddle_node.global_position)

	var sets: Array[Dictionary] = []
	sets.append(_make_set("rest", p0, p0, live0, inv_mc))
	for aname: String in CLIPS:
		if not ap.has_animation(aname):
			continue
		var anim: Animation = ap.get_animation(aname)
		for fi: int in range(FRAMES_PER_CLIP):
			ap.play(aname, 0.0)
			ap.seek((float(fi) / float(FRAMES_PER_CLIP)) * anim.length, true)
			skel.force_update_all_bone_transforms()
			var live: Transform3D = (skel.global_transform * skel.get_bone_global_pose(saddle_bone_idx) * saddle_local_in_bone) if saddle_bone_idx >= 0 else saddle_node.global_transform
			var pk: Transform3D = (live.affine_inverse() * mc.global_transform).affine_inverse()
			sets.append(_make_set("%s@f%02d" % [aname, fi], pk, p0, live, inv_mc))
	ap.stop()
	skel.reset_bone_poses()
	skel.force_update_all_bone_transforms()
	mc.set_rider_visible(false)
	mc.set_frozen_for_turntable(false)

	var out_path: String = "%s/%s_rider_env.bin" % [OUT_DIR, id_str]
	var f: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		printerr("[export_rider_envelopes] FAIL: cannot write %s (err %d)" % [out_path, FileAccess.get_open_error()])
		return {"ok": false}
	f.store_32(ENV_VERSION)
	f.store_32(sets.size())
	f.store_32(wing_bl.size() / 9)
	f.store_32(tack_bl.size() / 9)
	_store_v3(f, saddle_rest_bl)
	_store_v3(f, st_bl[0])
	_store_v3(f, st_bl[1])
	f.store_buffer(wing_bl.to_byte_array())
	f.store_buffer(tack_bl.to_byte_array())
	for st: Dictionary in sets:
		var nb: PackedByteArray = String(st["name"]).to_utf8_buffer()
		f.store_32(nb.size())
		f.store_buffer(nb)
		f.store_buffer((st["a"] as PackedFloat32Array).to_byte_array())
		_store_v3(f, st["saddle_bl"] as Vector3)
	f.close()
	var size_kb: float = float(FileAccess.get_file_as_bytes(out_path).size()) / 1024.0
	print("[export_rider_envelopes] %-14s sets=%d wing_tris=%5d tack_tris=%5d saddle_bl=(%+.3f,%+.3f,%+.3f) -> %s (%.0f KB)" % [
		id_str, sets.size(), wing_bl.size() / 9, tack_bl.size() / 9, saddle_rest_bl.x, saddle_rest_bl.y, saddle_rest_bl.z, out_path, size_kb,
	])
	return {"ok": true}


func _make_set(set_name: String, pk: Transform3D, p0: Transform3D, live: Transform3D, inv_mc: Transform3D) -> Dictionary:
	# T maps rest mc-space points to this set's mc-space points; conjugated into Blender axes.
	var t: Transform3D = pk * p0.affine_inverse()
	var o: Vector3 = _to_bl(t * _from_bl(Vector3.ZERO))
	var cx: Vector3 = _to_bl(t * _from_bl(Vector3(1.0, 0.0, 0.0))) - o
	var cy: Vector3 = _to_bl(t * _from_bl(Vector3(0.0, 1.0, 0.0))) - o
	var cz: Vector3 = _to_bl(t * _from_bl(Vector3(0.0, 0.0, 1.0))) - o
	var a: PackedFloat32Array = PackedFloat32Array([
		cx.x, cy.x, cz.x, o.x,
		cx.y, cy.y, cz.y, o.y,
		cx.z, cy.z, cz.z, o.z,
	])
	return {"name": set_name, "a": a, "saddle_bl": _to_bl(inv_mc * live.origin)}


func _store_v3(f: FileAccess, v: Vector3) -> void:
	f.store_float(v.x)
	f.store_float(v.y)
	f.store_float(v.z)


static func _to_bl(p: Vector3) -> Vector3:
	return Vector3(p.x, -p.z, p.y)


static func _from_bl(p: Vector3) -> Vector3:
	return Vector3(p.x, p.z, -p.y)


func _tris_to_bl_floats(tris_saddle: PackedVector3Array, saddle_to_mc: Transform3D) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(tris_saddle.size() * 3)
	for i: int in range(tris_saddle.size()):
		var b: Vector3 = _to_bl(saddle_to_mc * tris_saddle[i])
		out[i * 3] = b.x
		out[i * 3 + 1] = b.y
		out[i * 3 + 2] = b.z
	return out


func _keep_below(tris: PackedVector3Array) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for ti: int in range(tris.size() / 3):
		var a: Vector3 = tris[ti * 3]
		var b: Vector3 = tris[ti * 3 + 1]
		var c: Vector3 = tris[ti * 3 + 2]
		if (a.y + b.y + c.y) * (1.0 / 3.0) < KEEP_BELOW_SADDLE_Y:
			out.append(a)
			out.append(b)
			out.append(c)
	return out


func _print_diag(id_str: String, mc: MountCharacter, rider_char: PrincessCharacter, rider_skel: Skeleton3D, inv_saddle: Transform3D, inv_mc: Transform3D, saddle_node: Node3D) -> void:
	print("[diag] %s saddle_bl=(%+.3f,%+.3f,%+.3f) rider_rig_scale=%.3f" % [id_str, _to_bl(inv_mc * saddle_node.global_position).x, _to_bl(inv_mc * saddle_node.global_position).y, _to_bl(inv_mc * saddle_node.global_position).z, rider_char.get_rig_root().scale.y])
	for st_name: String in ["Stirrup_L", "Stirrup_R"]:
		var st_n: Node3D = mc.find_child(st_name, true, false) as Node3D
		if st_n != null:
			var sp: Vector3 = inv_saddle * st_n.global_position
			print("[diag]   %s saddle-local=(%+.3f,%+.3f,%+.3f)" % [st_name, sp.x, sp.y, sp.z])
	for fn: String in ["LeftFoot", "RightFoot", "LeftToes", "RightToes"]:
		var bi: int = rider_skel.find_bone(fn)
		if bi >= 0:
			var fp: Vector3 = inv_saddle * (rider_skel.global_transform * rider_skel.get_bone_global_pose(bi).origin)
			print("[diag]   rider %s saddle-local=(%+.3f,%+.3f,%+.3f)" % [fn, fp.x, fp.y, fp.z])
	for rmi: MeshInstance3D in rider_char.appearance.get_mesh_instances():
		if rmi.mesh == null or not rmi.visible:
			continue
		var lo: Vector3 = Vector3(1e9, 1e9, 1e9)
		var hi: Vector3 = Vector3(-1e9, -1e9, -1e9)
		var n_v: int = 0
		for s: int in range(rmi.mesh.get_surface_count()):
			var sc: Dictionary = _extract_cache(rmi, s, rider_skel)
			if sc.is_empty():
				continue
			var sv: PackedVector3Array = _skin_to_space(sc, rider_skel, inv_saddle)
			for p: Vector3 in sv:
				lo = lo.min(p)
				hi = hi.max(p)
				n_v += 1
		if n_v > 0:
			print("[diag]   mesh %-34s verts=%5d saddle-local AABB lo=(%+.3f,%+.3f,%+.3f) hi=(%+.3f,%+.3f,%+.3f)" % [rmi.name, n_v, lo.x, lo.y, lo.z, hi.x, hi.y, hi.z])


# ---- skinning helpers (verbatim semantics of headless_mount_audit.gd) ----

func _resolve_bind_bone(skel: Skeleton3D, skin_res: Skin, bind_idx: int) -> int:
	if bind_idx < 0 or bind_idx >= skin_res.get_bind_count():
		return -1
	var sk_bi: int = skin_res.get_bind_bone(bind_idx)
	if sk_bi >= 0:
		return sk_bi
	var b_name: StringName = skin_res.get_bind_name(bind_idx)
	if b_name != &"":
		return skel.find_bone(String(b_name))
	return -1


func _extract_cache(mi: MeshInstance3D, surf_idx: int, skel: Skeleton3D) -> Dictionary:
	var arr: Array = mi.mesh.surface_get_arrays(surf_idx)
	if arr.is_empty():
		return {}
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
	if verts.is_empty():
		return {}
	var idx_v: Variant = arr[Mesh.ARRAY_INDEX]
	var indices: PackedInt32Array = idx_v as PackedInt32Array if idx_v is PackedInt32Array else PackedInt32Array()
	if indices.is_empty():
		indices.resize(verts.size())
		for i: int in range(verts.size()):
			indices[i] = i
	var bones_v: Variant = arr[Mesh.ARRAY_BONES]
	var weights_v: Variant = arr[Mesh.ARRAY_WEIGHTS]
	var bones: PackedInt32Array = bones_v as PackedInt32Array if bones_v is PackedInt32Array else PackedInt32Array()
	var weights: PackedFloat32Array = weights_v as PackedFloat32Array if weights_v is PackedFloat32Array else PackedFloat32Array()
	var stride: int = (bones.size() / verts.size()) if (verts.size() > 0 and not bones.is_empty()) else 0
	var is_skinned: bool = (skel != null and mi.skin != null and stride > 0 and weights.size() == bones.size())
	var bind_to_skel: PackedInt32Array = PackedInt32Array()
	var bind_poses: Array[Transform3D] = []
	if is_skinned:
		var bc: int = mi.skin.get_bind_count()
		bind_to_skel.resize(bc)
		bind_poses.resize(bc)
		for bi: int in range(bc):
			bind_to_skel[bi] = _resolve_bind_bone(skel, mi.skin, bi)
			bind_poses[bi] = mi.skin.get_bind_pose(bi)
	return {
		"mi": mi, "verts": verts, "indices": indices, "bones": bones, "weights": weights,
		"stride": stride, "is_skinned": is_skinned, "bind_to_skel": bind_to_skel, "bind_poses": bind_poses,
	}


func _skin_to_space(sc: Dictionary, skel: Skeleton3D, inv_space: Transform3D) -> PackedVector3Array:
	var verts: PackedVector3Array = sc["verts"] as PackedVector3Array
	var out: PackedVector3Array = PackedVector3Array()
	out.resize(verts.size())
	var mi: MeshInstance3D = sc["mi"] as MeshInstance3D
	if not bool(sc["is_skinned"]) or skel == null:
		var xf: Transform3D = inv_space * mi.global_transform
		for i: int in range(verts.size()):
			out[i] = xf * verts[i]
		return out
	var skel_to_space: Transform3D = inv_space * skel.global_transform
	var bind_to_skel: PackedInt32Array = sc["bind_to_skel"] as PackedInt32Array
	var bind_poses: Array[Transform3D] = sc["bind_poses"] as Array[Transform3D]
	var bc: int = bind_to_skel.size()
	var bone_mats: Array[Transform3D] = []
	bone_mats.resize(bc)
	for bi: int in range(bc):
		var sk_bi: int = bind_to_skel[bi]
		if sk_bi >= 0:
			bone_mats[bi] = skel_to_space * skel.get_bone_global_pose(sk_bi) * bind_poses[bi]
		else:
			bone_mats[bi] = skel_to_space
	var bones: PackedInt32Array = sc["bones"] as PackedInt32Array
	var weights: PackedFloat32Array = sc["weights"] as PackedFloat32Array
	var stride: int = int(sc["stride"])
	for vi: int in range(verts.size()):
		var v: Vector3 = verts[vi]
		var acc: Vector3 = Vector3.ZERO
		var w_sum: float = 0.0
		var base_i: int = vi * stride
		for k: int in range(stride):
			var w: float = weights[base_i + k]
			if w <= 0.0001:
				continue
			var bi: int = bones[base_i + k]
			if bi >= 0 and bi < bc:
				acc += (bone_mats[bi] * v) * w
				w_sum += w
		out[vi] = (acc / w_sum) if w_sum > 0.001 else (skel_to_space * v)
	return out


func _collect(
	surfs: Array[Dictionary],
	skel: Skeleton3D,
	inv_space: Transform3D,
	exclude_centers: PackedVector3Array = PackedVector3Array(),
	exclude_rad: float = 0.0
) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var ex_r2: float = exclude_rad * exclude_rad
	for sc: Dictionary in surfs:
		var sv: PackedVector3Array = _skin_to_space(sc, skel, inv_space)
		var indices: PackedInt32Array = sc["indices"] as PackedInt32Array
		for ti: int in range(indices.size() / 3):
			var p0: Vector3 = sv[indices[ti * 3]]
			var p1: Vector3 = sv[indices[ti * 3 + 1]]
			var p2: Vector3 = sv[indices[ti * 3 + 2]]
			if ex_r2 > 0.0 and not exclude_centers.is_empty():
				var cent: Vector3 = (p0 + p1 + p2) * (1.0 / 3.0)
				var skip: bool = false
				for ec: Vector3 in exclude_centers:
					if cent.distance_squared_to(ec) <= ex_r2:
						skip = true
						break
				if skip:
					continue
			out.append(p0)
			out.append(p1)
			out.append(p2)
	return out
