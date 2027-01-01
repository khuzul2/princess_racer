class_name Progression
extends RefCounted

const ECONOMY_PATH: String = "res://data/progression/economy.json"
const LEVEL_TIERS: Array[String] = [
	"base",
	"bronze",
	"silver",
	"gold",
	"platinum",
]

static var _economy_loaded: bool = false
static var _economy: Dictionary = {}
static var _princes_list: Array[Dictionary] = []
static var _princes_by_id: Dictionary = {}
static var _craft_ids: Array[String] = []
static var _collection_ids: Array[String] = []

var ribbons: int = 0
var princes: Dictionary = {}
var craft_levels: Dictionary = {}
var show_standard_locks: bool = false
var solo_race_best_time_sec: float = 0.0

var character_mode: String = CharacterRoster.MODE_FREE
var file_path: String = ""


func _init(p_mode: String = CharacterRoster.MODE_FREE, p_file_path: String = "") -> void:
	_ensure_economy_loaded()
	character_mode = CharacterRoster.MODE_STANDARD if p_mode.strip_edges().to_lower() == CharacterRoster.MODE_STANDARD else CharacterRoster.MODE_FREE
	file_path = p_file_path
	_reset_fields_to_zero()


static func reload_economy() -> void:
	_economy_loaded = false
	_ensure_economy_loaded()


static func _ensure_economy_loaded() -> void:
	if _economy_loaded:
		return
	_economy_loaded = true
	_economy.clear()
	_princes_list.clear()
	_princes_by_id.clear()
	_craft_ids.clear()
	_collection_ids.clear()

	if not FileAccess.file_exists(ECONOMY_PATH):
		push_warning("Progression: missing %s" % ECONOMY_PATH)
		return
	var text: String = FileAccess.get_file_as_string(ECONOMY_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_warning("Progression: invalid JSON in %s" % ECONOMY_PATH)
		return
	_economy = parsed as Dictionary

	var raw_princes: Variant = _economy.get("princes", [])
	if raw_princes is Array:
		for item: Variant in (raw_princes as Array):
			if not (item is Dictionary):
				continue
			var d: Dictionary = (item as Dictionary).duplicate(true)
			var pid: String = String(d.get("id", "")).strip_edges().to_lower()
			if pid.is_empty():
				continue
			d["id"] = pid
			d["has_levels"] = bool(d.get("has_levels", false))
			_princes_list.append(d)
			_princes_by_id[pid] = d
			if bool(d["has_levels"]):
				_craft_ids.append(pid)
			else:
				_collection_ids.append(pid)


static func get_economy() -> Dictionary:
	_ensure_economy_loaded()
	return _economy.duplicate(true)


static func get_all_princes() -> Array[Dictionary]:
	_ensure_economy_loaded()
	var out: Array[Dictionary] = []
	for d: Dictionary in _princes_list:
		out.append(d.duplicate(true))
	return out


static func get_craft_definitions() -> Array[Dictionary]:
	_ensure_economy_loaded()
	var out: Array[Dictionary] = []
	for d: Dictionary in _princes_list:
		if bool(d.get("has_levels", false)):
			out.append(d.duplicate(true))
	return out


static func get_collection_definitions() -> Array[Dictionary]:
	_ensure_economy_loaded()
	var out: Array[Dictionary] = []
	for d: Dictionary in _princes_list:
		if not bool(d.get("has_levels", false)):
			out.append(d.duplicate(true))
	return out


static func get_prince_definition(prince_id: String) -> Dictionary:
	_ensure_economy_loaded()
	var clean: String = prince_id.strip_edges().to_lower()
	if _princes_by_id.has(clean):
		return (_princes_by_id[clean] as Dictionary).duplicate(true)
	return {}


static func is_valid_prince(prince_id: String) -> bool:
	_ensure_economy_loaded()
	return _princes_by_id.has(prince_id.strip_edges().to_lower())


static func is_level_craft(craft_id: String) -> bool:
	_ensure_economy_loaded()
	return _craft_ids.has(craft_id.strip_edges().to_lower())


static func get_max_craft_level() -> int:
	_ensure_economy_loaded()
	return maxi(1, int(_economy.get("max_craft_level", 4)))


static func get_prince_award_place() -> int:
	_ensure_economy_loaded()
	return maxi(1, int(_economy.get("prince_award_place", 1)))


## A solo race has no rivals, so it pays its own amount instead of the place table.
static func get_solo_race_ribbons() -> int:
	_ensure_economy_loaded()
	return maxi(1, int(_economy.get("solo_race_ribbons", 60)))


static func get_solo_race_place() -> int:
	_ensure_economy_loaded()
	return maxi(1, int(_economy.get("solo_race_place", 1)))


static func get_tailor_race_config() -> Dictionary:
	_ensure_economy_loaded()
	var raw: Variant = _economy.get("tailor_race", {})
	if raw is Dictionary:
		return (raw as Dictionary).duplicate(true)
	return {}


static func get_extra_prince_bonus_ribbons() -> int:
	_ensure_economy_loaded()
	return maxi(0, int(_economy.get("extra_prince_bonus_ribbons", 100)))


static func get_ribbons_for_place(place: int) -> int:
	_ensure_economy_loaded()
	var table: Variant = _economy.get("ribbons_per_place", {})
	if table is Dictionary:
		var key: String = str(place)
		if (table as Dictionary).has(key):
			return maxi(0, int((table as Dictionary)[key]))
	return 0


static func tier_for_level(level: int) -> String:
	var idx: int = clampi(level, 0, LEVEL_TIERS.size() - 1)
	return LEVEL_TIERS[idx]


static func get_level_cost(target_level: int) -> int:
	_ensure_economy_loaded()
	if target_level < 1 or target_level > get_max_craft_level():
		return 0
	var tier_key: String = tier_for_level(target_level)
	var costs: Variant = _economy.get("level_costs", {})
	if costs is Dictionary and (costs as Dictionary).has(tier_key):
		return maxi(0, int((costs as Dictionary)[tier_key]))
	return 0


func _reset_fields_to_zero() -> void:
	_ensure_economy_loaded()
	ribbons = 0
	princes.clear()
	craft_levels.clear()
	for d: Dictionary in _princes_list:
		var pid: String = String(d["id"])
		princes[pid] = 0
		if bool(d.get("has_levels", false)):
			craft_levels[pid] = 0
	show_standard_locks = false
	solo_race_best_time_sec = 0.0


func record_solo_race_time(time_sec: float) -> bool:
	if time_sec <= 0.0 or is_nan(time_sec) or is_inf(time_sec):
		return false
	if solo_race_best_time_sec <= 0.0 or time_sec < solo_race_best_time_sec:
		solo_race_best_time_sec = time_sec
		return true
	return false


func is_standard_mode() -> bool:
	return character_mode == CharacterRoster.MODE_STANDARD


func get_prince_count(prince_id: String) -> int:
	var clean: String = prince_id.strip_edges().to_lower()
	return maxi(0, int(princes.get(clean, 0)))


func get_craft_level(craft_id: String) -> int:
	var clean: String = craft_id.strip_edges().to_lower()
	return clampi(int(craft_levels.get(clean, 0)), 0, get_max_craft_level())


func open_tiers() -> PackedStringArray:
	var tailor_lvl: int = get_craft_level("tailor")
	var out: PackedStringArray = PackedStringArray()
	for i: int in range(mini(tailor_lvl + 1, LEVEL_TIERS.size())):
		out.append(LEVEL_TIERS[i])
	return out


func is_tier_open(tier: String) -> bool:
	return open_tiers().has(tier.strip_edges().to_lower())


func award_finish(place: int, prince_type: String = "", ribbons_override: int = -1) -> Dictionary:
	_ensure_economy_loaded()
	var place_ribbons: int = ribbons_override if ribbons_override >= 0 else get_ribbons_for_place(place)
	if place < 1 or place_ribbons <= 0:
		return {
			"ok": false,
			"error": "Invalid finish place: %d" % place,
			"place": place,
			"place_ribbons": 0,
			"bonus_ribbons": 0,
			"total_ribbons_awarded": 0,
			"prince_type": "",
			"prince_awarded": false,
			"ribbons": ribbons,
		}

	var bonus_ribbons: int = 0
	var prince_awarded: bool = false
	var clean_prince: String = prince_type.strip_edges().to_lower()
	if place == get_prince_award_place() and is_valid_prince(clean_prince):
		var cur_count: int = get_prince_count(clean_prince)
		if is_level_craft(clean_prince) and cur_count >= get_max_craft_level():
			bonus_ribbons = get_extra_prince_bonus_ribbons()
		else:
			princes[clean_prince] = cur_count + 1
			prince_awarded = true

	var total_awarded: int = place_ribbons + bonus_ribbons
	ribbons += total_awarded

	return {
		"ok": true,
		"place": place,
		"place_ribbons": place_ribbons,
		"bonus_ribbons": bonus_ribbons,
		"total_ribbons_awarded": total_awarded,
		"prince_type": clean_prince if (place == get_prince_award_place() and is_valid_prince(clean_prince)) else "",
		"prince_awarded": prince_awarded,
		"ribbons": ribbons,
	}


func can_level_up(craft: String) -> Dictionary:
	_ensure_economy_loaded()
	var clean: String = craft.strip_edges().to_lower()
	var max_lvl: int = get_max_craft_level()
	if not is_level_craft(clean):
		return {
			"ok": false,
			"reason": "Not a craft with levels.",
			"craft": clean,
			"current_level": 0,
			"next_level": 0,
			"next_tier": "",
			"cost": 0,
			"princes_held": 0,
			"princes_needed": 0,
		}

	var cur_lvl: int = get_craft_level(clean)
	var held: int = get_prince_count(clean)
	if cur_lvl >= max_lvl:
		return {
			"ok": false,
			"reason": "Already at Platinum (max level).",
			"craft": clean,
			"current_level": cur_lvl,
			"next_level": cur_lvl,
			"next_tier": tier_for_level(cur_lvl),
			"cost": 0,
			"princes_held": held,
			"princes_needed": max_lvl,
		}

	var next_lvl: int = cur_lvl + 1
	var next_tier: String = tier_for_level(next_lvl)
	var cost: int = get_level_cost(next_lvl)
	var needs_princes: bool = held < next_lvl
	var needs_ribbons: bool = ribbons < cost

	var reason: String = ""
	if needs_princes and needs_ribbons:
		reason = "Needs %d %s (have %d) and %d Ribbons (have %d)." % [
			next_lvl,
			"prince" if next_lvl == 1 else "princes",
			held,
			cost,
			ribbons,
		]
	elif needs_princes:
		reason = "Needs %d %s (have %d)." % [
			next_lvl,
			"prince" if next_lvl == 1 else "princes",
			held,
		]
	elif needs_ribbons:
		reason = "Needs %d Ribbons (have %d)." % [cost, ribbons]

	return {
		"ok": (not needs_princes) and (not needs_ribbons),
		"reason": reason,
		"craft": clean,
		"current_level": cur_lvl,
		"next_level": next_lvl,
		"next_tier": next_tier,
		"cost": cost,
		"princes_held": held,
		"princes_needed": next_lvl,
	}


func level_up(craft: String) -> Dictionary:
	var check: Dictionary = can_level_up(craft)
	if not bool(check.get("ok", false)):
		return check
	var clean: String = String(check["craft"])
	var next_lvl: int = int(check["next_level"])
	var cost: int = int(check["cost"])
	ribbons -= cost
	craft_levels[clean] = next_lvl
	var result: Dictionary = check.duplicate()
	result["level"] = next_lvl
	result["tier"] = String(check["next_tier"])
	result["ribbons"] = ribbons
	return result


# =============================================================================
# Free-Mode Test / Debug Tools (always refuse Standard princesses)
# =============================================================================
func debug_award_finish(place: int, prince_type: String = "") -> Dictionary:
	if is_standard_mode():
		return {"ok": false, "error": "Debug tools are disabled for Standard princesses."}
	return award_finish(place, prince_type)


func debug_add_ribbons(amount: int) -> Dictionary:
	if is_standard_mode():
		return {"ok": false, "error": "Debug tools are disabled for Standard princesses."}
	ribbons = maxi(0, ribbons + amount)
	return {"ok": true, "ribbons": ribbons}


func debug_reset() -> Dictionary:
	if is_standard_mode():
		return {"ok": false, "error": "Debug tools are disabled for Standard princesses."}
	_reset_fields_to_zero()
	return {"ok": true, "ribbons": ribbons}


func debug_set_show_standard_locks(enabled: bool) -> Dictionary:
	if is_standard_mode():
		return {"ok": false, "error": "Debug tools are disabled for Standard princesses."}
	show_standard_locks = enabled
	return {"ok": true, "show_standard_locks": show_standard_locks}


# =============================================================================
# Serialization & Atomic Persistence
# =============================================================================
func to_dict() -> Dictionary:
	_ensure_economy_loaded()
	var p_out: Dictionary = {}
	var c_out: Dictionary = {}
	for d: Dictionary in _princes_list:
		var pid: String = String(d["id"])
		p_out[pid] = get_prince_count(pid)
		if bool(d.get("has_levels", false)):
			c_out[pid] = get_craft_level(pid)
	return {
		"ribbons": maxi(0, ribbons),
		"princes": p_out,
		"craft_levels": c_out,
		"show_standard_locks": show_standard_locks,
		"solo_race_best_time_sec": maxf(0.0, solo_race_best_time_sec),
	}


static func from_dict(data: Dictionary, p_mode: String = CharacterRoster.MODE_FREE, p_file_path: String = "") -> Progression:
	var prog: Progression = Progression.new(p_mode, p_file_path)
	prog.ribbons = maxi(0, int(data.get("ribbons", 0)))
	var raw_p: Variant = data.get("princes", {})
	if raw_p is Dictionary:
		for pid: String in prog.princes.keys():
			if (raw_p as Dictionary).has(pid):
				prog.princes[pid] = maxi(0, int((raw_p as Dictionary)[pid]))
	var raw_c: Variant = data.get("craft_levels", {})
	var max_lvl: int = get_max_craft_level()
	if raw_c is Dictionary:
		for cid: String in prog.craft_levels.keys():
			if (raw_c as Dictionary).has(cid):
				prog.craft_levels[cid] = clampi(int((raw_c as Dictionary)[cid]), 0, max_lvl)
	prog.show_standard_locks = bool(data.get("show_standard_locks", false))
	prog.solo_race_best_time_sec = maxf(0.0, float(data.get("solo_race_best_time_sec", 0.0)))
	return prog


static func load_from_file(path: String, p_mode: String = CharacterRoster.MODE_FREE) -> Progression:
	if path.is_empty() or not FileAccess.file_exists(path):
		return Progression.new(p_mode, path)
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return Progression.new(p_mode, path)
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return from_dict(parsed as Dictionary, p_mode, path)
	CharacterRoster.backup_corrupt_file(path)
	push_warning("Progression: Failed to parse %s; falling back to zero progression." % path)
	return Progression.new(p_mode, path)


func save_to_file(path: String = "") -> Error:
	var target: String = path if not path.is_empty() else file_path
	if target.is_empty():
		return ERR_INVALID_PARAMETER
	var dir_path: String = target.get_base_dir()
	if not dir_path.is_empty():
		DirAccess.make_dir_recursive_absolute(dir_path)
	file_path = target
	return CharacterRoster.write_json_atomic(target, to_dict())
