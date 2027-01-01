class_name HairRigHelper
extends RefCounted

const UBER_SHADER_PATH: String = "res://shaders/anime_toon_uber.gdshader"
const BANGS_STENCIL_SHADER_PATH: String = "res://shaders/anime_hair_bangs_stencil.gdshader"
const OUTLINE_SHADER_PATH: String = "res://shaders/anime_toon_outline.gdshader"
const HAIR_FLOW_TEX_PATH: String = "res://assets/characters/princess_base/masks/tex_hair_strand_flow_rgba.png"

const HAIR_SLOT_SCALP: int = 0
const HAIR_SLOT_BANGS: int = 1
const HAIR_SLOT_BACK: int = 2

static var _cached_hair_flow_tex: Texture2D = null


static func _get_hair_flow_tex() -> Texture2D:
	if _cached_hair_flow_tex != null:
		return _cached_hair_flow_tex
	if ResourceLoader.exists(HAIR_FLOW_TEX_PATH):
		_cached_hair_flow_tex = ResourceLoader.load(HAIR_FLOW_TEX_PATH) as Texture2D
	return _cached_hair_flow_tex


static func configure_hair_module_instance(
	root: Node3D,
	slot: int,
	root_color: Color,
	tip_color: Color,
	trim_color: Color,
	skin_color: Color = Color(1.0, 0.94, 0.91, 1.0),
	module_id: StringName = &"",
	body_skel: Skeleton3D = null,
	rig_root: Node3D = null,
	hair_config: HairPhysicsConfig = null
) -> Dictionary:
	var hair_mats: Array[ShaderMaterial] = []
	var hair_outline_mats: Array[ShaderMaterial] = []
	var accessory_mats: Array[ShaderMaterial] = []
	var gpu_wave_mats: Array[ShaderMaterial] = []
	var uber_shader: Shader = ResourceLoader.load(UBER_SHADER_PATH) as Shader
	var bangs_shader: Shader = ResourceLoader.load(BANGS_STENCIL_SHADER_PATH) as Shader
	var outline_shader: Shader = ResourceLoader.load(OUTLINE_SHADER_PATH) as Shader
	var hair_flow_tex: Texture2D = _get_hair_flow_tex()

	var is_dynamic_slot: bool = (slot == HAIR_SLOT_BANGS or slot == HAIR_SLOT_BACK)
	var is_royal_braids_back: bool = (slot == HAIR_SLOT_BACK and String(module_id).to_lower().contains("royal_braids"))

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root, meshes)

	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		if mi.skin != null:
			mi.skin = mi.skin.duplicate() as Skin
		var orig_am: ArrayMesh = mi.mesh as ArrayMesh
		var need_island_bake: bool = (orig_am != null)
		var allow_gpu_wave: bool = is_dynamic_slot and (not is_royal_braids_back) and (orig_am != null)
		var dup_m: ArrayMesh = null
		var bs_count: int = 0
		var saved_bs: PackedFloat32Array = PackedFloat32Array()
		if need_island_bake:
			dup_m = ArrayMesh.new()
			bs_count = orig_am.get_blend_shape_count()
			for bsi: int in range(bs_count):
				dup_m.add_blend_shape(orig_am.get_blend_shape_name(bsi))
			dup_m.blend_shape_mode = orig_am.blend_shape_mode
			saved_bs.resize(bs_count)
			for bsi: int in range(bs_count):
				saved_bs[bsi] = mi.get_blend_shape_value(bsi)

		var built_mats: Array[ShaderMaterial] = []
		for surf_i: int in range(mi.mesh.get_surface_count()):
			var orig_mat: Material = mi.mesh.surface_get_material(surf_i)
			var mat_name: String = orig_mat.resource_name.to_lower() if orig_mat != null else ""
			var imported_tex: Texture2D = null
			if orig_mat is BaseMaterial3D:
				imported_tex = (orig_mat as BaseMaterial3D).albedo_texture

			var is_accessory: bool = (
				mat_name.contains("accessory")
				or mat_name.contains("ribbon")
				or mat_name.contains("cuff")
				or mat_name.contains("band")
			)
			var is_bare: bool = mat_name.contains("hair_bare") or mat_name.contains("bare_cranium")
			var is_stubble: bool = (not is_bare) and (mat_name.contains("hair_stubble") or mat_name.contains("stubble"))
			var is_hair_surf: bool = (not is_accessory) and (not is_bare) and (not is_stubble)
			var smat: ShaderMaterial = ShaderMaterial.new()
			if is_accessory:
				smat.shader = uber_shader
				if imported_tex != null:
					smat.set_shader_parameter("albedo_tex", imported_tex)
				smat.set_shader_parameter("is_hair", false)
				smat.set_shader_parameter("base_tint", trim_color)
				smat.set_shader_parameter("cel_threshold", 0.06)
				smat.set_shader_parameter("cel_softness", 0.025)
				accessory_mats.append(smat)
			elif is_bare or is_stubble:
				smat.shader = uber_shader
				if imported_tex != null:
					smat.set_shader_parameter("albedo_tex", imported_tex)
				smat.set_shader_parameter("is_hair", false)
				smat.set_shader_parameter("is_bare_cranium", is_bare)
				smat.set_shader_parameter("is_shaved_stubble", is_stubble)
				smat.set_shader_parameter("painted_hair", is_stubble)
				smat.set_shader_parameter("hair_sheen_intensity", 0.0)
				smat.set_shader_parameter("stubble_skin_color", skin_color)
				smat.set_shader_parameter("hair_root_color", root_color)
				smat.set_shader_parameter("hair_tip_color", tip_color)
				smat.set_shader_parameter("shadow_color", Color(0.84, 0.67, 0.65, 1.0))
				hair_mats.append(smat)
			elif slot == HAIR_SLOT_BANGS and bangs_shader != null:
				smat.shader = bangs_shader
				if imported_tex != null:
					smat.set_shader_parameter("albedo_tex", imported_tex)
				smat.set_shader_parameter("use_hair_flow", hair_flow_tex != null)
				if hair_flow_tex != null:
					smat.set_shader_parameter("hair_flow_tex", hair_flow_tex)
				smat.set_shader_parameter("use_head_space_angel_ring", true)
				smat.set_shader_parameter("painted_hair", true)
				smat.set_shader_parameter("hair_root_color", root_color)
				smat.set_shader_parameter("hair_tip_color", tip_color)
				smat.set_shader_parameter("hair_trim_color", trim_color)
				hair_mats.append(smat)
				if allow_gpu_wave:
					gpu_wave_mats.append(smat)
			else:
				smat.shader = uber_shader
				if imported_tex != null:
					smat.set_shader_parameter("albedo_tex", imported_tex)
				smat.set_shader_parameter("is_hair", true)
				smat.set_shader_parameter("use_hair_flow", hair_flow_tex != null)
				if hair_flow_tex != null:
					smat.set_shader_parameter("hair_flow_tex", hair_flow_tex)
				smat.set_shader_parameter("use_head_space_angel_ring", true)
				smat.set_shader_parameter("painted_hair", true)
				smat.set_shader_parameter("painted_shine", 0.3 if slot == HAIR_SLOT_SCALP else 1.0)
				smat.set_shader_parameter("shadow_color", Color(0.76, 0.64, 0.72, 1.0))
				smat.set_shader_parameter("hair_root_color", root_color)
				smat.set_shader_parameter("hair_tip_color", tip_color)
				smat.set_shader_parameter("hair_trim_color", trim_color)
				hair_mats.append(smat)
				if allow_gpu_wave:
					gpu_wave_mats.append(smat)

			if outline_shader != null and not is_bare and not is_stubble:
				var omat: ShaderMaterial = ShaderMaterial.new()
				omat.shader = outline_shader
				omat.set_shader_parameter("outline_width", 0.0013)
				omat.set_shader_parameter("use_vertex_color_normal", false)
				omat.set_shader_parameter("is_hair", is_hair_surf)
				omat.set_shader_parameter("outline_color", trim_color.darkened(0.60) if is_accessory else root_color.darkened(0.60))
				smat.next_pass = omat
				if not is_accessory:
					hair_outline_mats.append(omat)
					if allow_gpu_wave:
						gpu_wave_mats.append(omat)

			built_mats.append(smat)
			if need_island_bake:
				_append_island_baked_surface(dup_m, orig_am, surf_i, is_hair_surf, slot, allow_gpu_wave, bs_count)

		if need_island_bake and dup_m != null:
			mi.mesh = dup_m
			for bsi: int in range(bs_count):
				mi.set_blend_shape_value(bsi, saved_bs[bsi])
		for surf_i: int in range(built_mats.size()):
			mi.set_surface_override_material(surf_i, built_mats[surf_i])

	var hair_mod: AnimeHairPhysicsModifier3D = null
	var spring_bone_count: int = 0
	var skel: Skeleton3D = _find_skeleton(root)
	if skel != null:
		_cache_canonical_rests(skel)
		if is_dynamic_slot:
			var mod_res: Dictionary = _attach_hair_physics_modifier(skel, slot, module_id, body_skel, rig_root, hair_config, gpu_wave_mats)
			hair_mod = mod_res.get("modifier", null) as AnimeHairPhysicsModifier3D
			spring_bone_count = int(mod_res.get("bone_count", 0))

	return {
		"hair_mats": hair_mats,
		"hair_outline_mats": hair_outline_mats,
		"accessory_mats": accessory_mats,
		"spring_sim": null,
		"hair_modifier": hair_mod,
		"spring_bone_count": spring_bone_count,
		"guards": {},
	}


static func _dsu_find(parent: PackedInt32Array, x: int) -> int:
	var r: int = x
	while parent[r] != r:
		parent[r] = parent[parent[r]]
		r = parent[r]
	return r


static func _dsu_union(parent: PackedInt32Array, a: int, b: int) -> void:
	var ra: int = _dsu_find(parent, a)
	var rb: int = _dsu_find(parent, b)
	if ra != rb:
		parent[rb] = ra


static func _append_island_baked_surface(
	dup_m: ArrayMesh,
	orig_m: ArrayMesh,
	surf_i: int,
	is_hair_surf: bool,
	slot: int,
	allow_gpu_wave: bool,
	bs_count: int
) -> void:
	var is_bangs_slot: bool = (slot == HAIR_SLOT_BANGS)
	var is_scalp_slot: bool = (slot == HAIR_SLOT_SCALP)
	var orig_arr: Array = orig_m.surface_get_arrays(surf_i)
	var verts: PackedVector3Array = orig_arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var uvs: PackedVector2Array = orig_arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var idxs: PackedInt32Array = orig_arr[Mesh.ARRAY_INDEX] as PackedInt32Array
	var nv: int = verts.size()

	var custom0: PackedFloat32Array = PackedFloat32Array()
	custom0.resize(nv * 4)
	if is_hair_surf and nv > 0:
		var dsu: PackedInt32Array = PackedInt32Array()
		dsu.resize(nv)
		for vi: int in range(nv):
			dsu[vi] = vi
		var pos_map: Dictionary = {}
		for vi: int in range(nv):
			var p: Vector3 = verts[vi]
			var key: Vector3i = Vector3i(int(roundf(p.x * 2000.0)), int(roundf(p.y * 2000.0)), int(roundf(p.z * 2000.0)))
			if pos_map.has(key):
				_dsu_union(dsu, int(pos_map[key]), vi)
			else:
				pos_map[key] = vi
		if not idxs.is_empty():
			var nt: int = idxs.size() / 3
			for ti: int in range(nt):
				var ia: int = idxs[ti * 3]
				var ib: int = idxs[ti * 3 + 1]
				var ic: int = idxs[ti * 3 + 2]
				_dsu_union(dsu, ia, ib)
				_dsu_union(dsu, ib, ic)
		else:
			var nt2: int = nv / 3
			for ti: int in range(nt2):
				_dsu_union(dsu, ti * 3, ti * 3 + 1)
				_dsu_union(dsu, ti * 3 + 1, ti * 3 + 2)

		var root_to_id: Dictionary = {}
		var next_id: int = 0
		var v_isl: PackedInt32Array = PackedInt32Array()
		v_isl.resize(nv)
		for vi: int in range(nv):
			var r: int = _dsu_find(dsu, vi)
			if not root_to_id.has(r):
				root_to_id[r] = next_id
				next_id += 1
			v_isl[vi] = int(root_to_id[r])

		var isl_sum: PackedVector3Array = PackedVector3Array()
		var isl_cnt: PackedInt32Array = PackedInt32Array()
		isl_sum.resize(maxi(1, next_id))
		isl_cnt.resize(maxi(1, next_id))
		for vi: int in range(nv):
			var id_c: int = v_isl[vi]
			isl_sum[id_c] += verts[vi]
			isl_cnt[id_c] += 1

		var isl_cent: PackedVector3Array = PackedVector3Array()
		var isl_rad: PackedFloat32Array = PackedFloat32Array()
		isl_cent.resize(maxi(1, next_id))
		isl_rad.resize(maxi(1, next_id))
		var r_sum: float = 0.0
		for id_i: int in range(next_id):
			var c_p: Vector3 = isl_sum[id_i] / float(maxi(1, isl_cnt[id_i]))
			isl_cent[id_i] = c_p
			var rh: float = Vector2(c_p.x, c_p.z - 0.015).length()
			isl_rad[id_i] = rh
			r_sum += rh
		var r_mean: float = (r_sum / float(next_id)) if next_id > 0 else 0.095

		for vi: int in range(nv):
			var isl: int = v_isl[vi]
			var phi: float = fposmod(float(isl) * 2.3999632 + (1.3 if is_bangs_slot else (0.6 if is_scalp_slot else 0.0)), TAU)
			var vy: float = uvs[vi].y if vi < uvs.size() else 0.5
			var lock_flex: float = 0.0
			if allow_gpu_wave:
				var t_flex: float = clampf((vy - 0.14) / 0.71, 0.0, 1.0)
				lock_flex = t_flex * t_flex * (3.0 - 2.0 * t_flex)
				if is_bangs_slot:
					lock_flex *= 0.65

			var inner_mask: float = 0.0
			var side_mask: float = 0.0
			if not is_scalp_slot:
				var c_p: Vector3 = isl_cent[isl]
				var p_v: Vector3 = verts[vi]
				if is_bangs_slot:
					if next_id >= 3:
						side_mask = 1.0 if absf(c_p.x) >= 0.052 else 0.0
						inner_mask = 0.75 if (next_id >= 4 and (isl % 3 == 1) and absf(c_p.x) < 0.050) else 0.0
					else:
						side_mask = smoothstep(0.054, 0.076, absf(p_v.x))
				else:
					if next_id >= 3:
						inner_mask = 1.0 if (isl_rad[isl] < r_mean - 0.004 or (isl_rad[isl] <= r_mean + 0.006 and (isl % 2 == 1))) else 0.0
						side_mask = 1.0 if (c_p.z < 0.028 and absf(c_p.x) >= 0.048) else 0.0
					else:
						var vr_h: float = Vector2(p_v.x, p_v.z - 0.015).length()
						inner_mask = smoothstep(0.04, -0.05, p_v.y) * (1.0 - smoothstep(0.068, 0.108, vr_h))
						side_mask = smoothstep(0.032, -0.015, p_v.z) * smoothstep(0.048, 0.072, absf(p_v.x))

			custom0[vi * 4] = phi
			custom0[vi * 4 + 1] = lock_flex
			custom0[vi * 4 + 2] = inner_mask
			custom0[vi * 4 + 3] = side_mask

	var new_arr: Array = orig_arr.duplicate()
	new_arr[Mesh.ARRAY_CUSTOM0] = custom0
	var flags: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	if new_arr[Mesh.ARRAY_BONES] != null and (new_arr[Mesh.ARRAY_BONES] as PackedInt32Array).size() == nv * 8:
		flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	var bs_surf: Array = orig_m.surface_get_blend_shape_arrays(surf_i) if bs_count > 0 else []
	dup_m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, new_arr, bs_surf, {}, flags)
	var sname: String = orig_m.surface_get_name(surf_i)
	if not sname.is_empty():
		dup_m.surface_set_name(surf_i, sname)


static func _attach_hair_physics_modifier(
	skel: Skeleton3D,
	slot: int,
	module_id: StringName,
	body_skel: Skeleton3D,
	rig_root: Node3D,
	hair_config: HairPhysicsConfig,
	gpu_wave_mats: Array[ShaderMaterial]
) -> Dictionary:
	var chains: Array[Dictionary] = _discover_dynamic_chains(skel, "HairDyn_")
	if chains.is_empty():
		return {"modifier": null, "bone_count": 0}

	var existing_old: Node = skel.get_node_or_null("HairSpringSimulator")
	if existing_old != null:
		existing_old.queue_free()
	var existing_mod: Node = skel.get_node_or_null("HairPhysicsModifier")
	if existing_mod != null:
		existing_mod.queue_free()

	var hmod: AnimeHairPhysicsModifier3D = AnimeHairPhysicsModifier3D.new()
	hmod.name = "HairPhysicsModifier"
	hmod.set_meta("logic_enabled", true)
	hmod.set_meta("hair_slot", slot)
	skel.add_child(hmod)
	var cls_idx: int = HairPhysicsConfig.classify_module_id(module_id)
	hmod.setup_hair_modifier(body_skel, rig_root, hair_config, cls_idx, slot == HAIR_SLOT_BANGS, gpu_wave_mats)
	return {"modifier": hmod, "bone_count": hmod.get_total_joint_count()}


static func _discover_dynamic_chains(skel: Skeleton3D, prefix: String) -> Array[Dictionary]:
	var chains: Array[Dictionary] = []
	var count: int = skel.get_bone_count()
	var children_map: Dictionary = {}
	for i: int in range(count):
		var p: int = skel.get_bone_parent(i)
		if p >= 0:
			if not children_map.has(p):
				children_map[p] = PackedInt32Array()
			var arr: PackedInt32Array = children_map[p]
			arr.append(i)
			children_map[p] = arr

	for i: int in range(count):
		var bname: String = skel.get_bone_name(i)
		if not bname.begins_with(prefix):
			continue
		var p: int = skel.get_bone_parent(i)
		var parent_is_dyn: bool = p >= 0 and skel.get_bone_name(p).begins_with(prefix)
		if parent_is_dyn:
			continue
		var cur: int = i
		var chain_len: int = 1
		while children_map.has(cur):
			var kids: PackedInt32Array = children_map[cur]
			var next_dyn: int = -1
			for k: int in kids:
				if skel.get_bone_name(k).begins_with(prefix):
					next_dyn = k
					break
			if next_dyn < 0:
				break
			cur = next_dyn
			chain_len += 1
		chains.append({"root": i, "end": cur, "count": chain_len})
	return chains


static func _cache_canonical_rests(skel: Skeleton3D) -> void:
	if skel == null or skel.has_meta("canonical_global_rests"):
		return
	var count: int = skel.get_bone_count()
	var local_rests: Array[Transform3D] = []
	var global_rests: Array[Transform3D] = []
	local_rests.resize(count)
	global_rests.resize(count)
	for i: int in range(count):
		local_rests[i] = skel.get_bone_rest(i)
		global_rests[i] = skel.get_bone_global_rest(i)
	skel.set_meta("canonical_local_rests", local_rests)
	skel.set_meta("canonical_global_rests", global_rests)


static func apply_hair_length_scale(slot_holder: Node3D, length_scale: float, is_afro_puff: bool) -> void:
	if slot_holder == null:
		return
	var skel: Skeleton3D = _find_skeleton(slot_holder)
	if skel == null:
		return
	_cache_canonical_rests(skel)
	var global_rests: Array = skel.get_meta("canonical_global_rests", []) as Array
	var count: int = skel.get_bone_count()
	if global_rests.size() != count:
		return

	var chains: Array[Dictionary] = _discover_dynamic_chains(skel, "HairDyn_")
	if chains.is_empty():
		return

	# Option B1: Constant-Pitch Isotropic Braids (BraidLink_L/R_01..10 + rigid sliding BraidCuff_L/R)
	if _has_braid_links(skel):
		_apply_constant_pitch_braid_length(skel, global_rests, chains, length_scale)
		var b_mod: AnimeHairPhysicsModifier3D = skel.get_node_or_null("HairPhysicsModifier") as AnimeHairPhysicsModifier3D
		if b_mod != null:
			b_mod.set_length_scale(length_scale)
		return

	var bone_to_root_origin: Dictionary = {}
	for ch: Dictionary in chains:
		var r_idx: int = int(ch["root"])
		var r0: Vector3 = (global_rests[r_idx] as Transform3D).origin
		var cur: int = int(ch["end"])
		while cur >= 0:
			bone_to_root_origin[cur] = r0
			if cur == r_idx:
				break
			cur = skel.get_bone_parent(cur)

	var new_globals: Array[Transform3D] = []
	new_globals.resize(count)
	for i: int in range(count):
		var g_i: Transform3D = global_rests[i] as Transform3D
		if not bone_to_root_origin.has(i):
			new_globals[i] = g_i
			continue
		var r0: Vector3 = bone_to_root_origin[i] as Vector3
		var a_xform: Transform3D
		if is_afro_puff:
			var s: float = clampf(length_scale, 0.65, 1.35)
			a_xform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), r0 * (1.0 - s))
		else:
			var sy: float = clampf(length_scale, 0.45, 1.55)
			a_xform = Transform3D(
				Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, sy, 0.0), Vector3(0.0, 0.0, 1.0)),
				Vector3(0.0, r0.y * (1.0 - sy), 0.0)
			)
		new_globals[i] = a_xform * g_i

	for i: int in range(count):
		var p: int = skel.get_bone_parent(i)
		var new_local: Transform3D = new_globals[i] if p < 0 else (new_globals[p].affine_inverse() * new_globals[i])
		skel.set_bone_rest(i, new_local)

	skel.reset_bone_poses()
	var hmod: AnimeHairPhysicsModifier3D = skel.get_node_or_null("HairPhysicsModifier") as AnimeHairPhysicsModifier3D
	if hmod != null:
		hmod.set_length_scale(length_scale)
		hmod.rebuild_rest_chains()
	var sim: SpringBoneSimulator3D = skel.get_node_or_null("HairSpringSimulator") as SpringBoneSimulator3D
	if sim != null:
		sim.reset()


static func _has_braid_links(skel: Skeleton3D) -> bool:
	for i: int in range(skel.get_bone_count()):
		if skel.get_bone_name(i).begins_with("BraidLink_"):
			return true
	return false


static func _apply_constant_pitch_braid_length(
	skel: Skeleton3D,
	global_rests: Array,
	chains: Array[Dictionary],
	length_scale: float
) -> void:
	var count: int = skel.get_bone_count()
	var active_links: float = clampf((length_scale / 1.55) * 10.0, 3.0, 10.0)
	var full_links: int = int(floor(active_links))
	var frac: float = active_links - float(full_links)
	var sy_dyn: float = clampf(length_scale / 1.55, 0.28, 1.0)

	var bone_to_root_origin: Dictionary = {}
	for ch: Dictionary in chains:
		var r_idx: int = int(ch["root"])
		var r0: Vector3 = (global_rests[r_idx] as Transform3D).origin
		var cur: int = int(ch["end"])
		while cur >= 0:
			bone_to_root_origin[cur] = r0
			if cur == r_idx:
				break
			cur = skel.get_bone_parent(cur)

	var new_globals: Array[Transform3D] = []
	new_globals.resize(count)
	for i: int in range(count):
		var g_i: Transform3D = global_rests[i] as Transform3D
		if bone_to_root_origin.has(i):
			var r0: Vector3 = bone_to_root_origin[i] as Vector3
			var a_xform: Transform3D = Transform3D(
				Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, sy_dyn, 0.0), Vector3(0.0, 0.0, 1.0)),
				Vector3(0.0, r0.y * (1.0 - sy_dyn), 0.0)
			)
			new_globals[i] = a_xform * g_i
		else:
			new_globals[i] = g_i

	for side: String in ["L", "R"]:
		var link_indices: Array[int] = []
		for k: int in range(1, 11):
			var bname: String = "BraidLink_%s_%02d" % [side, k]
			var idx: int = skel.find_bone(bname)
			if idx >= 0:
				link_indices.append(idx)
		if link_indices.is_empty():
			continue
		var top_pos: Vector3 = (global_rests[link_indices[0]] as Transform3D).origin
		var bot_pos: Vector3 = (global_rests[link_indices[link_indices.size() - 1]] as Transform3D).origin
		var step_v: Vector3 = (bot_pos - top_pos) / maxf(float(link_indices.size() - 1), 1.0)
		var cuff_pos: Vector3 = top_pos + step_v * (active_links - 0.5)

		var cuff_idx: int = skel.find_bone("BraidCuff_" + side)
		if cuff_idx >= 0:
			var cuff_rest: Transform3D = global_rests[cuff_idx] as Transform3D
			new_globals[cuff_idx] = Transform3D(cuff_rest.basis.orthonormalized(), cuff_pos)

		for li: int in range(link_indices.size()):
			var b_idx: int = link_indices[li]
			var k_num: int = li + 1
			var g_rest: Transform3D = global_rests[b_idx] as Transform3D
			var orth_b: Basis = g_rest.basis.orthonormalized()
			if k_num <= full_links:
				new_globals[b_idx] = Transform3D(orth_b, g_rest.origin)
			elif k_num == full_links + 1 and frac > 0.05:
				var s_emerge: float = clampf(frac, 0.15, 1.0)
				new_globals[b_idx] = Transform3D(orth_b.scaled(Vector3.ONE * s_emerge), cuff_pos - step_v * 0.35)
			else:
				new_globals[b_idx] = Transform3D(orth_b.scaled(Vector3.ONE * 0.001), cuff_pos)

	for i: int in range(count):
		var p: int = skel.get_bone_parent(i)
		var new_local: Transform3D = new_globals[i] if p < 0 else (new_globals[p].affine_inverse() * new_globals[i])
		skel.set_bone_rest(i, new_local)

	skel.reset_bone_poses()
	var hmod: AnimeHairPhysicsModifier3D = skel.get_node_or_null("HairPhysicsModifier") as AnimeHairPhysicsModifier3D
	if hmod != null:
		hmod.set_length_scale(length_scale)
		hmod.rebuild_rest_chains()
	var sim: SpringBoneSimulator3D = skel.get_node_or_null("HairSpringSimulator") as SpringBoneSimulator3D
	if sim != null:
		sim.reset()


static func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child: Node in node.get_children():
		var found: Skeleton3D = _find_skeleton(child)
		if found != null:
			return found
	return null


static func _collect_meshes(node: Node, out_list: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out_list.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_meshes(child, out_list)
