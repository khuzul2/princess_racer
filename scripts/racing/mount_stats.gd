class_name MountStats
extends RefCounted

## Static, cached loader for per-mount stats (res://data/mounts/mount_stats.json).

const STATS_PATH: String = "res://data/mounts/mount_stats.json"
const GROUND_GRAVITY_MPS2: float = 19.5
const PHYSICS_STEP_SEC: float = 1.0 / 60.0

static var _cache: Dictionary = {}
static var _bump_rules: Dictionary = {}
static var _loaded: bool = false


static func reload(path: String = STATS_PATH) -> void:
	_cache.clear()
	_bump_rules.clear()
	_loaded = true
	if path.is_empty() or not FileAccess.file_exists(path):
		return
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	var root: Dictionary = parsed as Dictionary
	for k: Variant in root.keys():
		var ks: String = String(k)
		var val: Variant = root[k]
		if not (val is Dictionary):
			continue
		var d: Dictionary = (val as Dictionary).duplicate(true)
		if ks == "bump_rules":
			_bump_rules = d
		elif d.has("domain"):
			_cache[ks] = d


static func _ensure_loaded() -> void:
	if not _loaded:
		reload()


static func has_mount(mount_id: StringName) -> bool:
	_ensure_loaded()
	return _cache.has(String(mount_id))


static func get_stats(mount_id: StringName) -> Dictionary:
	_ensure_loaded()
	var key: String = String(mount_id)
	if _cache.has(key):
		return (_cache[key] as Dictionary).duplicate()
	return {}


static func get_float(mount_id: StringName, stat_key: String, fallback: float) -> float:
	_ensure_loaded()
	var key: String = String(mount_id)
	if not _cache.has(key):
		return fallback
	var entry: Dictionary = _cache[key] as Dictionary
	var raw: Variant = entry.get(stat_key, null)
	if raw is float or raw is int:
		return float(raw)
	return fallback


static func is_flying(mount_id: StringName) -> bool:
	_ensure_loaded()
	var key: String = String(mount_id)
	if not _cache.has(key):
		return false
	var entry: Dictionary = _cache[key] as Dictionary
	return String(entry.get("domain", "")) == "flying" or entry.has("cruise_mps")


static func get_bump_rules() -> Dictionary:
	_ensure_loaded()
	return _bump_rules.duplicate()


static func jump_impulse_for_height(jump_m: float) -> float:
	if jump_m <= 0.0:
		return 0.0
	# Account for 60 Hz semi-implicit Euler (gravity applied before move_and_slide):
	# discrete apex is v0^2 / (2g) - v0 * dt / 2 = jump_m.
	var half_g_dt: float = 0.5 * GROUND_GRAVITY_MPS2 * PHYSICS_STEP_SEC
	return half_g_dt + sqrt(half_g_dt * half_g_dt + 2.0 * GROUND_GRAVITY_MPS2 * jump_m)
