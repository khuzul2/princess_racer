class_name MountsProfile
extends Resource

const COLOR_KEYS: PackedStringArray = [
	"body_primary",
	"body_secondary",
	"body_trim",
	"muzzle_color",
	"paw_tips_color",
	"fur_collar_color",
	"pattern_color",
	"mane_root",
	"mane_tip",
	"wing_primary",
	"wing_secondary",
	"wing_tips",
	"eye_top",
	"eye_bottom",
	"accent_primary",
	"accent_secondary",
	"tack_primary",
	"tack_secondary",
	"tack_trim",
]

const FALLBACK_CONFIG: Dictionary = {
	"body_primary": Color(0.88, 0.80, 0.72, 1.0),
	"body_secondary": Color(0.96, 0.93, 0.88, 1.0),
	"body_trim": Color(0.76, 0.62, 0.48, 1.0),
	"muzzle_color": Color(0.94, 0.88, 0.82, 1.0),
	"paw_tips_color": Color(0.28, 0.20, 0.18, 1.0),
	"fur_collar_color": Color(0.96, 0.92, 0.86, 1.0),
	"surface_texture": 1,
	"wing_surface_texture": -1,
	"texture_relief": 0.68,
	"pattern_style": 0,
	"pattern_color": Color(0.98, 0.96, 0.92, 1.0),
	"pattern_intensity": 0.0,
	"pattern_scale": 1.0,
	"wing_pattern_enabled": true,
	"stocking_height": 0.35,
	"mane_root": Color(0.28, 0.16, 0.12, 1.0),
	"mane_tip": Color(0.68, 0.44, 0.24, 1.0),
	"wing_primary": Color(0.96, 0.94, 0.92, 1.0),
	"wing_secondary": Color(0.86, 0.88, 0.96, 1.0),
	"wing_tips": Color(0.92, 0.78, 0.42, 1.0),
	"eye_top": Color(0.18, 0.28, 0.56, 1.0),
	"eye_bottom": Color(0.45, 0.76, 0.98, 1.0),
	"iris_style": 0,
	"accent_primary": Color(0.22, 0.18, 0.17, 1.0),
	"accent_secondary": Color(0.95, 0.84, 0.50, 1.0),
	"show_tack": true,
	"tack_primary": Color(0.56, 0.13, 0.23, 1.0),
	"tack_secondary": Color(0.22, 0.13, 0.21, 1.0),
	"tack_trim": Color(0.92, 0.78, 0.42, 1.0),
}

@export var equipped_ground_mount_id: StringName = &"mount_horse"
@export var equipped_flying_mount_id: StringName = &"mount_pegasus"
@export var per_mount_configs: Dictionary = {}
@export var unlocked_flying_mount_ids: Array[StringName] = [
	&"mount_pegasus",
	&"mount_griffin",
	&"mount_wyvern",
	&"mount_alicorn",
	&"mount_dragon",
]


func get_mount_config(id: StringName, defaults: Dictionary = {}) -> Dictionary:
	var result: Dictionary = _normalize_config(FALLBACK_CONFIG)
	if not defaults.is_empty():
		var norm_defaults: Dictionary = _normalize_config(defaults)
		for k: Variant in norm_defaults.keys():
			result[String(k)] = norm_defaults[k]
	var key_str: String = String(id)
	var stored: Variant = per_mount_configs.get(key_str, per_mount_configs.get(id, null))
	# "palette" rises when a mount gets a new model: colours saved for the old one don't suit its paint.
	if stored is Dictionary and int((stored as Dictionary).get("palette", 1)) >= int(result.get("palette", 1)):
		var norm_stored: Dictionary = _normalize_config(stored as Dictionary)
		for k: Variant in norm_stored.keys():
			result[String(k)] = norm_stored[k]
	return result


func set_mount_config(id: StringName, cfg: Dictionary) -> void:
	if id.is_empty():
		return
	per_mount_configs[String(id)] = _normalize_config(cfg)


func reset_mount_config(id: StringName, defaults: Dictionary = {}) -> Dictionary:
	var key_str: String = String(id)
	per_mount_configs.erase(key_str)
	per_mount_configs.erase(id)
	return get_mount_config(id, defaults)


func to_dict() -> Dictionary:
	var serialized_mounts: Dictionary = {}
	for k: Variant in per_mount_configs.keys():
		var raw_cfg: Variant = per_mount_configs[k]
		if raw_cfg is Dictionary:
			serialized_mounts[String(k)] = _serialize_config(raw_cfg as Dictionary)

	var unlocked_list: Array[String] = []
	for u_id: StringName in unlocked_flying_mount_ids:
		unlocked_list.append(String(u_id))

	return {
		"version": 1,
		"equipped_ground_mount_id": String(equipped_ground_mount_id),
		"equipped_flying_mount_id": String(equipped_flying_mount_id),
		"unlocked_flying_mount_ids": unlocked_list,
		"per_mount_configs": serialized_mounts,
	}


static func from_dict(d: Dictionary) -> MountsProfile:
	var prof: MountsProfile = MountsProfile.new()
	if d.is_empty():
		return prof

	var g_id: String = String(d.get("equipped_ground_mount_id", "mount_horse"))
	if not g_id.is_empty():
		prof.equipped_ground_mount_id = StringName(g_id)
	var f_id: String = String(d.get("equipped_flying_mount_id", "mount_pegasus"))
	if not f_id.is_empty():
		prof.equipped_flying_mount_id = StringName(f_id)

	var raw_unlocked: Variant = d.get("unlocked_flying_mount_ids", null)
	if raw_unlocked is Array:
		var parsed_unlocked: Array[StringName] = []
		for item: Variant in (raw_unlocked as Array):
			var s: String = String(item)
			if not s.is_empty():
				parsed_unlocked.append(StringName(s))
		prof.unlocked_flying_mount_ids = parsed_unlocked

	var raw_configs: Variant = d.get("per_mount_configs", {})
	if raw_configs is Dictionary:
		var cfg_dict: Dictionary = raw_configs as Dictionary
		for k: Variant in cfg_dict.keys():
			var v: Variant = cfg_dict[k]
			if v is Dictionary:
				prof.per_mount_configs[String(k)] = _normalize_config(v as Dictionary)

	return prof


static func _serialize_config(cfg: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k: Variant in cfg.keys():
		var ks: String = String(k)
		var v: Variant = cfg[k]
		if v is Color:
			out[ks] = "#" + (v as Color).to_html(true)
		elif v is bool:
			out[ks] = bool(v)
		elif v is int:
			out[ks] = int(v)
		elif v is float:
			out[ks] = float(v)
		else:
			out[ks] = v
	return out


static func _normalize_config(cfg: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k: Variant in cfg.keys():
		var ks: String = String(k)
		var v: Variant = cfg[k]
		if COLOR_KEYS.has(ks):
			if v is Color:
				out[ks] = v
			elif v is String:
				var fallback_col: Color = FALLBACK_CONFIG.get(ks, Color.WHITE) as Color
				out[ks] = Color.from_string(String(v), fallback_col)
			else:
				out[ks] = FALLBACK_CONFIG.get(ks, Color.WHITE)
		elif ks == "surface_texture":
			out[ks] = clampi(int(v), 0, 5)
		elif ks == "wing_surface_texture":
			out[ks] = clampi(int(v), -1, 5)
		elif ks == "texture_relief":
			out[ks] = clampf(float(v), 0.0, 1.0)
		elif ks == "pattern_style":
			out[ks] = clampi(int(v), 0, 9)
		elif ks == "iris_style":
			out[ks] = clampi(int(v), 0, 5)
		elif ks == "pattern_intensity":
			out[ks] = clampf(float(v), 0.0, 1.0)
		elif ks == "pattern_scale":
			out[ks] = clampf(float(v), 0.6, 1.6)
		elif ks == "wing_pattern_enabled":
			out[ks] = bool(v)
		elif ks == "stocking_height":
			out[ks] = clampf(float(v), 0.0, 1.0)
		elif ks == "show_tack":
			out[ks] = bool(v)
		else:
			out[ks] = v
	return out
