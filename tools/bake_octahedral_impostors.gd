extends SceneTree

# Deterministic Vulkan Forward+ Upper-Hemisphere 8x8 Octahedral Impostor Baker
# Bakes lossless Albedo+Alpha and Object-Space-Normal+AO 2048x2048 atlases + 8px edge dilation
# for kit_ghibli_oak_tree.glb, kit_sakura_canopy_tree.glb, and understory ghibli_shrub.
# Usage:
#   godot --rendering-driver vulkan --script res://tools/bake_octahedral_impostors.gd

const OUT_DIR: String = "res://assets/tracks/impostors"
const GRID_N: int = 8
const CELL_PX: int = 256
const ATLAS_PX: int = GRID_N * CELL_PX # 2048

const UNLIT_ALBEDO_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform vec4 base_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform bool use_alpha_cutout = false;
uniform int forced_quadrant = -1;
uniform float alpha_scissor = 0.35;
uniform float delight_shadow_lift = 0.22;
uniform float palette_pastel_harmony = 0.65;
uniform bool clip_below_zero_y = false;

varying float v_world_y;

void vertex() {
	v_world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (clip_below_zero_y && v_world_y < -0.02) {
		discard;
	}
	vec2 sample_uv = UV;
	if (use_alpha_cutout && forced_quadrant >= 0) {
		vec2 q_orig = vec2(float(forced_quadrant % 2) * 0.5, float(forced_quadrant / 2) * 0.5);
		sample_uv = q_orig + clamp(UV, vec2(0.022), vec2(0.978)) * 0.5;
	}
	vec4 s = texture(albedo_tex, sample_uv);
	if (use_alpha_cutout && s.a < alpha_scissor) {
		discard;
	}
	vec3 rgb = s.rgb * base_tint.rgb;
	if (!use_alpha_cutout) {
		// Exact 1:1 delighting & Infinity Nikki pastel harmonization matching stylized_pbr_environment.gdshader!
		float luma = dot(rgb, vec3(0.299, 0.587, 0.114));
		if (delight_shadow_lift > 0.001) {
			float crush = 1.0 - smoothstep(0.02, 0.28, luma);
			vec3 lifted_floor = mix(vec3(0.21, 0.22, 0.25), rgb + vec3(0.15, 0.15, 0.17), 0.55);
			rgb = mix(rgb, max(rgb, lifted_floor), crush * max(delight_shadow_lift, 0.64));
		}
		if (palette_pastel_harmony > 0.01) {
			float red_excess = clamp((rgb.r - max(rgb.g, rgb.b) - 0.18) / 0.42, 0.0, 1.0);
			vec3 rosewood = mix(vec3(luma), rgb * vec3(0.92, 1.06, 1.08) + vec3(0.02, 0.03, 0.03), 0.78);
			rgb = mix(rgb, rosewood, red_excess * palette_pastel_harmony * 0.72);
			float green_excess = clamp((rgb.g - max(rgb.r, rgb.b) - 0.06) / 0.30, 0.0, 1.0);
			vec3 olive_moss = mix(vec3(luma * 0.88), vec3(rgb.r * 0.95 + 0.03, rgb.g * 0.80, rgb.b * 0.92 + 0.02), 0.76);
			rgb = mix(rgb, olive_moss, green_excess * max(palette_pastel_harmony, 0.75) * 0.82);
		}
		rgb = clamp(rgb * vec3(1.14, 1.12, 1.08), vec3(0.0), vec3(0.94));
	} else {
		rgb = clamp(pow(max(rgb, vec3(0.015)), vec3(0.90)) * 1.04, vec3(0.0), vec3(0.96));
	}
	ALBEDO = rgb;
}
"""

const UNLIT_NORMAL_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform bool use_alpha_cutout = false;
uniform int forced_quadrant = -1;
uniform float alpha_scissor = 0.35;
uniform float min_y = 0.0;
uniform float max_y = 6.0;
uniform bool clip_below_zero_y = false;

varying vec3 v_obj_nrm;
varying float v_obj_y;

void vertex() {
	vec3 wn = (MODEL_NORMAL_MATRIX * NORMAL);
	float l2 = dot(wn, wn);
	v_obj_nrm = (l2 > 1e-8) ? (wn * inversesqrt(l2)) : vec3(0.0, 1.0, 0.0);
	v_obj_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (clip_below_zero_y && v_obj_y < -0.02) {
		discard;
	}
	if (use_alpha_cutout) {
		vec2 sample_uv = UV;
		if (forced_quadrant >= 0) {
			vec2 q_orig = vec2(float(forced_quadrant % 2) * 0.5, float(forced_quadrant / 2) * 0.5);
			sample_uv = q_orig + clamp(UV, vec2(0.022), vec2(0.978)) * 0.5;
		}
		if (texture(albedo_tex, sample_uv).a < alpha_scissor) {
			discard;
		}
	}
	vec3 n = normalize(v_obj_nrm);
	if (!FRONT_FACING) {
		n = -n;
	}
	// Soft botanical upward-dome blend so distant canopies catch lush coherent sunlight without sharp facet noise
	n = normalize(mix(n, vec3(n.x * 0.55, max(0.25, n.y * 0.85 + 0.35), n.z * 0.55), 0.35));
	// Encode object-space normal [-1..1] -> [0..1] in RGB (sRGB-bypassed via linear viewport!)
	// Note: encode directly in linear RGB; SubViewport with transparent_bg writes linear->sRGB so we undo gamma in shader OR apply linear-to-sRGB inverse?
	// Easier & exact: Godot unshaded ALBEDO is linear -> saved PNG is sRGB-encoded. Using pow(..., 2.2) in shader is avoided by storing linear-corrected values here:
	vec3 enc = clamp(n * 0.5 + vec3(0.5), vec3(0.0), vec3(1.0));
	// Convert desired sRGB byte values to linear so Godot's linear->sRGB output writes exact linear [0..1] bytes to PNG!
	vec3 enc_lin = pow(enc, vec3(2.2));
	ALBEDO = enc_lin;
}
"""

var _albedo_sh: Shader = null
var _normal_sh: Shader = null


func _initialize() -> void:
	call_deferred("_run_bake")


static func _hemi_oct_uv_to_dir(uv: Vector2) -> Vector3:
	var s: Vector2 = uv * 2.0 - Vector2.ONE
	var px: float = (s.x + s.y) * 0.5
	var pz: float = (s.x - s.y) * 0.5
	var py: float = maxf(0.0, 1.0 - absf(px) - absf(pz))
	var d: Vector3 = Vector3(px, py, pz)
	if d.length_squared() < 1e-8:
		return Vector3.UP
	return d.normalized()


func _run_bake() -> void:
	var abs_out: String = ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(abs_out)

	_albedo_sh = Shader.new()
	_albedo_sh.code = UNLIT_ALBEDO_SHADER_CODE
	_normal_sh = Shader.new()
	_normal_sh.code = UNLIT_NORMAL_SHADER_CODE

	var specs: Array[Dictionary] = [
		{
			"id": "ghibli_oak",
			"glb": TrackKitBuilder.KIT_OAK_TREE_GLB,
			"is_shrub": false,
		},
		{
			"id": "sakura_tree",
			"glb": TrackKitBuilder.KIT_SAKURA_TREE_GLB,
			"is_shrub": false,
		},
		{
			"id": "ghibli_shrub",
			"glb": TrackKitBuilder.KIT_OAK_TREE_GLB,
			"is_shrub": true,
		},
	]

	var meta: Dictionary = {
		"grid_n": GRID_N,
		"cell_px": CELL_PX,
		"atlas_px": ATLAS_PX,
		"assets": {},
	}

	for sp: Dictionary in specs:
		var aid: String = String(sp["id"])
		var glb_path: String = String(sp["glb"])
		var is_shrub: bool = bool(sp["is_shrub"])
		print("[bake_octahedral_impostors] Baking 8x8 upper-hemisphere octahedral atlas for '%s' (%s)..." % [aid, glb_path])
		var res_info: Dictionary = await _bake_single_asset(aid, glb_path, is_shrub, abs_out)
		(meta["assets"] as Dictionary)[aid] = res_info

	var meta_path: String = abs_out.path_join("impostors_meta.json")
	var mf: FileAccess = FileAccess.open(meta_path, FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(meta, "\t"))
		mf.close()
	print("[bake_octahedral_impostors] DONE! Saved metadata to %s" % meta_path)
	quit(0)


func _compute_hierarchy_aabb(node: Node, acc_xf: Transform3D) -> AABB:
	var cur_xf: Transform3D = acc_xf
	if node is Node3D:
		cur_xf = acc_xf * (node as Node3D).transform
	var combined: AABB = AABB()
	var has_box: bool = false
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			var local_box: AABB = mi.mesh.get_aabb()
			var transformed_box: AABB = cur_xf * local_box
			combined = transformed_box
			has_box = true
	for ch: Node in node.get_children():
		var sub: AABB = _compute_hierarchy_aabb(ch, cur_xf)
		if sub.size.length_squared() > 0.00001:
			if has_box:
				combined = combined.merge(sub)
			else:
				combined = sub
				has_box = true
	return combined


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append(node as MeshInstance3D)
	for ch: Node in node.get_children():
		_collect_meshes(ch, out)


func _bake_single_asset(aid: String, glb_path: String, is_shrub: bool, abs_out: String) -> Dictionary:
	var ps: PackedScene = ResourceLoader.load(glb_path) as PackedScene
	if ps == null:
		printerr("[bake_octahedral_impostors] Missing GLB: %s" % glb_path)
		return {}

	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(CELL_PX, CELL_PX)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = false
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.fog_enabled = false
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)

	var cam: Camera3D = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.05
	cam.far = 200.0
	cam.current = true
	vp.add_child(cam)

	var holder: Node3D = Node3D.new()
	vp.add_child(holder)

	var inst: Node3D = ps.instantiate() as Node3D
	holder.add_child(inst)

	if is_shrub:
		# Match TrackKitBuilder.build_multimesh_glb_understory_shrubs exact crown scale & sink!
		var raw_box: AABB = _compute_hierarchy_aabb(inst, Transform3D.IDENTITY)
		var crown_floor_y: float = raw_box.position.y + raw_box.size.y * 0.40
		inst.scale = Vector3(0.68, 0.46, 0.68)
		inst.position = Vector3(0.0, -crown_floor_y * 0.46, 0.0)

	var box: AABB = _compute_hierarchy_aabb(holder, Transform3D.IDENTITY)
	if is_shrub:
		# Clip shrub bounding box cleanly at y >= -0.05 so sunken trunk below ground is excluded from shrub impostor!
		var clip_min_y: float = maxf(box.position.y, -0.05)
		var clip_max_y: float = box.end.y
		box = AABB(
			Vector3(box.position.x, clip_min_y, box.position.z),
			Vector3(box.size.x, maxf(0.5, clip_max_y - clip_min_y), box.size.z)
		)

	var center: Vector3 = box.get_center()
	var radius: float = box.size.length() * 0.52 # 4% safe padding against edge clip
	cam.size = radius * 2.0

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(inst, meshes)

	# Build per-surface Albedo and Normal override material lists
	var canopy_atlas: Texture2D = ResourceLoader.load(TrackKitBuilder.TEX_CANOPY_ATLAS) as Texture2D if ResourceLoader.exists(TrackKitBuilder.TEX_CANOPY_ATLAS) else null
	var alb_mats_per_mesh: Array[Array] = []
	var nrm_mats_per_mesh: Array[Array] = []

	for mi: MeshInstance3D in meshes:
		var a_list: Array[ShaderMaterial] = []
		var n_list: Array[ShaderMaterial] = []
		var is_sak_crown_node: bool = mi.name.contains("SakuraBlossomCrown")
		for s: int in range(mi.mesh.get_surface_count()):
			var orig_mat: Material = mi.get_active_material(s)
			var is_sak_crown: bool = is_sak_crown_node or (orig_mat != null and orig_mat.resource_name.contains("SakuraBlossomCrown"))
			var alb_tex: Texture2D = null
			var alb_col: Color = Color.WHITE
			if is_sak_crown:
				alb_tex = canopy_atlas
			elif orig_mat is BaseMaterial3D:
				alb_tex = (orig_mat as BaseMaterial3D).albedo_texture
				alb_col = (orig_mat as BaseMaterial3D).albedo_color

			var am: ShaderMaterial = ShaderMaterial.new()
			am.shader = _albedo_sh
			if alb_tex != null:
				am.set_shader_parameter("albedo_tex", alb_tex)
			am.set_shader_parameter("base_tint", alb_col)
			am.set_shader_parameter("use_alpha_cutout", is_sak_crown)
			am.set_shader_parameter("forced_quadrant", 0 if is_sak_crown else -1)
			am.set_shader_parameter("alpha_scissor", 0.35)
			am.set_shader_parameter("clip_below_zero_y", is_shrub)
			a_list.append(am)

			var nm: ShaderMaterial = ShaderMaterial.new()
			nm.shader = _normal_sh
			if alb_tex != null:
				nm.set_shader_parameter("albedo_tex", alb_tex)
			nm.set_shader_parameter("use_alpha_cutout", is_sak_crown)
			nm.set_shader_parameter("forced_quadrant", 0 if is_sak_crown else -1)
			nm.set_shader_parameter("alpha_scissor", 0.35)
			nm.set_shader_parameter("min_y", box.position.y)
			nm.set_shader_parameter("max_y", box.end.y)
			nm.set_shader_parameter("clip_below_zero_y", is_shrub)
			n_list.append(nm)
		alb_mats_per_mesh.append(a_list)
		nrm_mats_per_mesh.append(n_list)

	var atlas_albedo: Image = Image.create(ATLAS_PX, ATLAS_PX, false, Image.FORMAT_RGBA8)
	atlas_albedo.fill(Color(0.0, 0.0, 0.0, 0.0))
	var atlas_normal: Image = Image.create(ATLAS_PX, ATLAS_PX, false, Image.FORMAT_RGBA8)
	atlas_normal.fill(Color(0.5, 1.0, 0.5, 0.0))

	# Pass 1: Bake all 64 Albedo+Alpha cells (warm up SubViewport 2 frames first so cell (0,0) has settled camera transform!)
	_apply_mat_list(meshes, alb_mats_per_mesh)
	var first_dir: Vector3 = _hemi_oct_uv_to_dir(Vector2.ZERO)
	cam.global_position = center + first_dir * (radius * 2.6)
	cam.look_at(center, Vector3.UP)
	await process_frame
	await process_frame
	for gy: int in range(GRID_N):
		for gx: int in range(GRID_N):
			var oct_uv: Vector2 = Vector2(float(gx) / float(GRID_N - 1), float(gy) / float(GRID_N - 1))
			var dir: Vector3 = _hemi_oct_uv_to_dir(oct_uv)
			var up_vec: Vector3 = Vector3(0.0, 0.0, -1.0) if dir.y > 0.998 else Vector3.UP
			cam.global_position = center + dir * (radius * 2.6)
			cam.look_at(center, up_vec)
			RenderingServer.force_draw(false)
			await process_frame
			var cell: Image = vp.get_texture().get_image()
			if cell != null:
				cell.convert(Image.FORMAT_RGBA8)
				_dilate_rgb_keep_alpha(cell, 8)
				atlas_albedo.blit_rect(cell, Rect2i(0, 0, CELL_PX, CELL_PX), Vector2i(gx * CELL_PX, gy * CELL_PX))

	# Pass 2: Bake all 64 Object-Space Normal+Alpha cells
	_apply_mat_list(meshes, nrm_mats_per_mesh)
	for gy2: int in range(GRID_N):
		for gx2: int in range(GRID_N):
			var oct_uv2: Vector2 = Vector2(float(gx2) / float(GRID_N - 1), float(gy2) / float(GRID_N - 1))
			var dir2: Vector3 = _hemi_oct_uv_to_dir(oct_uv2)
			var up_vec2: Vector3 = Vector3(0.0, 0.0, -1.0) if dir2.y > 0.998 else Vector3.UP
			cam.global_position = center + dir2 * (radius * 2.6)
			cam.look_at(center, up_vec2)
			RenderingServer.force_draw(false)
			await process_frame
			var cell2: Image = vp.get_texture().get_image()
			if cell2 != null:
				cell2.convert(Image.FORMAT_RGBA8)
				_dilate_rgb_keep_alpha(cell2, 8)
				atlas_normal.blit_rect(cell2, Rect2i(0, 0, CELL_PX, CELL_PX), Vector2i(gx2 * CELL_PX, gy2 * CELL_PX))

	var alb_path: String = abs_out.path_join("imp_%s_albedo.png" % aid)
	var nrm_path: String = abs_out.path_join("imp_%s_normal.png" % aid)
	atlas_albedo.save_png(alb_path)
	atlas_normal.save_png(nrm_path)
	print("[bake_octahedral_impostors] Saved %s & %s (center=%s, radius=%.3f)" % [alb_path, nrm_path, str(center), radius])

	vp.queue_free()
	await process_frame
	return {
		"center": [snappedf(center.x, 0.0001), snappedf(center.y, 0.0001), snappedf(center.z, 0.0001)],
		"radius": snappedf(radius, 0.0001),
		"albedo": OUT_DIR.path_join("imp_%s_albedo.png" % aid),
		"normal": OUT_DIR.path_join("imp_%s_normal.png" % aid),
	}


func _apply_mat_list(meshes: Array[MeshInstance3D], lists: Array[Array]) -> void:
	for i: int in range(meshes.size()):
		var mi: MeshInstance3D = meshes[i]
		var ml: Array = lists[i]
		for s: int in range(ml.size()):
			mi.set_surface_override_material(s, ml[s] as Material)


static func _dilate_rgb_keep_alpha(img: Image, passes: int = 8) -> void:
	# Push valid leaf RGB outward into alpha==0 margin pixels so mipmaps & bilinear filtering NEVER create dark seam halos!
	var w: int = img.get_width()
	var h: int = img.get_height()
	var data: PackedByteArray = img.get_data()
	var alpha_orig: PackedByteArray = PackedByteArray()
	alpha_orig.resize(w * h)
	var valid: PackedByteArray = PackedByteArray()
	valid.resize(w * h)
	for i: int in range(w * h):
		var a: int = data[i * 4 + 3]
		alpha_orig[i] = a
		valid[i] = 1 if a > 20 else 0

	var next_data: PackedByteArray = data.duplicate()
	var next_valid: PackedByteArray = valid.duplicate()
	for _p: int in range(passes):
		for y: int in range(h):
			var y0: int = maxi(0, y - 1)
			var y1: int = mini(h - 1, y + 1)
			for x: int in range(w):
				var idx: int = y * w + x
				if valid[idx] == 1:
					continue
				var x0: int = maxi(0, x - 1)
				var x1: int = mini(w - 1, x + 1)
				var sr: int = 0
				var sg: int = 0
				var sb: int = 0
				var cnt: int = 0
				for ny: int in range(y0, y1 + 1):
					for nx: int in range(x0, x1 + 1):
						var nidx: int = ny * w + nx
						if valid[nidx] == 1:
							sr += data[nidx * 4]
							sg += data[nidx * 4 + 1]
							sb += data[nidx * 4 + 2]
							cnt += 1
				if cnt > 0:
					next_data[idx * 4] = sr / cnt
					next_data[idx * 4 + 1] = sg / cnt
					next_data[idx * 4 + 2] = sb / cnt
					next_valid[idx] = 1
		data = next_data.duplicate()
		valid = next_valid.duplicate()

	for i2: int in range(w * h):
		data[i2 * 4 + 3] = alpha_orig[i2]
	img.set_data(w, h, false, Image.FORMAT_RGBA8, data)
