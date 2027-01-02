class_name PrincessProfile
extends Resource

const MIN_HEIGHT_METERS: float = 1.48
const MAX_HEIGHT_METERS: float = 1.78
const DEFAULT_HEIGHT_METERS: float = 1.63

const CANONICAL_MORPH_NAMES: PackedStringArray = [
	"Body_Bust_Size",
	"Body_Waist_Taper",
	"Body_Waist_Fullness",
	"Body_Hip_Width",
	"Body_Glute_Volume",
	"Body_Thigh_Fullness",
	"Body_Shoulder_Width",
	"Body_Arm_Tone",
	"Body_Muscle_Mass",
	"Body_Fat_Mass",
	"Body_Frame_Stocky",
	"Body_Frame_Slender",
	"Face_Round",
	"Face_Heart",
	"Face_Oval",
	"Face_Square",
	"Eye_Size",
	"Eye_Tilt_Up",
	"Eye_Tilt_Down",
	"Eye_Half_Lidded",
	"Eye_Spacing",
	"Eye_Pos_Y",
	"Eye_Jitome",
	"Eye_Narrow_Kitsune",
	"Eye_Iris_Scale",
	"Eye_Lash_Volume",
	"Brow_Arch",
	"Brow_Tilt",
	"Brow_Thick",
	"Nose_Petite",
	"Nose_Bridge",
	"Nose_Upturned",
	"Nose_Aquiline",
	"Nose_Width",
	"Mouth_Smile",
	"Mouth_Width",
	"Mouth_Fullness",
	"Mouth_Cat",
	"Mouth_Smirk_R",
	"Mouth_Downturn",
	"Height_Short",
	"Height_Tall",
]

@export var princess_name: String = "Princess Aurelia"
@export_range(1.48, 1.78, 0.005) var height_meters: float = DEFAULT_HEIGHT_METERS
@export_range(0.0, 1.0, 0.01) var muscle_mass: float = 0.0
@export_range(0.0, 1.0, 0.01) var fat_mass: float = 0.0
@export_range(-1.0, 1.0, 0.01) var stocky_slender: float = 0.0
@export_range(-1.0, 1.0, 0.01) var inseam_ratio: float = 0.0
@export var jaw_shape: StringName = &"pointy"
@export var morph_weights: Dictionary = {}

@export var skin_color: Color = Color(1.0, 0.94, 0.91, 1.0)
@export var hair_root_color: Color = Color(0.45, 0.25, 0.14, 1.0)
@export var hair_tip_color: Color = Color(0.86, 0.62, 0.34, 1.0)
@export var hair_trim_color: Color = Color(0.86, 0.22, 0.36, 1.0)
@export_range(0, 3, 1) var hair_accent_mode: int = 0
@export var eye_primary_color: Color = Color(0.28, 0.14, 0.09, 1.0)
@export var eye_secondary_color: Color = Color(0.84, 0.56, 0.26, 1.0)
@export_range(0, 5, 1) var iris_style: int = 0
@export var brow_color: Color = Color(0.32, 0.20, 0.16, 1.0)
@export var match_brow_to_hair: bool = true
@export_range(0, 3, 1) var brow_style: int = 0
@export_range(-1.0, 1.0, 0.01) var brow_pos_y: float = 0.0
@export_range(0, 3, 1) var lash_style: int = 0
@export_range(0, 7, 1) var eye_lash_style: int = 0
@export_range(0, 7, 1) var mouth_style: int = 0
@export_range(0, 5, 1) var nose_style: int = 1
@export_range(0.0, 1.0, 0.01) var nose_ink_intensity: float = 0.75

@export var blush_color: Color = Color(0.95, 0.48, 0.52, 1.0)
@export_range(0.0, 1.0, 0.01) var blush_intensity: float = 0.45
@export_range(0, 3, 1) var blush_style: int = 0
@export var eyeshadow_color: Color = Color(0.76, 0.44, 0.58, 1.0)
@export_range(0.0, 1.0, 0.01) var eyeshadow_intensity: float = 0.25
@export var lip_color: Color = Color(0.91, 0.52, 0.58, 1.0)
@export_range(0.0, 1.0, 0.01) var lip_intensity: float = 0.20
@export_range(0.0, 1.0, 0.01) var lip_gloss: float = 0.25
@export var freckle_color: Color = Color(0.86, 0.60, 0.43, 1.0)
@export_range(0.0, 1.0, 0.01) var freckle_density: float = 0.0
@export_range(0.6, 1.4, 0.01) var freckle_size: float = 1.0
@export_range(0, 3, 1) var freckle_pattern: int = 0
@export_range(0, 5, 1) var mole_selector: int = 0
@export_range(0, 1, 1) var ui_theme_id: int = 0
@export var preferred_atmosphere_id: String = "royal_rose_garden"
@export var castle_lighting_preset_id: String = ""

@export_range(-1, 8, 1) var under_top_style: int = 0
@export_range(-1, 8, 1) var under_bottom_style: int = 0
@export var under_top_primary: Color = Color(0.97, 0.94, 0.92, 1.0)
@export var under_top_trim: Color = Color(0.88, 0.66, 0.74, 1.0)
@export var under_bottom_primary: Color = Color(0.97, 0.94, 0.92, 1.0)
@export var under_bottom_trim: Color = Color(0.88, 0.66, 0.74, 1.0)
@export var match_bottom_to_top: bool = true

@export var hair_scalp_id: StringName = &"scalp_wavy"
@export var hair_bangs_id: StringName = &"bangs_wavy"
@export var hair_back_id: StringName = &"back_wavy"
@export_range(0.45, 1.55, 0.01) var hair_back_length: float = 1.0
@export_range(0.70, 1.32, 0.01) var hair_bangs_length: float = 1.0

@export var outfit_id: StringName = &"outfit_silk_riding_habit"
@export var headpiece_id: StringName = &"headpiece_gold_tiara"
@export var weapon_id: StringName = &"weapon_jousting_lance"
@export var mount_id: StringName = &"mount_palfrey"
@export var outfit_palette: PackedColorArray = PackedColorArray([
	Color(0.86, 0.22, 0.36, 1.0),
	Color(0.97, 0.94, 0.89, 1.0),
	Color(0.92, 0.75, 0.30, 1.0),
])

# Milestone 2: 13-slot modular wardrobe & accessory placement state
@export var equipped_wardrobe: Dictionary = {}
@export var wardrobe_palettes: Dictionary = {}
@export var wardrobe_item_palettes: Dictionary = {}
@export var wardrobe_item_styles: Dictionary = {}
@export var eyewear_perched: bool = false
@export_range(0, 2, 1) var earring_side: int = 0
@export_range(0, 2, 1) var bracelet_side: int = 0
@export_range(0, 2, 1) var ring_hand: int = 0
@export_range(-25.0, 25.0, 0.5) var crown_tilt_deg: float = 0.0
@export_range(-0.04, 0.04, 0.002) var crown_height_offset: float = 0.0


func _init() -> void:
	ensure_canonical_morphs()
	ensure_wardrobe_slots()


func ensure_wardrobe_slots() -> void:
	for sk: String in GarmentData.SLOT_KEYS:
		if not equipped_wardrobe.has(sk):
			equipped_wardrobe[sk] = &""


func get_equipped_item(slot_key: String) -> StringName:
	return StringName(str(equipped_wardrobe.get(slot_key, "")))


func set_equipped_item(slot_key: String, item_id: StringName) -> void:
	var prev_id: StringName = get_equipped_item(slot_key)
	equipped_wardrobe[slot_key] = item_id
	if not item_id.is_empty() and item_id != &"none":
		_keep_one_piece_exclusive(slot_key, item_id)
	if prev_id != item_id:
		var id_s: String = String(item_id)
		if not id_s.is_empty() and wardrobe_item_palettes.has(id_s):
			var saved: Variant = wardrobe_item_palettes[id_s]
			if saved is PackedColorArray and (saved as PackedColorArray).size() >= 3:
				wardrobe_palettes[slot_key] = (saved as PackedColorArray).duplicate()
			else:
				wardrobe_palettes.erase(slot_key)
		else:
			wardrobe_palettes.erase(slot_key)


## A dress takes the place of top, corset and skirt: putting one on removes the tops,
## and putting a top or corset on removes the dress.
func _keep_one_piece_exclusive(slot_key: String, item_id: StringName) -> void:
	if slot_key == "BOTTOM" and GarmentData.is_one_piece_id(item_id):
		set_equipped_item("INNER_TOP", &"")
		set_equipped_item("MID_TOP", &"")
	elif (slot_key == "INNER_TOP" or slot_key == "MID_TOP") and GarmentData.is_one_piece_id(get_equipped_item("BOTTOM")):
		set_equipped_item("BOTTOM", &"")


func get_item_palette(item_id: StringName, fallback: PackedColorArray = PackedColorArray()) -> PackedColorArray:
	var id_s: String = String(item_id)
	if not id_s.is_empty() and wardrobe_item_palettes.has(id_s):
		var v: Variant = wardrobe_item_palettes[id_s]
		if v is PackedColorArray and (v as PackedColorArray).size() >= 3:
			return (v as PackedColorArray).duplicate()
	if fallback.size() >= 3:
		return fallback.duplicate()
	return outfit_palette.duplicate()


func set_item_palette(item_id: StringName, colors: PackedColorArray) -> void:
	var id_s: String = String(item_id)
	if id_s.is_empty() or colors.size() < 3:
		return
	var clean: PackedColorArray = PackedColorArray([colors[0], colors[1], colors[2]])
	wardrobe_item_palettes[id_s] = clean
	for sk: String in GarmentData.SLOT_KEYS:
		if get_equipped_item(sk) == item_id:
			wardrobe_palettes[sk] = clean.duplicate()


func reset_item_palette(item_id: StringName) -> void:
	var id_s: String = String(item_id)
	if not id_s.is_empty():
		wardrobe_item_palettes.erase(id_s)
		for sk: String in GarmentData.SLOT_KEYS:
			if get_equipped_item(sk) == item_id:
				wardrobe_palettes.erase(sk)


func get_item_style(item_id: StringName) -> Dictionary:
	var id_s: String = String(item_id)
	if not id_s.is_empty() and wardrobe_item_styles.has(id_s) and (wardrobe_item_styles[id_s] is Dictionary):
		var d: Dictionary = wardrobe_item_styles[id_s] as Dictionary
		var jmats: Array[int] = [-1, -1, -1]
		var raw_jm: Variant = d.get("jewel_mats", null)
		if raw_jm is Array and (raw_jm as Array).size() >= 3:
			var rja: Array = raw_jm as Array
			jmats = [
				clampi(int(rja[0]), -1, 4),
				clampi(int(rja[1]), -1, 4),
				clampi(int(rja[2]), -1, 4),
			]
		return {
			"fabric": clampi(int(d.get("fabric", -1)), -1, 5),
			"pattern": clampi(int(d.get("pattern", -1)), -1, 9),
			"scale": clampi(int(d.get("scale", 1)), 0, 2),
			"sparkle": bool(d.get("sparkle", false)),
			"jewel_mats": jmats,
		}
	return {"fabric": -1, "pattern": -1, "scale": 1, "sparkle": false, "jewel_mats": [-1, -1, -1]}


func set_item_style(item_id: StringName, style_dict: Dictionary) -> void:
	var id_s: String = String(item_id)
	if id_s.is_empty():
		return
	var fab: int = clampi(int(style_dict.get("fabric", -1)), -1, 5)
	var pat: int = clampi(int(style_dict.get("pattern", -1)), -1, 9)
	var sc: int = clampi(int(style_dict.get("scale", 1)), 0, 2)
	var spk: bool = bool(style_dict.get("sparkle", false))
	var jmats: Array[int] = [-1, -1, -1]
	var raw_jm: Variant = style_dict.get("jewel_mats", null)
	if raw_jm is Array and (raw_jm as Array).size() >= 3:
		var rja: Array = raw_jm as Array
		jmats = [
			clampi(int(rja[0]), -1, 4),
			clampi(int(rja[1]), -1, 4),
			clampi(int(rja[2]), -1, 4),
		]
	var jm_is_def: bool = (jmats[0] == -1 and jmats[1] == -1 and jmats[2] == -1)
	if fab == -1 and pat == -1 and sc == 1 and (not spk) and jm_is_def:
		wardrobe_item_styles.erase(id_s)
	else:
		var entry: Dictionary = {
			"fabric": fab,
			"pattern": pat,
			"scale": sc,
			"sparkle": spk,
		}
		if not jm_is_def:
			entry["jewel_mats"] = jmats
		wardrobe_item_styles[id_s] = entry


static func resolve_default_jewel_mats(gdata: GarmentData) -> Vector3i:
	if gdata == null or not GarmentData.is_jewelry_slot(gdata.slot):
		return Vector3i(0, 1, 0)
	var id_l: String = String(gdata.id).to_lower()
	var m0: int = 0 # 0=Shiny Metal, 1=Faceted Gem, 2=Smooth Pearl, 3=Rainbow Opal, 4=Glossy Enamel
	var m1: int = 1
	var m2: int = 0
	if id_l.contains("pearl_heart") or id_l.contains("triplestrand_pearl"):
		m0 = 2
	elif id_l.contains("duelist_buckle") or id_l.contains("silk_rose") or id_l.contains("velvet_cameo") or id_l.contains("winged_heart_choker"):
		m0 = 4
	if id_l.contains("triplestrand_pearl"):
		m1 = 1
	elif id_l.contains("velvet_cameo") or id_l.contains("pearl"):
		m1 = 2
	elif id_l.contains("starlight") or id_l.contains("crystal") or id_l.contains("moon"):
		m1 = 3
	elif id_l.contains("enamel") or id_l.contains("rose") or id_l.contains("huggie"):
		m1 = 4
	if id_l.contains("halo") or id_l.contains("diamond") or id_l.contains("gem_studs") or id_l.contains("riviere"):
		m2 = 1
	elif (id_l.contains("pearl") and not id_l.contains("triplestrand_pearl")) or id_l.contains("heart_shades"):
		m2 = 2
	return Vector3i(m0, m1, m2)


func resolve_effective_jewel_mats(item_id: StringName, gdata: GarmentData) -> Vector3i:
	var def_m: Vector3i = resolve_default_jewel_mats(gdata)
	var st: Dictionary = get_item_style(item_id)
	var raw_jm: Variant = st.get("jewel_mats", null)
	if raw_jm is Array and (raw_jm as Array).size() >= 3:
		var rja: Array = raw_jm as Array
		var j0: int = int(rja[0])
		var j1: int = int(rja[1])
		var j2: int = int(rja[2])
		return Vector3i(
			clampi(j0, 0, 4) if j0 >= 0 else def_m.x,
			clampi(j1, 0, 4) if j1 >= 0 else def_m.y,
			clampi(j2, 0, 4) if j2 >= 0 else def_m.z
		)
	return def_m


func set_item_jewel_channel_mat(item_id: StringName, channel_idx: int, mat_id: int, gdata: GarmentData) -> void:
	var eff: Vector3i = resolve_effective_jewel_mats(item_id, gdata)
	var arr: Array[int] = [eff.x, eff.y, eff.z]
	arr[clampi(channel_idx, 0, 2)] = clampi(mat_id, 0, 4)
	set_item_style_field(item_id, "jewel_mats", arr)


func sanitize_unknown_wardrobe_items(wdb: Node) -> bool:
	if wdb == null or not wdb.has_method("get_garment"):
		return false
	var gdict: Variant = wdb.get("garments")
	if gdict is Dictionary and (gdict as Dictionary).is_empty():
		return false
	var cleaned: bool = false
	for sk: String in GarmentData.SLOT_KEYS:
		var eq_id: StringName = get_equipped_item(sk)
		if not eq_id.is_empty() and eq_id != &"none":
			if wdb.call("get_garment", eq_id) == null:
				equipped_wardrobe[sk] = &""
				wardrobe_palettes.erase(sk)
				cleaned = true
	# A hand-edited save could hold a dress together with a top.
	if GarmentData.is_one_piece_id(get_equipped_item("BOTTOM")):
		for top_key: String in ["INNER_TOP", "MID_TOP"]:
			if not get_equipped_item(top_key).is_empty():
				set_equipped_item(top_key, &"")
				cleaned = true
	return cleaned


func reset_item_style(item_id: StringName) -> void:
	var id_s: String = String(item_id)
	if not id_s.is_empty():
		wardrobe_item_styles.erase(id_s)


func set_item_style_field(item_id: StringName, field_key: String, val: Variant) -> void:
	var st: Dictionary = get_item_style(item_id)
	st[field_key] = val
	set_item_style(item_id, st)


func resolve_effective_fabric(item_id: StringName, gdata: GarmentData) -> int:
	var st: Dictionary = get_item_style(item_id)
	var f: int = int(st.get("fabric", -1))
	if f >= 0:
		return clampi(f, 0, 5)
	return int(gdata.fabric_class) if gdata != null else 0


func resolve_effective_pattern(item_id: StringName, gdata: GarmentData) -> int:
	var st: Dictionary = get_item_style(item_id)
	var p: int = int(st.get("pattern", -1))
	if p >= 0:
		return clampi(p, 0, 9)
	return clampi(gdata.pattern_id, 0, 9) if gdata != null else 0


func resolve_pattern_scale_float(item_id: StringName) -> float:
	var st: Dictionary = get_item_style(item_id)
	var s: int = int(st.get("scale", 1))
	if s <= 0:
		return 0.72
	elif s >= 2:
		return 1.42
	return 1.0


func resolve_item_sparkle(item_id: StringName) -> bool:
	return bool(get_item_style(item_id).get("sparkle", false))


func get_slot_palette(slot_key: String, fallback: PackedColorArray = PackedColorArray()) -> PackedColorArray:
	var eq_id: StringName = get_equipped_item(slot_key)
	var eq_s: String = String(eq_id)
	if not eq_s.is_empty() and wardrobe_item_palettes.has(eq_s):
		var iv: Variant = wardrobe_item_palettes[eq_s]
		if iv is PackedColorArray and (iv as PackedColorArray).size() >= 3:
			return (iv as PackedColorArray).duplicate()
	if wardrobe_palettes.has(slot_key):
		var v: Variant = wardrobe_palettes[slot_key]
		if v is PackedColorArray and (v as PackedColorArray).size() >= 3:
			return (v as PackedColorArray).duplicate()
	if fallback.size() >= 3:
		return fallback.duplicate()
	return outfit_palette.duplicate()


func set_slot_palette(slot_key: String, colors: PackedColorArray) -> void:
	if colors.size() >= 3:
		var clean: PackedColorArray = PackedColorArray([colors[0], colors[1], colors[2]])
		wardrobe_palettes[slot_key] = clean
		var eq_id: StringName = get_equipped_item(slot_key)
		if not eq_id.is_empty():
			wardrobe_item_palettes[String(eq_id)] = clean.duplicate()


func ensure_canonical_morphs() -> void:
	for morph_name: String in CANONICAL_MORPH_NAMES:
		if not morph_weights.has(morph_name):
			morph_weights[morph_name] = 0.0


func set_morph(morph_name: String, value: float) -> void:
	morph_weights[morph_name] = clampf(value, -1.0, 1.0)


func get_morph(morph_name: String) -> float:
	return float(morph_weights.get(morph_name, 0.0))


func get_bipolar_waist() -> float:
	return clampf(get_morph("Body_Waist_Fullness") - get_morph("Body_Waist_Taper"), -1.0, 1.0)


func set_bipolar_waist(value: float) -> void:
	var v: float = clampf(value, -1.0, 1.0)
	if v < -0.0001:
		set_morph("Body_Waist_Taper", -v)
		set_morph("Body_Waist_Fullness", 0.0)
	elif v > 0.0001:
		set_morph("Body_Waist_Taper", 0.0)
		set_morph("Body_Waist_Fullness", v)
	else:
		set_morph("Body_Waist_Taper", 0.0)
		set_morph("Body_Waist_Fullness", 0.0)


func to_dict() -> Dictionary:
	ensure_canonical_morphs()
	var serialized_morphs: Dictionary = {}
	for morph_name: String in CANONICAL_MORPH_NAMES:
		serialized_morphs[morph_name] = clampf(float(morph_weights.get(morph_name, 0.0)), -1.0, 1.0)
	var palette_hex: Array[String] = []
	for col: Color in outfit_palette:
		palette_hex.append(col.to_html(true))
	ensure_wardrobe_slots()
	var ser_wardrobe: Dictionary = {}
	for sk: String in GarmentData.SLOT_KEYS:
		ser_wardrobe[sk] = String(get_equipped_item(sk))
	var ser_palettes: Dictionary = {}
	for pk: Variant in wardrobe_palettes.keys():
		var p_arr: PackedColorArray = get_slot_palette(String(pk))
		ser_palettes[String(pk)] = [p_arr[0].to_html(true), p_arr[1].to_html(true), p_arr[2].to_html(true)]
	var ser_item_palettes: Dictionary = {}
	for ik: Variant in wardrobe_item_palettes.keys():
		var ip_arr: PackedColorArray = get_item_palette(StringName(str(ik)))
		ser_item_palettes[String(ik)] = [ip_arr[0].to_html(true), ip_arr[1].to_html(true), ip_arr[2].to_html(true)]
	var ser_item_styles: Dictionary = {}
	for sk_st: Variant in wardrobe_item_styles.keys():
		var sid_str: String = String(sk_st)
		var raw_d: Variant = wardrobe_item_styles[sk_st]
		if raw_d is Dictionary:
			ser_item_styles[sid_str] = (raw_d as Dictionary).duplicate(true)
	return {
		"version": 5,
		"princess_name": princess_name,
		"ui_theme_id": clampi(ui_theme_id, 0, 1),
		"preferred_atmosphere_id": preferred_atmosphere_id if not preferred_atmosphere_id.is_empty() else "royal_rose_garden",
		"castle_lighting_preset_id": castle_lighting_preset_id,
		"height_meters": clampf(height_meters, MIN_HEIGHT_METERS, MAX_HEIGHT_METERS),
		"muscle_mass": clampf(muscle_mass, 0.0, 1.0),
		"fat_mass": clampf(fat_mass, 0.0, 1.0),
		"stocky_slender": clampf(stocky_slender, -1.0, 1.0),
		"inseam_ratio": clampf(inseam_ratio, -1.0, 1.0),
		"jaw_shape": String(jaw_shape),
		"morph_weights": serialized_morphs,
		"colors": {
			"skin": skin_color.to_html(true),
			"hair_root": hair_root_color.to_html(true),
			"hair_tip": hair_tip_color.to_html(true),
			"hair_trim": hair_trim_color.to_html(true),
			"hair_accent_mode": clampi(hair_accent_mode, 0, 3),
			"eye_primary": eye_primary_color.to_html(true),
			"eye_secondary": eye_secondary_color.to_html(true),
			"iris_style": clampi(iris_style, 0, 5),
			"brow": brow_color.to_html(true),
			"match_brow_to_hair": match_brow_to_hair,
			"brow_style": clampi(brow_style, 0, 3),
			"brow_pos_y": clampf(brow_pos_y, -1.0, 1.0),
			"lash_style": clampi(lash_style, 0, 3),
			"eye_lash_style": clampi(eye_lash_style, 0, 7),
			"mouth_style": clampi(mouth_style, 0, 7),
			"nose_style": clampi(nose_style, 0, 5),
			"nose_ink_intensity": clampf(nose_ink_intensity, 0.0, 1.0),
		},
		"makeup": {
			"blush_color": blush_color.to_html(true),
			"blush_intensity": clampf(blush_intensity, 0.0, 1.0),
			"blush_style": clampi(blush_style, 0, 3),
			"eyeshadow_color": eyeshadow_color.to_html(true),
			"eyeshadow_intensity": clampf(eyeshadow_intensity, 0.0, 1.0),
			"lip_color": lip_color.to_html(true),
			"lip_intensity": clampf(lip_intensity, 0.0, 1.0),
			"lip_gloss": clampf(lip_gloss, 0.0, 1.0),
			"freckle_color": freckle_color.to_html(true),
			"freckle_density": clampf(freckle_density, 0.0, 1.0),
			"freckle_size": clampf(freckle_size, 0.6, 1.4),
			"freckle_pattern": clampi(freckle_pattern, 0, 3),
			"mole_selector": clampi(mole_selector, 0, 5),
		},
		"undergarments": {
			"top_style": clampi(under_top_style, -1, 8),
			"bottom_style": clampi(under_bottom_style, -1, 8),
			"top_primary": under_top_primary.to_html(true),
			"top_trim": under_top_trim.to_html(true),
			"bottom_primary": under_bottom_primary.to_html(true),
			"bottom_trim": under_bottom_trim.to_html(true),
			"match_bottom_to_top": match_bottom_to_top,
		},
		"slots": {
			"hair_scalp_id": String(hair_scalp_id),
			"hair_bangs_id": String(hair_bangs_id),
			"hair_back_id": String(hair_back_id),
			"hair_back_length": clampf(hair_back_length, 0.45, 1.55),
			"hair_bangs_length": clampf(hair_bangs_length, 0.70, 1.32),
			"outfit_id": String(outfit_id),
			"headpiece_id": String(headpiece_id),
			"weapon_id": String(weapon_id),
			"mount_id": String(mount_id),
		},
		"outfit_palette": palette_hex,
		"equipped_wardrobe": ser_wardrobe,
		"wardrobe_palettes": ser_palettes,
		"wardrobe_item_palettes": ser_item_palettes,
		"wardrobe_item_styles": ser_item_styles,
		"accessory_placement": {
			"eyewear_perched": eyewear_perched,
			"earring_side": clampi(earring_side, 0, 2),
			"bracelet_side": clampi(bracelet_side, 0, 2),
			"ring_hand": clampi(ring_hand, 0, 2),
			"crown_tilt_deg": clampf(crown_tilt_deg, -25.0, 25.0),
			"crown_height_offset": clampf(crown_height_offset, -0.04, 0.04),
		},
	}


static func from_dict(data: Dictionary) -> PrincessProfile:
	var profile: PrincessProfile = PrincessProfile.new()
	profile.princess_name = str(data.get("princess_name", profile.princess_name))
	profile.ui_theme_id = clampi(int(data.get("ui_theme_id", profile.ui_theme_id)), 0, 1)
	var loaded_atmo: String = str(data.get("preferred_atmosphere_id", "royal_rose_garden")).strip_edges()
	profile.preferred_atmosphere_id = loaded_atmo if not loaded_atmo.is_empty() else "royal_rose_garden"
	profile.castle_lighting_preset_id = str(data.get("castle_lighting_preset_id", "")).strip_edges()
	profile.height_meters = clampf(
		float(data.get("height_meters", DEFAULT_HEIGHT_METERS)),
		MIN_HEIGHT_METERS,
		MAX_HEIGHT_METERS
	)
	profile.muscle_mass = clampf(float(data.get("muscle_mass", 0.0)), 0.0, 1.0)
	profile.fat_mass = clampf(float(data.get("fat_mass", 0.0)), 0.0, 1.0)
	profile.stocky_slender = clampf(float(data.get("stocky_slender", 0.0)), -1.0, 1.0)
	profile.inseam_ratio = clampf(float(data.get("inseam_ratio", 0.0)), -1.0, 1.0)
	profile.jaw_shape = StringName(str(data.get("jaw_shape", "pointy")))

	var raw_morphs: Variant = data.get("morph_weights", {})
	if raw_morphs is Dictionary:
		for morph_name: String in CANONICAL_MORPH_NAMES:
			if raw_morphs.has(morph_name):
				profile.morph_weights[morph_name] = clampf(float(raw_morphs[morph_name]), -1.0, 1.0)

	var colors: Variant = data.get("colors", {})
	if colors is Dictionary:
		profile.skin_color = Color.html(str(colors.get("skin", profile.skin_color.to_html(true))))
		profile.hair_root_color = Color.html(str(colors.get("hair_root", profile.hair_root_color.to_html(true))))
		profile.hair_tip_color = Color.html(str(colors.get("hair_tip", profile.hair_tip_color.to_html(true))))
		profile.hair_trim_color = Color.html(str(colors.get("hair_trim", profile.hair_trim_color.to_html(true))))
		profile.hair_accent_mode = clampi(int(colors.get("hair_accent_mode", profile.hair_accent_mode)), 0, 3)
		profile.eye_primary_color = Color.html(str(colors.get("eye_primary", profile.eye_primary_color.to_html(true))))
		profile.eye_secondary_color = Color.html(str(colors.get("eye_secondary", profile.eye_secondary_color.to_html(true))))
		profile.iris_style = clampi(int(colors.get("iris_style", profile.iris_style)), 0, 5)
		profile.brow_color = Color.html(str(colors.get("brow", profile.brow_color.to_html(true))))
		profile.match_brow_to_hair = bool(colors.get("match_brow_to_hair", profile.match_brow_to_hair))
		profile.brow_style = clampi(int(colors.get("brow_style", profile.brow_style)), 0, 3)
		profile.brow_pos_y = clampf(float(colors.get("brow_pos_y", profile.brow_pos_y)), -1.0, 1.0)
		profile.lash_style = clampi(int(colors.get("lash_style", profile.lash_style)), 0, 3)
		profile.eye_lash_style = clampi(int(colors.get("eye_lash_style", profile.eye_lash_style)), 0, 7)
		profile.mouth_style = clampi(int(colors.get("mouth_style", profile.mouth_style)), 0, 7)
		profile.nose_style = clampi(int(colors.get("nose_style", profile.nose_style)), 0, 5)
		profile.nose_ink_intensity = clampf(float(colors.get("nose_ink_intensity", profile.nose_ink_intensity)), 0.0, 1.0)

	var makeup: Variant = data.get("makeup", {})
	if makeup is Dictionary:
		profile.blush_color = Color.html(str(makeup.get("blush_color", profile.blush_color.to_html(true))))
		profile.blush_intensity = clampf(float(makeup.get("blush_intensity", profile.blush_intensity)), 0.0, 1.0)
		profile.blush_style = clampi(int(makeup.get("blush_style", profile.blush_style)), 0, 3)
		profile.eyeshadow_color = Color.html(str(makeup.get("eyeshadow_color", profile.eyeshadow_color.to_html(true))))
		profile.eyeshadow_intensity = clampf(float(makeup.get("eyeshadow_intensity", profile.eyeshadow_intensity)), 0.0, 1.0)
		profile.lip_color = Color.html(str(makeup.get("lip_color", profile.lip_color.to_html(true))))
		profile.lip_intensity = clampf(float(makeup.get("lip_intensity", profile.lip_intensity)), 0.0, 1.0)
		profile.lip_gloss = clampf(float(makeup.get("lip_gloss", profile.lip_gloss)), 0.0, 1.0)
		profile.freckle_color = Color.html(str(makeup.get("freckle_color", profile.freckle_color.to_html(true))))
		profile.freckle_density = clampf(float(makeup.get("freckle_density", profile.freckle_density)), 0.0, 1.0)
		profile.freckle_size = clampf(float(makeup.get("freckle_size", profile.freckle_size)), 0.6, 1.4)
		profile.freckle_pattern = clampi(int(makeup.get("freckle_pattern", profile.freckle_pattern)), 0, 3)
		profile.mole_selector = clampi(int(makeup.get("mole_selector", profile.mole_selector)), 0, 5)

	var under: Variant = data.get("undergarments", {})
	if under is Dictionary:
		profile.under_top_style = clampi(int(under.get("top_style", profile.under_top_style)), -1, 8)
		profile.under_bottom_style = clampi(int(under.get("bottom_style", profile.under_bottom_style)), -1, 8)
		profile.under_top_primary = Color.html(str(under.get("top_primary", profile.under_top_primary.to_html(true))))
		profile.under_top_trim = Color.html(str(under.get("top_trim", profile.under_top_trim.to_html(true))))
		profile.under_bottom_primary = Color.html(str(under.get("bottom_primary", profile.under_bottom_primary.to_html(true))))
		profile.under_bottom_trim = Color.html(str(under.get("bottom_trim", profile.under_bottom_trim.to_html(true))))
		profile.match_bottom_to_top = bool(under.get("match_bottom_to_top", profile.match_bottom_to_top))

	var slots: Variant = data.get("slots", {})
	if slots is Dictionary:
		profile.hair_scalp_id = StringName(str(slots.get("hair_scalp_id", String(profile.hair_scalp_id))))
		profile.hair_bangs_id = StringName(str(slots.get("hair_bangs_id", String(profile.hair_bangs_id))))
		profile.hair_back_id = StringName(str(slots.get("hair_back_id", String(profile.hair_back_id))))
		profile.hair_back_length = clampf(float(slots.get("hair_back_length", profile.hair_back_length)), 0.45, 1.55)
		profile.hair_bangs_length = clampf(float(slots.get("hair_bangs_length", profile.hair_bangs_length)), 0.70, 1.32)
		profile.outfit_id = StringName(str(slots.get("outfit_id", String(profile.outfit_id))))
		profile.headpiece_id = StringName(str(slots.get("headpiece_id", String(profile.headpiece_id))))
		profile.weapon_id = StringName(str(slots.get("weapon_id", String(profile.weapon_id))))
		profile.mount_id = StringName(str(slots.get("mount_id", String(profile.mount_id))))

	var raw_palette: Variant = data.get("outfit_palette", [])
	if raw_palette is Array and raw_palette.size() >= 3:
		var parsed: PackedColorArray = PackedColorArray()
		for i: int in range(3):
			parsed.append(Color.html(str(raw_palette[i])))
		profile.outfit_palette = parsed

	var raw_wardrobe: Variant = data.get("equipped_wardrobe", {})
	if raw_wardrobe is Dictionary:
		for sk: String in GarmentData.SLOT_KEYS:
			if (raw_wardrobe as Dictionary).has(sk):
				profile.equipped_wardrobe[sk] = StringName(str((raw_wardrobe as Dictionary)[sk]))

	var raw_wpal: Variant = data.get("wardrobe_palettes", {})
	if raw_wpal is Dictionary:
		for pk: Variant in (raw_wpal as Dictionary).keys():
			var cols: Variant = (raw_wpal as Dictionary)[pk]
			if cols is Array and (cols as Array).size() >= 3:
				profile.wardrobe_palettes[String(pk)] = PackedColorArray([
					Color.html(str((cols as Array)[0])),
					Color.html(str((cols as Array)[1])),
					Color.html(str((cols as Array)[2])),
				])

	var raw_ipal: Variant = data.get("wardrobe_item_palettes", {})
	if raw_ipal is Dictionary:
		for ik: Variant in (raw_ipal as Dictionary).keys():
			var icols: Variant = (raw_ipal as Dictionary)[ik]
			if icols is Array and (icols as Array).size() >= 3:
				profile.wardrobe_item_palettes[String(ik)] = PackedColorArray([
					Color.html(str((icols as Array)[0])),
					Color.html(str((icols as Array)[1])),
					Color.html(str((icols as Array)[2])),
				])

	var raw_istyles: Variant = data.get("wardrobe_item_styles", {})
	if raw_istyles is Dictionary:
		for isk: Variant in (raw_istyles as Dictionary).keys():
			var sval: Variant = (raw_istyles as Dictionary)[isk]
			if sval is Dictionary:
				profile.set_item_style(StringName(str(isk)), sval as Dictionary)

	# Migrate legacy v4 slot palettes into per-piece wardrobe_item_palettes for currently equipped items
	for sk: String in GarmentData.SLOT_KEYS:
		var eq_id: StringName = profile.get_equipped_item(sk)
		var eq_s: String = String(eq_id)
		if not eq_s.is_empty() and eq_id != &"none" and not profile.wardrobe_item_palettes.has(eq_s) and profile.wardrobe_palettes.has(sk):
			var sp: Variant = profile.wardrobe_palettes[sk]
			if sp is PackedColorArray and (sp as PackedColorArray).size() >= 3:
				profile.wardrobe_item_palettes[eq_s] = (sp as PackedColorArray).duplicate()

	var raw_acc: Variant = data.get("accessory_placement", {})
	if raw_acc is Dictionary:
		var acc_d: Dictionary = raw_acc as Dictionary
		profile.eyewear_perched = bool(acc_d.get("eyewear_perched", false))
		profile.earring_side = clampi(int(acc_d.get("earring_side", 0)), 0, 2)
		profile.bracelet_side = clampi(int(acc_d.get("bracelet_side", 0)), 0, 2)
		profile.ring_hand = clampi(int(acc_d.get("ring_hand", 0)), 0, 2)
		profile.crown_tilt_deg = clampf(float(acc_d.get("crown_tilt_deg", 0.0)), -25.0, 25.0)
		profile.crown_height_offset = clampf(float(acc_d.get("crown_height_offset", 0.0)), -0.04, 0.04)

	profile.ensure_canonical_morphs()
	profile.ensure_wardrobe_slots()
	return profile
