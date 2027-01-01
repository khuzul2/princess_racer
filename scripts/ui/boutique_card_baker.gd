class_name BoutiqueCardBaker
extends Node

## Boutique Anime Sticker Garment Card Baker & 14-Slot Golden Heraldic Icon Generator
## Renders 512x512 4x MSAA transparent RGBA garment stickers on a relaxed 33 deg boutique coat-hanger pose
## with an AABB-clamped matte velvet dressmaker form, bold anime ink outline, 2px dark-ink sticker contour,
## soft drop shadow, and auto-tight 86% alpha bounding-box Lanczos crop down to 256x256 RGBA.
## Used both offline (tools/generate_wardrobe_resources.gd -- --render-cards) and live in Royal Persona -> Wardrobe
## to update the equipped card thumbnail whenever a player restyles Cloth, Pattern, Sparkle, or Colors.

const PRINCESS_SCENE: PackedScene = preload("res://scenes/entities/princess_character.tscn")
const SLOTS_ART_DIR: String = "res://scenes/ui/art/slots"

var _bake_vp: SubViewport = null
var _stage: Node3D = null
var _cam: Camera3D = null
var _princess: PrincessCharacter = null
var _socket_pedestal: Node3D = null
var _mannequin_mat: ShaderMaterial = null
var _is_ready: bool = false


func ensure_rig_ready() -> void:
	if _is_ready and _bake_vp != null and is_instance_valid(_bake_vp):
		return

	_bake_vp = SubViewport.new()
	_bake_vp.name = "BoutiqueCardBakeViewport"
	_bake_vp.size = Vector2i(512, 512)
	_bake_vp.msaa_3d = Viewport.MSAA_4X
	_bake_vp.transparent_bg = true
	_bake_vp.own_world_3d = true
	_bake_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_bake_vp)

	_stage = Node3D.new()
	_bake_vp.add_child(_stage)

	var env: Environment = Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.92, 0.88, 0.96, 1.0)
	env.ambient_light_energy = 0.22
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	_stage.add_child(we)

	var key_l: DirectionalLight3D = DirectionalLight3D.new()
	key_l.rotation_degrees = Vector3(-30.0, 32.0, 0.0)
	key_l.light_color = Color(1.0, 0.97, 0.93, 1.0)
	key_l.light_energy = 1.06
	_stage.add_child(key_l)

	var rim_l: DirectionalLight3D = DirectionalLight3D.new()
	rim_l.rotation_degrees = Vector3(-16.0, -146.0, 0.0)
	rim_l.light_color = Color(1.0, 0.90, 0.72, 1.0)
	rim_l.light_energy = 0.74
	_stage.add_child(rim_l)

	_cam = Camera3D.new()
	_cam.fov = 26.0
	_cam.current = true
	_stage.add_child(_cam)

	_socket_pedestal = Node3D.new()
	_stage.add_child(_socket_pedestal)

	_princess = PRINCESS_SCENE.instantiate() as PrincessCharacter
	_princess.idle_motion_enabled = false
	_princess.pose_mode = PrincessCharacter.PoseMode.POSE_ROYAL_IDLE
	_stage.add_child(_princess)
	_princess.ensure_initialized()
	_princess.living_face.still = true

	var mannequin_shader: Shader = Shader.new()
	mannequin_shader.code = """
shader_type spatial;
render_mode cull_back, diffuse_toon, specular_disabled;
uniform float y_min = 10.0;
uniform float y_max = -10.0;
uniform float x_max = 0.20;
uniform vec4 form_col : source_color = vec4(0.20, 0.15, 0.26, 1.0);
varying vec3 v_mod_pos;
void vertex() {
	v_mod_pos = VERTEX;
}
void fragment() {
	if (v_mod_pos.y < y_min || v_mod_pos.y > y_max || abs(v_mod_pos.x) > x_max) {
		discard;
	}
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 3.0) * 0.22;
	ALBEDO = form_col.rgb + vec3(rim * 0.85, rim * 0.72, rim);
	ROUGHNESS = 0.92;
}
"""
	_mannequin_mat = ShaderMaterial.new()
	_mannequin_mat.shader = mannequin_shader
	_is_ready = true


func render_garment_sticker_image(
	gd: GarmentData,
	palette_override: PackedColorArray = PackedColorArray(),
	style_override: Dictionary = {}
) -> Image:
	ensure_rig_ready()
	if gd == null or not ResourceLoader.exists(gd.scene_path):
		return Image.create(256, 256, false, Image.FORMAT_RGBA8)

	var pal: PackedColorArray = palette_override if palette_override.size() >= 3 else gd.default_palette
	if pal.size() < 3:
		pal = PackedColorArray([Color(0.82, 0.20, 0.34), Color(0.97, 0.94, 0.89), Color(0.92, 0.75, 0.32)])

	var ov_fab: int = int(style_override.get("fabric", -1))
	var ov_pat: int = int(style_override.get("pattern", -1))
	var sc_idx: int = int(style_override.get("scale", 1))
	var pat_sc_f: float = 0.72 if sc_idx <= 0 else (1.42 if sc_idx >= 2 else 1.0)
	var spk_on: bool = bool(style_override.get("sparkle", false))
	var jmats_ov: Vector3i = PrincessProfile.resolve_default_jewel_mats(gd)
	var raw_jm_ov: Variant = style_override.get("jewel_mats", null)
	if raw_jm_ov is Array and (raw_jm_ov as Array).size() >= 3:
		var rja_ov: Array = raw_jm_ov as Array
		jmats_ov = Vector3i(
			clampi(int(rja_ov[0]), 0, 4) if int(rja_ov[0]) >= 0 else jmats_ov.x,
			clampi(int(rja_ov[1]), 0, 4) if int(rja_ov[1]) >= 0 else jmats_ov.y,
			clampi(int(rja_ov[2]), 0, 4) if int(rja_ov[2]) >= 0 else jmats_ov.z
		)

	for ch_old: Node in _socket_pedestal.get_children():
		_socket_pedestal.remove_child(ch_old)
		ch_old.queue_free()

	if GarmentData.is_socket_slot(gd.slot):
		_princess.visible = false
		_socket_pedestal.visible = true
		var packed_s: PackedScene = ResourceLoader.load(gd.scene_path) as PackedScene
		if packed_s == null:
			return Image.create(256, 256, false, Image.FORMAT_RGBA8)

		var instances: Array[Node3D] = []
		var inst_a: Node3D = packed_s.instantiate() as Node3D
		if inst_a != null:
			if gd.slot == GarmentData.GarmentSlot.EARRINGS:
				inst_a.rotation_degrees.y = 58.0
			_socket_pedestal.add_child(inst_a)
			instances.append(inst_a)
		if gd.slot == GarmentData.GarmentSlot.EARRINGS and inst_a != null:
			var inst_b: Node3D = packed_s.instantiate() as Node3D
			if inst_b != null:
				PrincessCharacter.apply_positive_winding_mirror_to_node(inst_b)
				inst_b.rotation_degrees.y = -58.0
				_socket_pedestal.add_child(inst_b)
				instances.append(inst_b)

		var s_bounds: AABB = AABB()
		var has_sb: bool = false
		for s_root: Node3D in instances:
			var st_s: Array[Node] = [s_root]
			while not st_s.is_empty():
				var cur_s: Node = st_s.pop_back()
				if cur_s is MeshInstance3D:
					var smi: MeshInstance3D = cur_s as MeshInstance3D
					if smi.mesh != null:
						var sc_cnt: int = smi.mesh.get_surface_count()
						var has_sh: bool = false
						var has_op: bool = false
						for s0: int in range(sc_cnt):
							var om0: Material = smi.get_active_material(s0)
							var mn0: String = om0.resource_name.to_lower() if om0 != null else ""
							if mn0.contains("sheer"):
								has_sh = true
							else:
								has_op = true
						var mixed_s: bool = has_sh and has_op
						for si: int in range(sc_cnt):
							var orig_m: Material = smi.get_active_material(si)
							var mnm: String = orig_m.resource_name.to_lower() if orig_m != null else ""
							var smat: ShaderMaterial = PrincessCharacter.build_couture_garment_material(
								gd, pal, mnm.contains("metal"), mnm.contains("sheer"),
								0.42, Color(1.0, 0.94, 0.84, 1.0), 0.60, Color(0.76, 0.64, 0.82, 1.0),
								0.0, 0.0, false, Color(0.95, 0.96, 1.0, 1.0), Color(0.86, 0.76, 0.72, 1.0),
								mixed_s, ov_fab, ov_pat, pat_sc_f, spk_on, jmats_ov
							)
							smat.set_shader_parameter("cel_softness", 0.016)
							if smat.next_pass is ShaderMaterial:
								var np_s: ShaderMaterial = smat.next_pass as ShaderMaterial
								np_s.set_shader_parameter("outline_width", 0.0028)
								np_s.set_shader_parameter("outline_color", pal[0].darkened(0.76))
							smi.set_surface_override_material(si, smat)
						var lb: AABB = smi.global_transform * smi.get_aabb()
						s_bounds = lb if not has_sb else s_bounds.merge(lb)
						has_sb = true
				for c_n: Node in cur_s.get_children():
					st_s.append(c_n)

		if instances.size() == 2 and has_sb:
			var sep_x: float = maxf(s_bounds.size.x * 0.82, 0.028)
			instances[0].position.x = -sep_x
			instances[1].position.x = sep_x

		_socket_pedestal.rotation_degrees = Vector3(0.0, 198.0, 0.0)
		await get_tree().process_frame
		s_bounds = AABB()
		has_sb = false
		for s_root2: Node3D in instances:
			var st2: Array[Node] = [s_root2]
			while not st2.is_empty():
				var c2: Node = st2.pop_back()
				if c2 is MeshInstance3D:
					var lb2: AABB = (c2 as MeshInstance3D).global_transform * (c2 as MeshInstance3D).get_aabb()
					s_bounds = lb2 if not has_sb else s_bounds.merge(lb2)
					has_sb = true
				for ch2: Node in c2.get_children():
					st2.append(ch2)

		var s_center: Vector3 = s_bounds.get_center() if has_sb else Vector3.ZERO
		var s_max: float = maxf(s_bounds.size.x, maxf(s_bounds.size.y, maxf(s_bounds.size.z, 0.025))) if has_sb else 0.15
		var s_dist: float = (s_max * 0.68) / tan(deg_to_rad(_cam.fov * 0.5))
		var s_pitch: float = deg_to_rad(
			24.0 if (gd.slot == GarmentData.GarmentSlot.BRACELETS or gd.slot == GarmentData.GarmentSlot.RINGS or gd.slot == GarmentData.GarmentSlot.NECKLACE)
			else (10.0 if gd.slot == GarmentData.GarmentSlot.EYEWEAR else 16.0)
		)
		if gd.slot == GarmentData.GarmentSlot.BRACELETS or gd.slot == GarmentData.GarmentSlot.RINGS:
			# Tilt bracelets & rings gently so their dorsal gemstones/brooches (-Z_mesh) face the showcase camera!
			for s_inst: Node3D in instances:
				s_inst.rotation_degrees.x = 22.0
		elif gd.slot == GarmentData.GarmentSlot.NECKLACE:
			# Tilt necklaces & chokers so both the full collar loop and front pendant/cameo gleam toward the camera!
			for s_inst_n: Node3D in instances:
				s_inst_n.rotation_degrees.x = 18.0
		_cam.look_at_from_position(s_center + Vector3(0.0, sin(s_pitch) * s_dist, cos(s_pitch) * s_dist), s_center, Vector3.UP)
	else:
		_socket_pedestal.visible = false
		_princess.visible = true

		var prof: PrincessProfile = PrincessProfile.new()
		prof.hair_scalp_id = &"none"
		prof.hair_bangs_id = &"none"
		prof.hair_back_id = &"none"
		for sk_clr: String in GarmentData.SLOT_KEYS:
			prof.set_equipped_item(sk_clr, &"")
		var skey: String = GarmentData.slot_to_key(gd.slot)
		prof.set_equipped_item(skey, gd.id)
		prof.set_item_palette(gd.id, pal)
		prof.set_slot_palette(skey, pal)
		if not style_override.is_empty():
			prof.set_item_style(gd.id, style_override)
		_princess.apply_profile(prof, true)
		_princess.set_hidden_body_zones(0)

		var skel: Skeleton3D = _princess.appearance.get_skeleton()
		var lu: int = skel.find_bone("LeftUpperArm")
		var ru: int = skel.find_bone("RightUpperArm")
		var ll: int = skel.find_bone("LeftLowerArm")
		var rl: int = skel.find_bone("RightLowerArm")
		if gd.slot == GarmentData.GarmentSlot.GLOVES:
			# Bring gloved hands closer together in front for a large, balanced boutique glove pair!
			if lu >= 0:
				skel.set_bone_pose_rotation(lu, skel.get_bone_rest(lu).basis.get_rotation_quaternion() * Quaternion(Vector3.FORWARD, -deg_to_rad(36.0)) * Quaternion(Vector3.UP, deg_to_rad(18.0)))
			if ru >= 0:
				skel.set_bone_pose_rotation(ru, skel.get_bone_rest(ru).basis.get_rotation_quaternion() * Quaternion(Vector3.FORWARD, deg_to_rad(36.0)) * Quaternion(Vector3.UP, -deg_to_rad(18.0)))
			if ll >= 0:
				skel.set_bone_pose_rotation(ll, skel.get_bone_rest(ll).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, deg_to_rad(34.0)))
			if rl >= 0:
				skel.set_bone_pose_rotation(rl, skel.get_bone_rest(rl).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, -deg_to_rad(34.0)))
		else:
			if lu >= 0:
				skel.set_bone_pose_rotation(lu, skel.get_bone_rest(lu).basis.get_rotation_quaternion() * Quaternion(Vector3.FORWARD, -deg_to_rad(33.0)))
			if ru >= 0:
				skel.set_bone_pose_rotation(ru, skel.get_bone_rest(ru).basis.get_rotation_quaternion() * Quaternion(Vector3.FORWARD, deg_to_rad(33.0)))

		_princess.rotation_degrees = Vector3(0.0, 194.0, 0.0)
		await get_tree().process_frame

		var garment_meshes: Array[MeshInstance3D] = _princess.get_wardrobe_slot_meshes(skey)
		var g_bounds: AABB = AABB()
		var local_y_min: float = 10.0
		var local_y_max: float = -10.0
		var has_gb: bool = false
		for gmi: MeshInstance3D in garment_meshes:
			var raw_bb: AABB = _rest_bounds(gmi) if gd.one_piece else gmi.get_aabb()
			local_y_min = minf(local_y_min, raw_bb.position.y)
			local_y_max = maxf(local_y_max, raw_bb.end.y)
			var w_bb: AABB = gmi.global_transform * raw_bb
			g_bounds = w_bb if not has_gb else g_bounds.merge(w_bb)
			has_gb = true
			if gmi.mesh != null:
				for si2: int in range(gmi.mesh.get_surface_count()):
					var m2: Material = gmi.get_active_material(si2)
					if m2 is ShaderMaterial:
						var sm2: ShaderMaterial = m2 as ShaderMaterial
						sm2.set_shader_parameter("shadow_depth", 0.60)
						sm2.set_shader_parameter("cel_softness", 0.016)
						if gd.slot != GarmentData.GarmentSlot.SHOES: # pleat and seam lines do not belong on a shoe
							sm2.set_shader_parameter("couture_ink_intensity", 0.85)
						if sm2.next_pass is ShaderMaterial:
							var np2: ShaderMaterial = sm2.next_pass as ShaderMaterial
							np2.set_shader_parameter("outline_width", 0.0038)
							np2.set_shader_parameter("outline_color", pal[0].darkened(0.76))

		# Clamp matte plum-velvet dressmaker mannequin strictly inside the garment's vertical bounds!
		var fy_min: float = 10.0
		var fy_max: float = -10.0
		var fx_max: float = 0.16
		match gd.slot:
			GarmentData.GarmentSlot.SHOES:
				fy_min = 0.004
				fy_max = minf(local_y_max + 0.045, 0.34)
				fx_max = 0.32
			GarmentData.GarmentSlot.LEGWEAR:
				fy_min = local_y_min + 0.010
				fy_max = local_y_max - 0.008
				fx_max = 0.28
			GarmentData.GarmentSlot.OUTER_COAT, GarmentData.GarmentSlot.INNER_TOP, GarmentData.GarmentSlot.MID_TOP:
				fy_min = local_y_min + 0.022
				fy_max = local_y_max - 0.022
				fx_max = 0.106
			GarmentData.GarmentSlot.BOTTOM:
				fy_min = maxf(local_y_min + 0.12, 0.68)
				fy_max = local_y_max - 0.008
				fx_max = 0.106 if gd.one_piece else 0.172
		_mannequin_mat.set_shader_parameter("y_min", fy_min)
		_mannequin_mat.set_shader_parameter("y_max", fy_max)
		_mannequin_mat.set_shader_parameter("x_max", fx_max)

		var body_meshes: Array[MeshInstance3D] = _princess.get_body_meshes()
		for mi_all: MeshInstance3D in _princess.appearance.get_mesh_instances():
			if garment_meshes.has(mi_all):
				mi_all.visible = true
			elif body_meshes.has(mi_all) and fy_max > fy_min and mi_all.name.to_lower().contains("body"):
				mi_all.visible = true
				for bsi: int in range(mi_all.mesh.get_surface_count()):
					mi_all.set_surface_override_material(bsi, _mannequin_mat)
			else:
				mi_all.visible = false

		var center: Vector3 = g_bounds.get_center() if has_gb else Vector3(0.0, 1.0, 0.0)
		var max_d: float = maxf(g_bounds.size.x, maxf(g_bounds.size.y, maxf(g_bounds.size.z, 0.06))) if has_gb else 0.6
		var dist: float = (max_d * 0.66) / tan(deg_to_rad(_cam.fov * 0.5))
		var pitch: float = deg_to_rad(14.0)
		_cam.look_at_from_position(center + Vector3(0.0, sin(pitch) * dist, cos(pitch) * dist), center, Vector3.UP)

	_bake_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var raw_512: Image = _bake_vp.get_texture().get_image()
	_princess.visible = false
	_socket_pedestal.visible = false
	return post_process_anime_sticker(raw_512)


## Bounds without the shape keys. `get_aabb()` counts them, and the tuck of a long dress reaches far above its neckline.
static func _rest_bounds(mi: MeshInstance3D) -> AABB:
	var box: AABB = AABB()
	var empty: bool = true
	for si: int in range(mi.mesh.get_surface_count()):
		for p: Vector3 in (mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			box = AABB(p, Vector3.ZERO) if empty else box.expand(p)
			empty = false
	return box


static func post_process_anime_sticker(raw_512: Image) -> Image:
	if raw_512 == null or raw_512.is_empty():
		return Image.create(256, 256, false, Image.FORMAT_RGBA8)
	raw_512.convert(Image.FORMAT_RGBA8)
	var w: int = raw_512.get_width()
	var h: int = raw_512.get_height()

	var min_x: int = w
	var min_y: int = h
	var max_x: int = -1
	var max_y: int = -1
	for y: int in range(h):
		for x: int in range(w):
			if raw_512.get_pixel(x, y).a > 0.08:
				if x < min_x:
					min_x = x
				if y < min_y:
					min_y = y
				if x > max_x:
					max_x = x
				if y > max_y:
					max_y = y
	if max_x < min_x or max_y < min_y:
		return Image.create(256, 256, false, Image.FORMAT_RGBA8)

	var bw: int = max_x - min_x + 1
	var bh: int = max_y - min_y + 1
	var cropped: Image = raw_512.get_region(Rect2i(min_x, min_y, bw, bh))

	var target_max: float = 216.0
	var sc: float = target_max / float(maxi(bw, bh))
	var nw: int = maxi(1, int(roundf(float(bw) * sc)))
	var nh: int = maxi(1, int(roundf(float(bh) * sc)))
	cropped.resize(nw, nh, Image.INTERPOLATE_LANCZOS)

	var canvas: Image = Image.create(256, 256, false, Image.FORMAT_RGBA8)
	var ox: int = (256 - nw) / 2
	var oy: int = (256 - nh) / 2

	var ink_col: Color = Color(0.09, 0.05, 0.12, 0.96)
	var shadow_col: Color = Color(0.03, 0.01, 0.05, 0.40)

	for y: int in range(nh):
		for x: int in range(nw):
			var a_src: float = cropped.get_pixel(x, y).a
			if a_src > 0.25:
				var sx: int = ox + x
				var sy: int = oy + y + 5
				if sx >= 0 and sx < 256 and sy >= 0 and sy < 256:
					canvas.set_pixel(sx, sy, Color(shadow_col.r, shadow_col.g, shadow_col.b, shadow_col.a * a_src))

	var offsets: Array[Vector2i] = [
		Vector2i(-2, 0), Vector2i(2, 0), Vector2i(0, -2), Vector2i(0, 2),
		Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1),
		Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
	]
	for y: int in range(nh):
		for x: int in range(nw):
			if cropped.get_pixel(x, y).a > 0.45:
				for off: Vector2i in offsets:
					var dx: int = ox + x + off.x
					var dy: int = oy + y + off.y
					if dx >= 0 and dx < 256 and dy >= 0 and dy < 256:
						var prev: Color = canvas.get_pixel(dx, dy)
						canvas.set_pixel(dx, dy, prev.lerp(ink_col, 0.92))

	for y: int in range(nh):
		for x: int in range(nw):
			var fg: Color = cropped.get_pixel(x, y)
			if fg.a > 0.02:
				var dx2: int = ox + x
				var dy2: int = oy + y
				var bg: Color = canvas.get_pixel(dx2, dy2)
				var out_a: float = fg.a + bg.a * (1.0 - fg.a)
				var out_rgb: Color = (fg * fg.a + bg * bg.a * (1.0 - fg.a)) / maxf(out_a, 0.001)
				canvas.set_pixel(dx2, dy2, Color(out_rgb.r, out_rgb.g, out_rgb.b, out_a))

	return canvas


## Renders a 256x256 4x MSAA 3D Base Lingerie portrait card (e.g. under_top_8.png / under_bot_8.png).
func render_lingerie_portrait_card(is_top: bool, style_idx: int) -> Image:
	ensure_rig_ready()
	_socket_pedestal.visible = false
	_princess.visible = true

	var prof: PrincessProfile = PrincessProfile.new()
	prof.hair_scalp_id = &"scalp_wavy"
	prof.hair_bangs_id = &"bangs_wavy"
	prof.hair_back_id = &"back_wavy"
	for sk_clr: String in GarmentData.SLOT_KEYS:
		prof.set_equipped_item(sk_clr, &"")
	prof.under_top_style = style_idx if is_top else -1
	prof.under_bottom_style = -1 if is_top else style_idx
	prof.under_top_primary = Color(0.98, 0.80, 0.86, 1.0)
	prof.under_top_trim = Color(0.86, 0.28, 0.48, 1.0)
	prof.under_bottom_primary = Color(0.98, 0.80, 0.86, 1.0)
	prof.under_bottom_trim = Color(0.86, 0.28, 0.48, 1.0)
	_princess.apply_profile(prof, true)
	_princess.set_hidden_body_zones(0)
	for mi_vis: MeshInstance3D in _princess.appearance.get_mesh_instances():
		mi_vis.visible = true
	_princess.rotation_degrees = Vector3(0.0, 194.0, 0.0)
	await get_tree().process_frame

	var center: Vector3 = Vector3(0.0, 1.24 if is_top else 0.84, 0.0)
	var dist: float = 0.84 if is_top else 0.88
	var pitch: float = deg_to_rad(8.0)
	_cam.look_at_from_position(center + Vector3(0.0, sin(pitch) * dist, cos(pitch) * dist), center, Vector3.UP)

	_bake_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var raw_512: Image = _bake_vp.get_texture().get_image()
	_princess.visible = false
	if raw_512 == null or raw_512.is_empty():
		return Image.create(256, 256, false, Image.FORMAT_RGBA8)
	raw_512.convert(Image.FORMAT_RGBA8)
	raw_512.resize(256, 256, Image.INTERPOLATE_LANCZOS)
	return raw_512


## Generates 15 crisp supersampled 128x128 Champagne-Gold Heraldic Outfit-Slot Silhouette PNGs
## (matching Option C's top 5x3 Outfit Slot selector tiles when empty).
static func bake_all_14_slot_silhouette_icons() -> int:
	var abs_dir: String = ProjectSettings.globalize_path(SLOTS_ART_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var keys: PackedStringArray = PackedStringArray([
		"OUTER_COAT", "MID_TOP", "INNER_TOP", "BOTTOM", "LEGWEAR", "SHOES", "GLOVES",
		"CROWN", "HAT", "__BASE__", "EYEWEAR", "EARRINGS", "NECKLACE", "BRACELETS", "RINGS",
	])
	var count: int = 0
	for sk: String in keys:
		var fname: String = "icon_slot_%s.png" % sk.trim_prefix("__").trim_suffix("__").to_lower()
		var img_256: Image = _raster_gold_slot_icon_256(sk)
		img_256.resize(128, 128, Image.INTERPOLATE_LANCZOS)
		if img_256.save_png(abs_dir.path_join(fname)) == OK:
			count += 1
	return count


static func _sd_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var pa: Vector2 = p - a
	var ba: Vector2 = b - a
	var h: float = clampf(pa.dot(ba) / maxf(ba.dot(ba), 0.00001), 0.0, 1.0)
	return (pa - ba * h).length()


static func _sd_box(p: Vector2, b: Vector2) -> float:
	var d: Vector2 = p.abs() - b
	return Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length() + minf(maxf(d.x, d.y), 0.0)


static func _eval_slot_sdf(p: Vector2, slot_key: String) -> float:
	# p is in [-1, 1]^2 (y downward)
	var sp: Vector2 = Vector2(absf(p.x), p.y)
	var d: float = 10.0
	match slot_key:
		"CROWN":
			var band: float = _sd_box(p - Vector2(0.0, 0.26), Vector2(0.56, 0.11)) - 0.03
			var c_spire: float = _sd_segment(p, Vector2(0.0, 0.20), Vector2(0.0, -0.44)) - 0.10
			var s_spire: float = _sd_segment(sp, Vector2(0.28, 0.22), Vector2(0.36, -0.26)) - 0.085
			var o_spire: float = _sd_segment(sp, Vector2(0.50, 0.24), Vector2(0.60, -0.10)) - 0.075
			var gem_c: float = (p - Vector2(0.0, -0.48)).length() - 0.085
			var gem_s: float = (sp - Vector2(0.36, -0.30)).length() - 0.065
			d = minf(band, minf(minf(c_spire, s_spire), minf(o_spire, minf(gem_c, gem_s))))
		"HAT":
			var brim: float = (Vector2(p.x * 0.62, (p.y - 0.16) * 2.8)).length() - 0.44
			var dome: float = (Vector2(p.x * 1.15, (p.y + 0.08) * 1.35)).length() - 0.36
			dome = maxf(dome, p.y - 0.16)
			var plume: float = _sd_segment(p, Vector2(0.18, -0.12), Vector2(0.58, -0.44)) - 0.08
			d = minf(minf(brim, dome), plume)
		"OUTER_COAT":
			var torso: float = _sd_segment(sp, Vector2(0.16, -0.46), Vector2(0.42, 0.60)) - 0.16
			var sleeve: float = _sd_segment(sp, Vector2(0.26, -0.40), Vector2(0.62, 0.18)) - 0.115
			var collar: float = _sd_box(p - Vector2(0.0, -0.52), Vector2(0.22, 0.07)) - 0.03
			var open_split: float = _sd_segment(p, Vector2(0.0, -0.36), Vector2(0.0, 0.68)) - 0.055
			d = maxf(minf(minf(torso, sleeve), collar), -open_split)
		"MID_TOP":
			var waist_w: float = lerpf(0.32, 0.23, exp(-pow((p.y - 0.06) / 0.26, 2.0)))
			var body_c: float = _sd_box(p - Vector2(0.0, 0.06), Vector2(waist_w, 0.44)) - 0.06
			var cup: float = (sp - Vector2(0.17, -0.36)).length() - 0.18
			var lace_gap: float = _sd_segment(p, Vector2(0.0, -0.30), Vector2(0.0, 0.36)) - 0.032
			d = maxf(minf(body_c, cup), -lace_gap)
		"INNER_TOP":
			var blouse: float = _sd_box(p - Vector2(0.0, 0.08), Vector2(0.30, 0.42)) - 0.07
			var puff: float = (sp - Vector2(0.40, -0.22)).length() - 0.18
			var neck_cut: float = (p - Vector2(0.0, -0.40)).length() - 0.17
			d = maxf(minf(blouse, puff), -neck_cut)
		"BOTTOM":
			var band_s: float = _sd_box(p - Vector2(0.0, -0.44), Vector2(0.28, 0.07)) - 0.02
			var flare_w: float = lerpf(0.28, 0.62, clampf((p.y + 0.38) / 0.92, 0.0, 1.0))
			var skirt_b: float = maxf(absf(p.x) - flare_w, absf(p.y - 0.06) - 0.46) - 0.03
			var pleat1: float = _sd_segment(sp, Vector2(0.16, -0.30), Vector2(0.28, 0.52)) - 0.018
			d = maxf(minf(band_s, skirt_b), -pleat1)
		"LEGWEAR":
			var leg_col: float = _sd_segment(sp, Vector2(0.24, -0.48), Vector2(0.22, 0.46)) - 0.115
			var foot_s: float = _sd_segment(sp, Vector2(0.22, 0.46), Vector2(0.34, 0.56)) - 0.095
			var cuff_b: float = _sd_box(sp - Vector2(0.24, -0.48), Vector2(0.14, 0.045)) - 0.015
			d = minf(minf(leg_col, foot_s), cuff_b)
		"SHOES":
			var shaft: float = _sd_segment(sp, Vector2(0.24, -0.36), Vector2(0.22, 0.28)) - 0.125
			var vamp: float = _sd_segment(sp, Vector2(0.22, 0.30), Vector2(0.44, 0.46)) - 0.11
			var heel: float = _sd_segment(sp, Vector2(0.14, 0.30), Vector2(0.14, 0.54)) - 0.048
			d = minf(minf(shaft, vamp), heel)
		"GLOVES":
			var palm: float = _sd_segment(sp, Vector2(0.28, 0.46), Vector2(0.26, -0.14)) - 0.125
			var f1: float = _sd_segment(sp, Vector2(0.20, -0.14), Vector2(0.19, -0.46)) - 0.048
			var f2: float = _sd_segment(sp, Vector2(0.30, -0.14), Vector2(0.31, -0.48)) - 0.048
			var thumb: float = _sd_segment(sp, Vector2(0.16, 0.02), Vector2(0.06, -0.20)) - 0.046
			d = minf(minf(palm, thumb), minf(f1, f2))
		"__BASE__":
			var bralette: float = (sp - Vector2(0.18, -0.18)).length() - 0.18
			var strap: float = _sd_segment(sp, Vector2(0.22, -0.32), Vector2(0.24, -0.54)) - 0.032
			var shorts: float = _sd_box(p - Vector2(0.0, 0.32), Vector2(0.34, 0.18)) - 0.05
			var leg_notch: float = _sd_segment(p, Vector2(0.0, 0.36), Vector2(0.0, 0.56)) - 0.04
			d = minf(minf(bralette, strap), maxf(shorts, -leg_notch))
		"EYEWEAR":
			var lens: float = absf((sp - Vector2(0.34, 0.02)).length() - 0.24) - 0.048
			var bridge: float = _sd_segment(p, Vector2(-0.10, -0.02), Vector2(0.10, -0.02)) - 0.036
			var temple: float = _sd_segment(sp, Vector2(0.58, 0.0), Vector2(0.72, -0.10)) - 0.032
			d = minf(minf(lens, bridge), temple)
		"EARRINGS":
			var stud: float = (sp - Vector2(0.30, -0.36)).length() - 0.075
			var link: float = _sd_segment(sp, Vector2(0.30, -0.28), Vector2(0.30, -0.08)) - 0.026
			var drop_p: Vector2 = sp - Vector2(0.30, 0.20)
			var pearl: float = Vector2(drop_p.x * 1.25, drop_p.y * 0.85).length() - 0.22
			d = minf(minf(stud, link), pearl)
		"NECKLACE":
			var chain_c: Vector2 = Vector2(p.x * 0.86, (p.y + 0.34) * 1.05)
			var chain_ring: float = maxf(absf(chain_c.length() - 0.48) - 0.044, -p.y - 0.38)
			var bail: float = _sd_segment(p, Vector2(0.0, 0.13), Vector2(0.0, 0.26)) - 0.032
			var gem_p: Vector2 = p - Vector2(0.0, 0.44)
			var teardrop: float = Vector2(gem_p.x * 1.32, gem_p.y * (1.18 if gem_p.y < 0.0 else 0.92)).length() - 0.19
			d = minf(minf(chain_ring, bail), teardrop)
		"BRACELETS":
			var ring_o: float = absf((p - Vector2(0.0, 0.04)).length() - 0.44) - 0.10
			var opening: float = _sd_box(p - Vector2(0.0, 0.48), Vector2(0.16, 0.14))
			var gem_top: float = _sd_box((p - Vector2(0.0, -0.40)).rotated(PI * 0.25), Vector2(0.11, 0.11)) - 0.02
			d = minf(maxf(ring_o, -opening), gem_top)
		"RINGS":
			var band_r: float = absf((p - Vector2(0.0, 0.14)).length() - 0.36) - 0.075
			var diamond: float = _sd_box((p - Vector2(0.0, -0.36)).rotated(PI * 0.25), Vector2(0.14, 0.14)) - 0.015
			var prong: float = _sd_segment(sp, Vector2(0.0, -0.22), Vector2(0.14, -0.28)) - 0.032
			d = minf(minf(band_r, diamond), prong)
	return d


static func _raster_gold_slot_icon_256(slot_key: String) -> Image:
	var sz: int = 256
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var gold_top: Color = Color(0.98, 0.89, 0.62, 1.0)
	var gold_bot: Color = Color(0.79, 0.61, 0.28, 1.0)
	var gold_rim: Color = Color(1.0, 0.96, 0.82, 1.0)
	var dark_ink: Color = Color(0.08, 0.05, 0.12, 0.88)

	for y: int in range(sz):
		var py: float = (float(y) / float(sz - 1)) * 2.0 - 1.0
		var grad_t: float = clampf(py * 0.5 + 0.5, 0.0, 1.0)
		var base_gold: Color = gold_top.lerp(gold_bot, grad_t)
		for x: int in range(sz):
			var px: float = (float(x) / float(sz - 1)) * 2.0 - 1.0
			var d: float = _eval_slot_sdf(Vector2(px, py), slot_key)
			var sh_d: float = _eval_slot_sdf(Vector2(px, py - 0.045), slot_key)
			var sh_a: float = 1.0 - smoothstep(-0.01, 0.035, sh_d)
			var ink_a: float = 1.0 - smoothstep(0.005, 0.032, d)
			var fill_a: float = 1.0 - smoothstep(-0.016, 0.006, d)
			var inner_hi: float = (1.0 - smoothstep(-0.055, -0.016, d)) * fill_a

			var out_c: Color = Color(0.0, 0.0, 0.0, 0.0)
			if sh_a > 0.005:
				out_c = Color(0.03, 0.01, 0.05, sh_a * 0.42)
			if ink_a > 0.005:
				var a1: float = ink_a + out_c.a * (1.0 - ink_a)
				var rgb1: Color = (dark_ink * ink_a + out_c * out_c.a * (1.0 - ink_a)) / maxf(a1, 0.001)
				out_c = Color(rgb1.r, rgb1.g, rgb1.b, a1)
			if fill_a > 0.005:
				var g_col: Color = base_gold.lerp(gold_rim, clampf((fill_a - inner_hi) * 0.75, 0.0, 0.85))
				var a2: float = fill_a + out_c.a * (1.0 - fill_a)
				var rgb2: Color = (g_col * fill_a + out_c * out_c.a * (1.0 - fill_a)) / maxf(a2, 0.001)
				out_c = Color(rgb2.r, rgb2.g, rgb2.b, a2)
			if out_c.a > 0.004:
				img.set_pixel(x, y, out_c)
	return img
