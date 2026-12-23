@tool
class_name HairPhysicsConfig
extends Resource

## First-class Editor-tunable Option H2 + H3 Hybrid Anime Hair Physics Configuration.
## Organizes all 5 Physical Hair Classes (Alt 5 Per-Archetype Adaptive Mapping across
## all 14 hairstyles) into Inspector @export_group blocks with live emit_changed()
## hot-reload and runtime user:// override persistence.

const DEFAULT_TRES_PATH: String = "res://data/physics/hair_physics_config.tres"
const USER_OVERRIDE_JSON: String = "user://hair_physics_overrides.json"

enum HairPhysicsClass {
	SILKY_CURTAIN = 0,
	TIED_STREAMERS = 1,
	WOVEN_PLAITS = 2,
	SPIKES_AND_SHAG = 3,
	PUFFS_AND_TASSELS = 4,
}

const CLASS_DISPLAY_NAMES: PackedStringArray = [
	"Silky Curtain",
	"Tied Streamers",
	"Woven Plaits",
	"Spikes & Shag",
	"Puffs & Tassels",
]

const CLASS_PREFIXES: PackedStringArray = [
	"silky",
	"streamers",
	"plaits",
	"spikes",
	"puffs",
]

const PARAM_KEYS: PackedStringArray = [
	"k_root",
	"drag_coeff",
	"lift_coeff",
	"grav_scale",
	"damping",
	"wave_amp",
	"wave_k",
	"wave_omega",
	"bang_part_gain",
	"bang_max_up_deg",
	"cone_limit_deg",
	"jump_zero_g_scale",
	"jump_halo_float",
	"jump_air_mult",
	"gpu_wave_amp",
	"gpu_wave_k",
	"gpu_wave_omega",
]

# =============================================================================
# 1. Silky Curtain (0) — straight, wavy, side_undercut (Alt 1/2 silky S-wave)
# =============================================================================
@export_group("1. Silky Curtain")
@export_range(8.0, 140.0, 1.0) var silky_k_root: float = 30.0:
	set(v): silky_k_root = v; emit_changed()
@export_range(0.2, 3.0, 0.02) var silky_drag_coeff: float = 1.52:
	set(v): silky_drag_coeff = v; emit_changed()
@export_range(0.0, 2.0, 0.02) var silky_lift_coeff: float = 0.56:
	set(v): silky_lift_coeff = v; emit_changed()
@export_range(0.2, 2.0, 0.02) var silky_grav_scale: float = 0.84:
	set(v): silky_grav_scale = v; emit_changed()
@export_range(0.01, 0.15, 0.002) var silky_damping: float = 0.050:
	set(v): silky_damping = v; emit_changed()
@export_range(0.0, 0.40, 0.005) var silky_wave_amp: float = 0.105:
	set(v): silky_wave_amp = v; emit_changed()
@export_range(2.0, 20.0, 0.2) var silky_wave_k: float = 7.4:
	set(v): silky_wave_k = v; emit_changed()
@export_range(4.0, 28.0, 0.2) var silky_wave_omega: float = 11.2:
	set(v): silky_wave_omega = v; emit_changed()
@export_range(0.2, 2.5, 0.02) var silky_bang_part_gain: float = 1.15:
	set(v): silky_bang_part_gain = v; emit_changed()
@export_range(10.0, 40.0, 0.5) var silky_bang_max_up_deg: float = 22.0:
	set(v): silky_bang_max_up_deg = v; emit_changed()
@export_range(15.0, 90.0, 1.0) var silky_cone_limit_deg: float = 74.0:
	set(v): silky_cone_limit_deg = v; emit_changed()
@export_range(0.0, 1.0, 0.02) var silky_jump_zero_g_scale: float = 0.18:
	set(v): silky_jump_zero_g_scale = v; emit_changed()
@export_range(0.0, 8.0, 0.1) var silky_jump_halo_float: float = 3.8:
	set(v): silky_jump_halo_float = v; emit_changed()
@export_range(0.5, 2.5, 0.05) var silky_jump_air_mult: float = 1.45:
	set(v): silky_jump_air_mult = v; emit_changed()
@export_range(0.0, 0.030, 0.0005) var silky_gpu_wave_amp: float = 0.0095:
	set(v): silky_gpu_wave_amp = v; emit_changed()
@export_range(2.0, 20.0, 0.2) var silky_gpu_wave_k: float = 8.0:
	set(v): silky_gpu_wave_k = v; emit_changed()
@export_range(4.0, 28.0, 0.2) var silky_gpu_wave_omega: float = 11.2:
	set(v): silky_gpu_wave_omega = v; emit_changed()

# =============================================================================
# 2. Tied Streamers (1) — twin_tails, high_plume_tail (Alt 2/3 energetic whip)
# =============================================================================
@export_group("2. Tied Streamers")
@export_range(8.0, 140.0, 1.0) var streamers_k_root: float = 26.0:
	set(v): streamers_k_root = v; emit_changed()
@export_range(0.2, 3.0, 0.02) var streamers_drag_coeff: float = 1.72:
	set(v): streamers_drag_coeff = v; emit_changed()
@export_range(0.0, 2.0, 0.02) var streamers_lift_coeff: float = 0.62:
	set(v): streamers_lift_coeff = v; emit_changed()
@export_range(0.2, 2.0, 0.02) var streamers_grav_scale: float = 0.78:
	set(v): streamers_grav_scale = v; emit_changed()
@export_range(0.01, 0.15, 0.002) var streamers_damping: float = 0.036:
	set(v): streamers_damping = v; emit_changed()
@export_range(0.0, 0.40, 0.005) var streamers_wave_amp: float = 0.195:
	set(v): streamers_wave_amp = v; emit_changed()
@export_range(2.0, 20.0, 0.2) var streamers_wave_k: float = 12.2:
	set(v): streamers_wave_k = v; emit_changed()
@export_range(4.0, 28.0, 0.2) var streamers_wave_omega: float = 16.5:
	set(v): streamers_wave_omega = v; emit_changed()
@export_range(0.2, 2.5, 0.02) var streamers_bang_part_gain: float = 1.18:
	set(v): streamers_bang_part_gain = v; emit_changed()
@export_range(10.0, 40.0, 0.5) var streamers_bang_max_up_deg: float = 22.0:
	set(v): streamers_bang_max_up_deg = v; emit_changed()
@export_range(15.0, 90.0, 1.0) var streamers_cone_limit_deg: float = 78.0:
	set(v): streamers_cone_limit_deg = v; emit_changed()
@export_range(0.0, 1.0, 0.02) var streamers_jump_zero_g_scale: float = 0.14:
	set(v): streamers_jump_zero_g_scale = v; emit_changed()
@export_range(0.0, 8.0, 0.1) var streamers_jump_halo_float: float = 4.2:
	set(v): streamers_jump_halo_float = v; emit_changed()
@export_range(0.5, 2.5, 0.05) var streamers_jump_air_mult: float = 1.55:
	set(v): streamers_jump_air_mult = v; emit_changed()
@export_range(0.0, 0.030, 0.0005) var streamers_gpu_wave_amp: float = 0.0165:
	set(v): streamers_gpu_wave_amp = v; emit_changed()
@export_range(2.0, 20.0, 0.2) var streamers_gpu_wave_k: float = 12.4:
	set(v): streamers_gpu_wave_k = v; emit_changed()
@export_range(4.0, 28.0, 0.2) var streamers_gpu_wave_omega: float = 16.5:
	set(v): streamers_gpu_wave_omega = v; emit_changed()

# =============================================================================
# 3. Woven Plaits (2) — royal_braids, ringlets (Alt 4 plush weighted mass)
# =============================================================================
@export_group("3. Woven Plaits")
@export_range(8.0, 140.0, 1.0) var plaits_k_root: float = 62.0:
	set(v): plaits_k_root = v; emit_changed()
@export_range(0.2, 3.0, 0.02) var plaits_drag_coeff: float = 0.82:
	set(v): plaits_drag_coeff = v; emit_changed()
@export_range(0.0, 2.0, 0.02) var plaits_lift_coeff: float = 0.16:
	set(v): plaits_lift_coeff = v; emit_changed()
@export_range(0.2, 2.0, 0.02) var plaits_grav_scale: float = 1.32:
	set(v): plaits_grav_scale = v; emit_changed()
@export_range(0.01, 0.15, 0.002) var plaits_damping: float = 0.076:
	set(v): plaits_damping = v; emit_changed()
@export_range(0.0, 0.40, 0.005) var plaits_wave_amp: float = 0.054:
	set(v): plaits_wave_amp = v; emit_changed()
@export_range(2.0, 20.0, 0.2) var plaits_wave_k: float = 5.4:
	set(v): plaits_wave_k = v; emit_changed()
@export_range(4.0, 28.0, 0.2) var plaits_wave_omega: float = 7.6:
	set(v): plaits_wave_omega = v; emit_changed()
@export_range(0.2, 2.5, 0.02) var plaits_bang_part_gain: float = 0.80:
	set(v): plaits_bang_part_gain = v; emit_changed()
@export_range(10.0, 40.0, 0.5) var plaits_bang_max_up_deg: float = 18.0:
	set(v): plaits_bang_max_up_deg = v; emit_changed()
@export_range(15.0, 90.0, 1.0) var plaits_cone_limit_deg: float = 50.0:
	set(v): plaits_cone_limit_deg = v; emit_changed()
@export_range(0.0, 1.0, 0.02) var plaits_jump_zero_g_scale: float = 0.46:
	set(v): plaits_jump_zero_g_scale = v; emit_changed()
@export_range(0.0, 8.0, 0.1) var plaits_jump_halo_float: float = 2.4:
	set(v): plaits_jump_halo_float = v; emit_changed()
@export_range(0.5, 2.5, 0.05) var plaits_jump_air_mult: float = 1.15:
	set(v): plaits_jump_air_mult = v; emit_changed()
@export_range(0.0, 0.030, 0.0005) var plaits_gpu_wave_amp: float = 0.0045:
	set(v): plaits_gpu_wave_amp = v; emit_changed()
@export_range(2.0, 20.0, 0.2) var plaits_gpu_wave_k: float = 5.8:
	set(v): plaits_gpu_wave_k = v; emit_changed()
@export_range(4.0, 28.0, 0.2) var plaits_gpu_wave_omega: float = 7.8:
	set(v): plaits_gpu_wave_omega = v; emit_changed()

# =============================================================================
# 4. Spikes & Shag (3) — wild_spikes, valkyrie_crest, wolf_shag, clean_shaved
# =============================================================================
@export_group("4. Spikes & Shag")
@export_range(8.0, 140.0, 1.0) var spikes_k_root: float = 96.0:
	set(v): spikes_k_root = v; emit_changed()
@export_range(0.2, 3.0, 0.02) var spikes_drag_coeff: float = 0.86:
	set(v): spikes_drag_coeff = v; emit_changed()
@export_range(0.0, 2.0, 0.02) var spikes_lift_coeff: float = 0.22:
	set(v): spikes_lift_coeff = v; emit_changed()
@export_range(0.2, 2.0, 0.02) var spikes_grav_scale: float = 0.88:
	set(v): spikes_grav_scale = v; emit_changed()
@export_range(0.01, 0.15, 0.002) var spikes_damping: float = 0.046:
	set(v): spikes_damping = v; emit_changed()
@export_range(0.0, 0.40, 0.005) var spikes_wave_amp: float = 0.095:
	set(v): spikes_wave_amp = v; emit_changed()
@export_range(2.0, 20.0, 0.2) var spikes_wave_k: float = 15.0:
	set(v): spikes_wave_k = v; emit_changed()
@export_range(4.0, 28.0, 0.2) var spikes_wave_omega: float = 21.5:
	set(v): spikes_wave_omega = v; emit_changed()
@export_range(0.2, 2.5, 0.02) var spikes_bang_part_gain: float = 0.92:
	set(v): spikes_bang_part_gain = v; emit_changed()
@export_range(10.0, 40.0, 0.5) var spikes_bang_max_up_deg: float = 19.0:
	set(v): spikes_bang_max_up_deg = v; emit_changed()
@export_range(15.0, 90.0, 1.0) var spikes_cone_limit_deg: float = 32.0:
	set(v): spikes_cone_limit_deg = v; emit_changed()
@export_range(0.0, 1.0, 0.02) var spikes_jump_zero_g_scale: float = 0.32:
	set(v): spikes_jump_zero_g_scale = v; emit_changed()
@export_range(0.0, 8.0, 0.1) var spikes_jump_halo_float: float = 2.8:
	set(v): spikes_jump_halo_float = v; emit_changed()
@export_range(0.5, 2.5, 0.05) var spikes_jump_air_mult: float = 1.25:
	set(v): spikes_jump_air_mult = v; emit_changed()
@export_range(0.0, 0.030, 0.0005) var spikes_gpu_wave_amp: float = 0.0082:
	set(v): spikes_gpu_wave_amp = v; emit_changed()
@export_range(2.0, 20.0, 0.2) var spikes_gpu_wave_k: float = 15.2:
	set(v): spikes_gpu_wave_k = v; emit_changed()
@export_range(4.0, 28.0, 0.2) var spikes_gpu_wave_omega: float = 21.0:
	set(v): spikes_gpu_wave_omega = v; emit_changed()

# =============================================================================
# 5. Puffs & Tassels (4) — afro_puffs, odango_undercut, buzz_cut
# =============================================================================
@export_group("5. Puffs & Tassels")
@export_range(8.0, 140.0, 1.0) var puffs_k_root: float = 82.0:
	set(v): puffs_k_root = v; emit_changed()
@export_range(0.2, 3.0, 0.02) var puffs_drag_coeff: float = 1.05:
	set(v): puffs_drag_coeff = v; emit_changed()
@export_range(0.0, 2.0, 0.02) var puffs_lift_coeff: float = 0.30:
	set(v): puffs_lift_coeff = v; emit_changed()
@export_range(0.2, 2.0, 0.02) var puffs_grav_scale: float = 0.82:
	set(v): puffs_grav_scale = v; emit_changed()
@export_range(0.01, 0.15, 0.002) var puffs_damping: float = 0.052:
	set(v): puffs_damping = v; emit_changed()
@export_range(0.0, 0.40, 0.005) var puffs_wave_amp: float = 0.115:
	set(v): puffs_wave_amp = v; emit_changed()
@export_range(2.0, 20.0, 0.2) var puffs_wave_k: float = 11.5:
	set(v): puffs_wave_k = v; emit_changed()
@export_range(4.0, 28.0, 0.2) var puffs_wave_omega: float = 16.0:
	set(v): puffs_wave_omega = v; emit_changed()
@export_range(0.2, 2.5, 0.02) var puffs_bang_part_gain: float = 0.90:
	set(v): puffs_bang_part_gain = v; emit_changed()
@export_range(10.0, 40.0, 0.5) var puffs_bang_max_up_deg: float = 18.0:
	set(v): puffs_bang_max_up_deg = v; emit_changed()
@export_range(15.0, 90.0, 1.0) var puffs_cone_limit_deg: float = 28.0:
	set(v): puffs_cone_limit_deg = v; emit_changed()
@export_range(0.0, 1.0, 0.02) var puffs_jump_zero_g_scale: float = 0.26:
	set(v): puffs_jump_zero_g_scale = v; emit_changed()
@export_range(0.0, 8.0, 0.1) var puffs_jump_halo_float: float = 2.8:
	set(v): puffs_jump_halo_float = v; emit_changed()
@export_range(0.5, 2.5, 0.05) var puffs_jump_air_mult: float = 1.30:
	set(v): puffs_jump_air_mult = v; emit_changed()
@export_range(0.0, 0.030, 0.0005) var puffs_gpu_wave_amp: float = 0.0090:
	set(v): puffs_gpu_wave_amp = v; emit_changed()
@export_range(2.0, 20.0, 0.2) var puffs_gpu_wave_k: float = 11.8:
	set(v): puffs_gpu_wave_k = v; emit_changed()
@export_range(4.0, 28.0, 0.2) var puffs_gpu_wave_omega: float = 16.0:
	set(v): puffs_gpu_wave_omega = v; emit_changed()


static func classify_module_id(mod_id: StringName) -> int:
	var s: String = String(mod_id).to_lower()
	if s.contains("twin_tails") or s.contains("high_plume_tail"):
		return HairPhysicsClass.TIED_STREAMERS
	if s.contains("royal_braids") or s.contains("ringlets"):
		return HairPhysicsClass.WOVEN_PLAITS
	if s.contains("wild_spikes") or s.contains("valkyrie_crest") or s.contains("wolf_shag") or s.contains("clean_shaved"):
		return HairPhysicsClass.SPIKES_AND_SHAG
	if s.contains("afro_puffs") or s.contains("odango_undercut") or s.contains("buzz_cut"):
		return HairPhysicsClass.PUFFS_AND_TASSELS
	return HairPhysicsClass.SILKY_CURTAIN


func get_class_params(class_idx: int) -> Dictionary:
	var ci: int = clampi(class_idx, 0, CLASS_PREFIXES.size() - 1)
	var pref: String = CLASS_PREFIXES[ci]
	var out: Dictionary = {}
	for k: String in PARAM_KEYS:
		out[k] = float(get(pref + "_" + k))
	return out


func set_class_param(class_idx: int, key: String, val: float) -> void:
	var ci: int = clampi(class_idx, 0, CLASS_PREFIXES.size() - 1)
	var prop: String = CLASS_PREFIXES[ci] + "_" + key
	if get(prop) != null:
		set(prop, val)


func reset_class_to_defaults(class_idx: int) -> void:
	var ci: int = clampi(class_idx, 0, CLASS_PREFIXES.size() - 1)
	var fresh: HairPhysicsConfig = HairPhysicsConfig.new()
	var pref: String = CLASS_PREFIXES[ci]
	for k: String in PARAM_KEYS:
		set(pref + "_" + k, float(fresh.get(pref + "_" + k)))
	emit_changed()


func to_dict() -> Dictionary:
	var classes_d: Dictionary = {}
	for ci: int in range(CLASS_PREFIXES.size()):
		classes_d[CLASS_PREFIXES[ci]] = get_class_params(ci)
	return {"version": 1, "classes": classes_d}


func apply_dict(data: Dictionary) -> void:
	if not data.has("classes") or not (data["classes"] is Dictionary):
		return
	var classes_d: Dictionary = data["classes"] as Dictionary
	for ci: int in range(CLASS_PREFIXES.size()):
		var pref: String = CLASS_PREFIXES[ci]
		if not classes_d.has(pref) or not (classes_d[pref] is Dictionary):
			continue
		var cp: Dictionary = classes_d[pref] as Dictionary
		for k: String in PARAM_KEYS:
			if cp.has(k):
				set(pref + "_" + k, float(cp[k]))
	emit_changed()


func save_overrides() -> Error:
	var err_json: Error = OK
	var f: FileAccess = FileAccess.open(USER_OVERRIDE_JSON, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(to_dict(), "\t"))
		f.close()
	else:
		err_json = FileAccess.get_open_error()

	if OS.has_feature("editor"):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data/physics"))
		var err_tres: Error = ResourceSaver.save(self, DEFAULT_TRES_PATH)
		if err_tres != OK:
			return err_tres
	return err_json


static func load_active_config() -> HairPhysicsConfig:
	var cfg: HairPhysicsConfig = null
	if ResourceLoader.exists(DEFAULT_TRES_PATH):
		var loaded: Resource = ResourceLoader.load(DEFAULT_TRES_PATH)
		if loaded is HairPhysicsConfig:
			cfg = (loaded as HairPhysicsConfig).duplicate() as HairPhysicsConfig
	if cfg == null:
		cfg = HairPhysicsConfig.new()
	if FileAccess.file_exists(USER_OVERRIDE_JSON):
		var f: FileAccess = FileAccess.open(USER_OVERRIDE_JSON, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				cfg.apply_dict(parsed as Dictionary)
	return cfg
