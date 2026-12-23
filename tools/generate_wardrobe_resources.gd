extends SceneTree

const GARMENTS_MANIFEST: String = "res://data/garments/manifest_skinned_garments.json"
const ACCESSORIES_MANIFEST: String = "res://data/accessories/manifest_socket_items.json"
const GARMENTS_OUT_DIR: String = "res://data/garments"
const ACCESSORIES_OUT_DIR: String = "res://data/accessories"
const CARDS_OUT_DIR: String = "res://scenes/ui/art/cards/wardrobe"
const UBER_SHADER_PATH: String = "res://shaders/anime_toon_uber.gdshader"
const OUTLINE_SHADER_PATH: String = "res://shaders/anime_toon_outline.gdshader"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	var render_cards: bool = user_args.has("--render-cards")

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(GARMENTS_OUT_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ACCESSORIES_OUT_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CARDS_OUT_DIR))

	var all_items: Array[GarmentData] = []
	all_items.append_array(_process_manifest(GARMENTS_MANIFEST, GARMENTS_OUT_DIR))
	all_items.append_array(_process_manifest(ACCESSORIES_MANIFEST, ACCESSORIES_OUT_DIR))

	print("[generate_wardrobe_resources] Generated %d GarmentData .tres resources." % all_items.size())

	if render_cards and not all_items.is_empty():
		await _render_all_3d_cards(all_items)

	quit(0)


func _process_manifest(manifest_path: String, out_dir: String) -> Array[GarmentData]:
	var results: Array[GarmentData] = []
	var abs_p: String = ProjectSettings.globalize_path(manifest_path)
	if not FileAccess.file_exists(abs_p):
		print("[generate_wardrobe_resources] Manifest not present yet (skipping): %s" % manifest_path)
		return results

	var f: FileAccess = FileAccess.open(abs_p, FileAccess.READ)
	if f == null:
		return results
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()

	var entries: Array = []
	if parsed is Array:
		entries = parsed as Array
	elif parsed is Dictionary:
		entries = (parsed as Dictionary).get("items", []) as Array

	var idx: int = 0
	for raw: Variant in entries:
		if not (raw is Dictionary):
			continue
		var d: Dictionary = raw as Dictionary
		var item_id: String = str(d.get("id", "")).strip_edges()
		if item_id.is_empty():
			continue

		var gd: GarmentData = GarmentData.new()
		gd.id = StringName(item_id)
		gd.display_name = str(d.get("display_name", item_id.capitalize()))
		gd.slot = GarmentData.key_to_slot(str(d.get("slot", "INNER_TOP")))
		gd.sort_order = int(d.get("sort_order", idx * 10))
		gd.scene_path = str(d.get("scene_path", d.get("glb_path", "")))
		gd.icon_path = CARDS_OUT_DIR.path_join(item_id + ".png")
		gd.socket_id = StringName(str(d.get("socket_id", "")))
		gd.hidden_body_zones = clampi(int(d.get("hidden_body_zones", 0)), 0, 127)
		var chains: PackedStringArray = PackedStringArray()
		for ch: Variant in (d.get("active_cloth_chains", []) as Array):
			chains.append(str(ch))
		gd.active_cloth_chains = chains
		gd.tuck_torso_waist = bool(d.get("tuck_torso_waist", false))
		gd.tuck_sleeves = bool(d.get("tuck_sleeves", false))
		gd.tuck_lower_cuff = bool(d.get("tuck_lower_cuff", false))
		gd.hat_crown_compress = clampf(float(d.get("hat_crown_compress", 0.0)), 0.0, 1.0)
		gd.hat_brim_y = float(d.get("hat_brim_y", 0.065))
		gd.use_matcap = bool(d.get("use_matcap", false))
		gd.is_sheer = bool(d.get("is_sheer", false))
		gd.pattern_id = clampi(int(d.get("pattern_id", 0)), 0, 5)
		gd.fabric_class = _resolve_fabric_class(d, gd)
		gd.layer_tier = clampi(int(d.get("layer_tier", _default_layer_tier(gd.slot))), 1, 5)
		var raw_radii: Variant = d.get("skirt_shell_radii", [])
		if raw_radii is Array and (raw_radii as Array).size() >= 4:
			var ra: Array = raw_radii as Array
			gd.skirt_shell_radii = Vector4(float(ra[0]), float(ra[1]), float(ra[2]), float(ra[3]))
		else:
			gd.skirt_shell_radii = Vector4.ZERO
		gd.rear_bustle_pad = clampf(float(d.get("rear_bustle_pad", 0.0)), 0.0, 0.25)
		gd.wind_flutter_strength = clampf(float(d.get("wind_flutter_strength", 0.25)), 0.0, 2.0)
		gd.float_gravity_scale = clampf(float(d.get("float_gravity_scale", 1.0)), 0.05, 2.0)

		var raw_pal: Variant = d.get("default_palette", [])
		if raw_pal is Array and (raw_pal as Array).size() >= 3:
			var arr: Array = raw_pal as Array
			gd.default_palette = PackedColorArray([
				_parse_color(arr[0], Color(0.86, 0.22, 0.36, 1.0)),
				_parse_color(arr[1], Color(0.97, 0.94, 0.89, 1.0)),
				_parse_color(arr[2], Color(0.92, 0.75, 0.30, 1.0)),
			])

		var save_path: String = out_dir.path_join(item_id + ".tres")
		var err: Error = ResourceSaver.save(gd, save_path)
		if err == OK:
			results.append(gd)
		else:
			printerr("[generate_wardrobe_resources] Failed to save %s (err=%d)" % [save_path, err])
		idx += 1

	return results


func _default_layer_tier(slot: GarmentData.GarmentSlot) -> int:
	match slot:
		GarmentData.GarmentSlot.LEGWEAR, GarmentData.GarmentSlot.INNER_TOP:
			return 1
		GarmentData.GarmentSlot.GLOVES:
			return 2
		GarmentData.GarmentSlot.BOTTOM:
			return 3
		GarmentData.GarmentSlot.MID_TOP, GarmentData.GarmentSlot.SHOES:
			return 4
		_:
			return 5


func _resolve_fabric_class(d: Dictionary, gd: GarmentData) -> GarmentData.FabricMaterialClass:
	if d.has("fabric_class"):
		return clampi(int(d.get("fabric_class", 0)), 0, 5) as GarmentData.FabricMaterialClass
	var id_l: String = String(gd.id).to_lower()
	if gd.is_sheer or id_l.contains("veil") or id_l.contains("organza") or id_l.contains("lace"):
		return GarmentData.FabricMaterialClass.GLASS_ORGANZA_LACE
	match gd.slot:
		GarmentData.GarmentSlot.CROWN, GarmentData.GarmentSlot.EARRINGS, GarmentData.GarmentSlot.BRACELETS, GarmentData.GarmentSlot.RINGS:
			if id_l.contains("ribbon") or id_l.contains("silk") or id_l.contains("pearl"):
				return GarmentData.FabricMaterialClass.ROYAL_BROCADE if not gd.use_matcap else GarmentData.FabricMaterialClass.FORGED_PLATE_METAL
			return GarmentData.FabricMaterialClass.FORGED_PLATE_METAL
		GarmentData.GarmentSlot.EYEWEAR:
			return GarmentData.FabricMaterialClass.FORGED_PLATE_METAL
		GarmentData.GarmentSlot.HAT:
			if gd.use_matcap or id_l.contains("helm") or id_l.contains("valkyrie") or id_l.contains("crown"):
				return GarmentData.FabricMaterialClass.FORGED_PLATE_METAL
			if id_l.contains("aviator") or id_l.contains("leather") or id_l.contains("ranger") or id_l.contains("tricorn") or id_l.contains("cowboy"):
				return GarmentData.FabricMaterialClass.SUPPLE_LEATHER
			if id_l.contains("witch") or id_l.contains("velvet") or id_l.contains("ermine") or id_l.contains("beret") or id_l.contains("cavalier"):
				return GarmentData.FabricMaterialClass.PLUSH_VELVET_DRAPE
			return GarmentData.FabricMaterialClass.ROYAL_BROCADE
	if gd.use_matcap:
		return GarmentData.FabricMaterialClass.FORGED_PLATE_METAL
	return GarmentData.FabricMaterialClass.SILK_POPLIN


func _parse_color(val: Variant, fallback: Color) -> Color:
	if val is String:
		return Color.html(val as String)
	if val is Array and (val as Array).size() >= 3:
		var a: Array = val as Array
		return Color(float(a[0]), float(a[1]), float(a[2]), 1.0)
	return fallback


func _render_all_3d_cards(items: Array[GarmentData]) -> void:
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(256, 256)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var stage: Node3D = Node3D.new()
	vp.add_child(stage)

	var env: Environment = Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.32, 0.18, 0.36, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.98, 0.92, 0.96, 1.0)
	env.ambient_light_energy = 0.36
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)

	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-26.0, 34.0, 0.0)
	light.light_color = Color(1.0, 0.96, 0.92, 1.0)
	light.light_energy = 1.15
	stage.add_child(light)

	var rim_l: DirectionalLight3D = DirectionalLight3D.new()
	rim_l.rotation_degrees = Vector3(-18.0, -148.0, 0.0)
	rim_l.light_color = Color(1.0, 0.88, 0.64, 1.0)
	rim_l.light_energy = 1.35
	stage.add_child(rim_l)

	var fill_l: DirectionalLight3D = DirectionalLight3D.new()
	fill_l.rotation_degrees = Vector3(12.0, -45.0, 0.0)
	fill_l.light_color = Color(0.86, 0.82, 1.0, 1.0)
	fill_l.light_energy = 0.55
	stage.add_child(fill_l)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 28.0
	cam.current = true
	stage.add_child(cam)

	var uber: Shader = ResourceLoader.load(UBER_SHADER_PATH) as Shader
	var outline: Shader = ResourceLoader.load(OUTLINE_SHADER_PATH) as Shader
	var rendered: int = 0

	for gd: GarmentData in items:
		if not ResourceLoader.exists(gd.scene_path):
			continue
		var packed: Resource = ResourceLoader.load(gd.scene_path)
		if not (packed is PackedScene):
			continue
		var inst: Node3D = (packed as PackedScene).instantiate() as Node3D
		if inst == null:
			continue
		stage.add_child(inst)
		inst.rotation_degrees = Vector3(0.0, 200.0, 0.0)

		var bounds: AABB = AABB()
		var has_bounds: bool = false
		var stack: Array[Node] = [inst]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is MeshInstance3D:
				var mi: MeshInstance3D = cur as MeshInstance3D
				if mi.mesh != null:
					var scount: int = mi.mesh.get_surface_count()
					var has_sheer_s: bool = false
					var has_opaque_s: bool = false
					for si0: int in range(scount):
						var om0: Material = mi.get_active_material(si0)
						var mn0: String = om0.resource_name.to_lower() if om0 != null else ""
						if mn0.contains("sheer"):
							has_sheer_s = true
						else:
							has_opaque_s = true
					var mixed_s: bool = has_sheer_s and has_opaque_s
					for si: int in range(scount):
						var orig_mat: Material = mi.get_active_material(si)
						var mname: String = orig_mat.resource_name.to_lower() if orig_mat != null else ""
						var is_metal: bool = mname.contains("metal")
						var is_sheer: bool = mname.contains("sheer")
						var mat: ShaderMaterial = PrincessCharacter.build_couture_garment_material(
							gd, gd.default_palette, is_metal, is_sheer,
							0.36, Color(1.0, 0.94, 0.84, 1.0), 0.72, Color(0.84, 0.62, 0.70, 1.0),
							0.0, 0.0, false, Color(0.95, 0.96, 1.0, 1.0), Color(0.86, 0.76, 0.72, 1.0),
							mixed_s
						)
						mi.set_surface_override_material(si, mat)
					var aabb: AABB = mi.global_transform * mi.get_aabb()
					bounds = aabb if not has_bounds else bounds.merge(aabb)
					has_bounds = true
			for ch: Node in cur.get_children():
				stack.append(ch)

		if has_bounds:
			var center: Vector3 = bounds.get_center()
			var max_dim: float = maxf(bounds.size.x, maxf(bounds.size.y, maxf(bounds.size.z, 0.012)))
			var dist: float = (max_dim * 0.56) / tan(deg_to_rad(cam.fov * 0.5))
			cam.look_at_from_position(center + Vector3(0.0, max_dim * 0.08, dist), center, Vector3.UP)
			await process_frame
			await process_frame
			var img: Image = vp.get_texture().get_image()
			if img != null and not img.is_empty():
				img.save_png(ProjectSettings.globalize_path(gd.icon_path))
				rendered += 1

		stage.remove_child(inst)
		inst.queue_free()

	vp.queue_free()
	print("[generate_wardrobe_resources] Rendered %d 4x MSAA 3D portrait cards to %s" % [rendered, CARDS_OUT_DIR])
