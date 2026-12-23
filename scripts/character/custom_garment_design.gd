class_name CustomGarmentDesign
extends Resource

const CUSTOM_GARMENTS_ROOT: String = "user://custom_garments"
const DESIGN_VERSION: int = 1

@export var design_id: StringName = &""
@export var display_name: String = "Custom Couture Piece"
@export var base_item_id: StringName = &""
@export var is_skin_conformal: bool = false
@export_range(0, 1, 1) var lingerie_slot: int = 0 # 0 = Top (UV0_Body), 1 = Bottom (UV0_Body)
@export_range(-1, 7, 1) var under_base_style: int = 2
@export var slot: GarmentData.GarmentSlot = GarmentData.GarmentSlot.BOTTOM
@export var fabric_class: GarmentData.FabricMaterialClass = GarmentData.FabricMaterialClass.ROYAL_BROCADE
@export_range(0, 5, 1) var pattern_id: int = 0
@export var palette: PackedColorArray = PackedColorArray([
	Color(0.76, 0.14, 0.26, 1.0),
	Color(0.97, 0.94, 0.89, 1.0),
	Color(0.93, 0.78, 0.36, 1.0),
])

# Parametric Cut, Length, Slit, Scallop & Silhouette Shaping (0.00 ms Shader + Vertex Flare)
@export var use_parametric_cut: bool = false
@export_range(0.18, 1.0, 0.01) var cut_hem_v_max: float = 1.0
@export_range(0.0, 0.55, 0.01) var cut_neckline_v_min: float = 0.0
@export_range(0.0, 0.78, 0.01) var cut_slit_depth_l: float = 0.0
@export_range(0.0, 0.78, 0.01) var cut_slit_depth_r: float = 0.0
@export_range(0.06, 0.44, 0.01) var cut_slit_angle_u: float = 0.20
@export_range(-0.42, 0.42, 0.01) var cut_asymmetry: float = 0.0
@export_range(0.0, 0.14, 0.005) var cut_scallop_amp: float = 0.0
@export_range(2.0, 24.0, 1.0) var cut_scallop_freq: float = 10.0
@export_range(0.0, 0.08, 0.002) var cut_edge_trim_width: float = 0.026
@export_range(-0.35, 0.65, 0.01) var shape_flare: float = 0.0

# Custom Uploaded Pattern / External Template Mapping
@export var uploaded_tex_path: String = ""
@export var uploaded_uv_scale: Vector2 = Vector2.ONE
@export var uploaded_uv_offset: Vector2 = Vector2.ZERO
@export_range(-180.0, 180.0, 1.0) var uploaded_uv_rot_deg: float = 0.0
@export var uploaded_as_dye_mask: bool = false
@export_range(0.0, 1.0, 0.01) var uploaded_blend: float = 1.0

# Flattened GPU Layer Baker Outputs (user://custom_garments/<design_id>/)
@export var baked_overlay_path: String = ""
@export var baked_cutout_mask_path: String = ""
@export var icon_card_path: String = ""
@export var has_alpha_cutouts: bool = false
@export var auto_border_mode: int = 1 # 0 = Off, 1 = Gold/Trim Piping, 2 = Scalloped Lace Edge, 3 = Dark Seam Stitch
@export_range(0.0, 16.0, 0.5) var auto_border_px: float = 5.0

# Non-Destructive Layer Stack (restored when re-opening piece in Royal Couturier)
@export var layers_data: Array[Dictionary] = []
@export var hidden_body_zones_override: int = -1


static func generate_design_id(prefix: String = "couture") -> StringName:
	var ticks: int = Time.get_unix_time_from_system() as int
	var usec: int = Time.get_ticks_usec() % 100000
	return StringName("%s_%d_%05d" % [prefix, ticks, usec])


func get_design_dir() -> String:
	var clean_id: String = String(design_id).strip_edges()
	if clean_id.is_empty():
		clean_id = "couture_draft"
	return CUSTOM_GARMENTS_ROOT.path_join(clean_id)


func has_active_cuts() -> bool:
	if has_alpha_cutouts:
		return true
	if not use_parametric_cut:
		return false
	return (
		cut_hem_v_max < 0.96
		or cut_neckline_v_min > 0.02
		or cut_slit_depth_l > 0.02
		or cut_slit_depth_r > 0.02
		or absf(cut_asymmetry) > 0.02
		or cut_scallop_amp > 0.005
	)


func compute_effective_hidden_zones(base_zones: int) -> int:
	if hidden_body_zones_override >= 0:
		return clampi(hidden_body_zones_override, 0, 127)
	var zones: int = base_zones
	# Whenever parametric cuts or Alpha-Scissors expose underlying skin, uncull affected zones so skin renders hole-free!
	if has_alpha_cutouts:
		return 0
	if use_parametric_cut:
		if slot == GarmentData.GarmentSlot.BOTTOM or slot == GarmentData.GarmentSlot.OUTER_COAT:
			if cut_hem_v_max < 0.92 or cut_slit_depth_l > 0.03 or cut_slit_depth_r > 0.03 or absf(cut_asymmetry) > 0.04:
				# Uncull Zone 6 (Thighs, bit 5) and Zone 7 (Shins, bit 6)
				zones &= ~(1 << 5)
				zones &= ~(1 << 6)
			if cut_hem_v_max < 0.48 or cut_neckline_v_min > 0.04:
				# Short micro-mini or low-waist -> uncull Zone 3 (Pelvis/Hips, bit 2)
				zones &= ~(1 << 2)
		elif slot == GarmentData.GarmentSlot.INNER_TOP or slot == GarmentData.GarmentSlot.MID_TOP:
			if cut_neckline_v_min > 0.03:
				# Low neckline / off-shoulder -> uncull Zone 1 (Upper Torso, bit 0) & Zone 4 (Shoulders, bit 3)
				zones &= ~(1 << 0)
				zones &= ~(1 << 3)
			if cut_hem_v_max < 0.90:
				# Cropped midriff top / short sleeves -> uncull Zone 2 (Waist, bit 1) & Zone 5 (Forearms, bit 4)
				zones &= ~(1 << 1)
				zones &= ~(1 << 4)
		elif slot == GarmentData.GarmentSlot.LEGWEAR:
			if cut_neckline_v_min > 0.03 or cut_hem_v_max < 0.95:
				zones &= ~(1 << 5)
				zones &= ~(1 << 6)
	return clampi(zones, 0, 127)


func to_garment_data(base_gd: GarmentData) -> GarmentData:
	var gd: GarmentData = GarmentData.new()
	gd.id = design_id
	gd.display_name = display_name
	gd.custom_design_id = design_id
	gd.custom_design_ref = self
	if base_gd != null:
		gd.slot = base_gd.slot
		gd.sort_order = -100 + base_gd.sort_order
		gd.scene_path = base_gd.scene_path
		gd.socket_id = base_gd.socket_id
		gd.active_cloth_chains = base_gd.active_cloth_chains.duplicate()
		gd.armor_weight_class = base_gd.armor_weight_class
		gd.layer_tier = base_gd.layer_tier
		var flare_pad: float = maxf(0.0, shape_flare * 0.08)
		gd.skirt_shell_radii = base_gd.skirt_shell_radii + Vector4(flare_pad, flare_pad, flare_pad, flare_pad)
		gd.rear_bustle_pad = maxf(0.0, base_gd.rear_bustle_pad + shape_flare * 0.04)
		gd.tuck_torso_waist = base_gd.tuck_torso_waist
		gd.tuck_sleeves = base_gd.tuck_sleeves
		gd.tuck_lower_cuff = base_gd.tuck_lower_cuff and (cut_hem_v_max > 0.85)
		gd.hat_crown_compress = base_gd.hat_crown_compress
		gd.hat_brim_y = base_gd.hat_brim_y
		gd.wind_flutter_strength = base_gd.wind_flutter_strength
		gd.float_gravity_scale = base_gd.float_gravity_scale
		gd.hidden_body_zones = compute_effective_hidden_zones(base_gd.hidden_body_zones)
	else:
		gd.slot = slot
		gd.sort_order = -100
		gd.hidden_body_zones = 0
	gd.fabric_class = fabric_class
	gd.pattern_id = pattern_id
	gd.use_matcap = (fabric_class == GarmentData.FabricMaterialClass.FORGED_PLATE_METAL)
	gd.is_sheer = (fabric_class == GarmentData.FabricMaterialClass.GLASS_ORGANZA_LACE)
	gd.default_palette = palette.duplicate()
	gd.icon_path = icon_card_path if not icon_card_path.is_empty() else (base_gd.icon_path if base_gd != null else "")
	return gd


static func _col_to_arr(c: Color) -> Array[float]:
	return [c.r, c.g, c.b, c.a]


static func _arr_to_col(v: Variant, fallback: Color) -> Color:
	if v is Array and (v as Array).size() >= 3:
		var a: Array = v as Array
		var alpha: float = float(a[3]) if a.size() >= 4 else 1.0
		return Color(float(a[0]), float(a[1]), float(a[2]), alpha)
	return fallback


func to_dict() -> Dictionary:
	var pal_arr: Array = []
	for c: Color in palette:
		pal_arr.append(_col_to_arr(c))
	return {
		"version": DESIGN_VERSION,
		"design_id": String(design_id),
		"display_name": display_name,
		"base_item_id": String(base_item_id),
		"is_skin_conformal": is_skin_conformal,
		"lingerie_slot": lingerie_slot,
		"under_base_style": under_base_style,
		"slot": int(slot),
		"fabric_class": int(fabric_class),
		"pattern_id": pattern_id,
		"palette": pal_arr,
		"use_parametric_cut": use_parametric_cut,
		"cut_hem_v_max": cut_hem_v_max,
		"cut_neckline_v_min": cut_neckline_v_min,
		"cut_slit_depth_l": cut_slit_depth_l,
		"cut_slit_depth_r": cut_slit_depth_r,
		"cut_slit_angle_u": cut_slit_angle_u,
		"cut_asymmetry": cut_asymmetry,
		"cut_scallop_amp": cut_scallop_amp,
		"cut_scallop_freq": cut_scallop_freq,
		"cut_edge_trim_width": cut_edge_trim_width,
		"shape_flare": shape_flare,
		"uploaded_tex_path": uploaded_tex_path,
		"uploaded_uv_scale": [uploaded_uv_scale.x, uploaded_uv_scale.y],
		"uploaded_uv_offset": [uploaded_uv_offset.x, uploaded_uv_offset.y],
		"uploaded_uv_rot_deg": uploaded_uv_rot_deg,
		"uploaded_as_dye_mask": uploaded_as_dye_mask,
		"uploaded_blend": uploaded_blend,
		"baked_overlay_path": baked_overlay_path,
		"baked_cutout_mask_path": baked_cutout_mask_path,
		"icon_card_path": icon_card_path,
		"has_alpha_cutouts": has_alpha_cutouts,
		"auto_border_mode": auto_border_mode,
		"auto_border_px": auto_border_px,
		"layers_data": layers_data.duplicate(true),
		"hidden_body_zones_override": hidden_body_zones_override,
	}


static func from_dict(d: Dictionary) -> CustomGarmentDesign:
	var res: CustomGarmentDesign = CustomGarmentDesign.new()
	res.design_id = StringName(str(d.get("design_id", "")))
	res.display_name = str(d.get("display_name", "Custom Couture Piece"))
	res.base_item_id = StringName(str(d.get("base_item_id", "")))
	res.is_skin_conformal = bool(d.get("is_skin_conformal", false))
	res.lingerie_slot = clampi(int(d.get("lingerie_slot", 0)), 0, 1)
	res.under_base_style = clampi(int(d.get("under_base_style", 2)), -1, 7)
	res.slot = clampi(int(d.get("slot", 3)), 0, 12) as GarmentData.GarmentSlot
	res.fabric_class = clampi(int(d.get("fabric_class", 1)), 0, 5) as GarmentData.FabricMaterialClass
	res.pattern_id = clampi(int(d.get("pattern_id", 0)), 0, 5)

	if d.get("palette") is Array:
		var pa: Array = d["palette"] as Array
		if pa.size() >= 3:
			res.palette = PackedColorArray([
				_arr_to_col(pa[0], Color(0.76, 0.14, 0.26, 1.0)),
				_arr_to_col(pa[1], Color(0.97, 0.94, 0.89, 1.0)),
				_arr_to_col(pa[2], Color(0.93, 0.78, 0.36, 1.0)),
			])

	res.use_parametric_cut = bool(d.get("use_parametric_cut", false))
	res.cut_hem_v_max = clampf(float(d.get("cut_hem_v_max", 1.0)), 0.18, 1.0)
	res.cut_neckline_v_min = clampf(float(d.get("cut_neckline_v_min", 0.0)), 0.0, 0.55)
	res.cut_slit_depth_l = clampf(float(d.get("cut_slit_depth_l", 0.0)), 0.0, 0.78)
	res.cut_slit_depth_r = clampf(float(d.get("cut_slit_depth_r", 0.0)), 0.0, 0.78)
	res.cut_slit_angle_u = clampf(float(d.get("cut_slit_angle_u", 0.20)), 0.06, 0.44)
	res.cut_asymmetry = clampf(float(d.get("cut_asymmetry", 0.0)), -0.42, 0.42)
	res.cut_scallop_amp = clampf(float(d.get("cut_scallop_amp", 0.0)), 0.0, 0.14)
	res.cut_scallop_freq = clampf(float(d.get("cut_scallop_freq", 10.0)), 2.0, 24.0)
	res.cut_edge_trim_width = clampf(float(d.get("cut_edge_trim_width", 0.026)), 0.0, 0.08)
	res.shape_flare = clampf(float(d.get("shape_flare", 0.0)), -0.35, 0.65)

	res.uploaded_tex_path = str(d.get("uploaded_tex_path", ""))
	if d.get("uploaded_uv_scale") is Array and (d["uploaded_uv_scale"] as Array).size() >= 2:
		var sc: Array = d["uploaded_uv_scale"] as Array
		res.uploaded_uv_scale = Vector2(float(sc[0]), float(sc[1]))
	if d.get("uploaded_uv_offset") is Array and (d["uploaded_uv_offset"] as Array).size() >= 2:
		var of: Array = d["uploaded_uv_offset"] as Array
		res.uploaded_uv_offset = Vector2(float(of[0]), float(of[1]))
	res.uploaded_uv_rot_deg = float(d.get("uploaded_uv_rot_deg", 0.0))
	res.uploaded_as_dye_mask = bool(d.get("uploaded_as_dye_mask", false))
	res.uploaded_blend = clampf(float(d.get("uploaded_blend", 1.0)), 0.0, 1.0)

	res.baked_overlay_path = str(d.get("baked_overlay_path", ""))
	res.baked_cutout_mask_path = str(d.get("baked_cutout_mask_path", ""))
	res.icon_card_path = str(d.get("icon_card_path", ""))
	res.has_alpha_cutouts = bool(d.get("has_alpha_cutouts", false))
	res.auto_border_mode = int(d.get("auto_border_mode", 1))
	res.auto_border_px = clampf(float(d.get("auto_border_px", 5.0)), 0.0, 16.0)
	res.hidden_body_zones_override = int(d.get("hidden_body_zones_override", -1))

	res.layers_data.clear()
	if d.get("layers_data") is Array:
		for item: Variant in (d["layers_data"] as Array):
			if item is Dictionary:
				res.layers_data.append((item as Dictionary).duplicate(true))
	return res


func save_to_disk() -> Error:
	if design_id.is_empty():
		design_id = generate_design_id("couture")
	var dir_path: String = get_design_dir()
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	if mk_err != OK and mk_err != ERR_ALREADY_EXISTS:
		return mk_err
	var json_path: String = dir_path.path_join("garment.json")
	var f: FileAccess = FileAccess.open(json_path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(to_dict(), "\t"))
	f.close()
	return OK


static func load_from_json_file(json_path: String) -> CustomGarmentDesign:
	if not FileAccess.file_exists(json_path):
		return null
	var f: FileAccess = FileAccess.open(json_path, FileAccess.READ)
	if f == null:
		return null
	var txt: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		return from_dict(parsed as Dictionary)
	return null


static func load_all_saved_designs() -> Array[CustomGarmentDesign]:
	var out: Array[CustomGarmentDesign] = []
	var abs_root: String = ProjectSettings.globalize_path(CUSTOM_GARMENTS_ROOT)
	if not DirAccess.dir_exists_absolute(abs_root):
		return out
	var dir: DirAccess = DirAccess.open(CUSTOM_GARMENTS_ROOT)
	if dir == null:
		return out
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if not entry.begins_with(".") and dir.current_is_dir():
			var jpath: String = CUSTOM_GARMENTS_ROOT.path_join(entry).path_join("garment.json")
			var des: CustomGarmentDesign = load_from_json_file(jpath)
			if des != null and not des.design_id.is_empty():
				out.append(des)
		entry = dir.get_next()
	dir.list_dir_end()
	return out
