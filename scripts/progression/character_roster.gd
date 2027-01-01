class_name CharacterRoster
extends RefCounted

const CHARACTERS_DIR_NAME: String = "characters"
const DELETED_DIR_NAME: String = "characters_deleted"
const ROSTER_FILE_NAME: String = "roster.json"
const CHARACTER_META_FILE_NAME: String = "character.json"
const PROFILE_FILE_NAME: String = "princess_profile.json"
const MOUNTS_PROFILE_FILE_NAME: String = "mounts_profile.json"
const PROGRESSION_FILE_NAME: String = "progression.json"
const DEFAULT_MODE: String = "free"
const MODE_FREE: String = "free"
const MODE_STANDARD: String = "standard"
const VALID_CASTLES: PackedStringArray = ["palace", "tower", "cottage"]
const STARTER_GROUND_MOUNTS: PackedStringArray = ["mount_pony", "mount_kirin", "mount_unicorn", "mount_lion", "mount_horse"]
const STARTER_FLYING_MOUNTS: PackedStringArray = ["mount_pegasus", "mount_griffin", "mount_alicorn", "mount_wyvern", "mount_dragon"]
const STANDARD_STARTER_OUTFIT: Dictionary = {
	"INNER_TOP": &"inner_11a_tiefront_puff_crop",
	"BOTTOM": &"bottom_12b_sleek_riding_leggings",
	"SHOES": &"shoe_03b_jewel_maryjane_pumps",
}
const MAX_NAME_LENGTH: int = 24
const ROSTER_VERSION: int = 1

var base_dir: String = "user://"
var active_id: String = ""
var _initialized: bool = false

# If copying legacy save files failed on first start, remember the active id so
# reads can still fall back to the untouched legacy files without ever writing to them.
var _legacy_profile_fallback_id: String = ""
var _legacy_mounts_fallback_id: String = ""
var _copy_override: Callable = Callable()
var _write_override: Callable = Callable()


func _init(p_base_dir: String = "user://") -> void:
	base_dir = p_base_dir if not p_base_dir.is_empty() else "user://"


func get_characters_dir() -> String:
	return base_dir.path_join(CHARACTERS_DIR_NAME)


func get_deleted_dir() -> String:
	return base_dir.path_join(DELETED_DIR_NAME)


func get_roster_path() -> String:
	return get_characters_dir().path_join(ROSTER_FILE_NAME)


func get_legacy_profile_path() -> String:
	return base_dir.path_join(PROFILE_FILE_NAME)


func get_legacy_mounts_path() -> String:
	return base_dir.path_join(MOUNTS_PROFILE_FILE_NAME)


func get_character_dir(char_id: String) -> String:
	return get_characters_dir().path_join(char_id)


func get_character_meta_path(char_id: String) -> String:
	return get_character_dir(char_id).path_join(CHARACTER_META_FILE_NAME)


func get_profile_path_for(char_id: String) -> String:
	return get_character_dir(char_id).path_join(PROFILE_FILE_NAME)


func get_mounts_path_for(char_id: String) -> String:
	return get_character_dir(char_id).path_join(MOUNTS_PROFILE_FILE_NAME)


func get_progression_path_for(char_id: String) -> String:
	return get_character_dir(char_id).path_join(PROGRESSION_FILE_NAME)


func get_read_profile_path() -> String:
	ensure_initialized()
	var active_path: String = get_profile_path_for(active_id)
	if not FileAccess.file_exists(active_path) and _legacy_profile_fallback_id == active_id:
		var legacy_path: String = get_legacy_profile_path()
		if FileAccess.file_exists(legacy_path):
			return legacy_path
	return active_path


func get_write_profile_path() -> String:
	ensure_initialized()
	var char_dir: String = get_character_dir(active_id)
	DirAccess.make_dir_recursive_absolute(char_dir)
	return get_profile_path_for(active_id)


func get_read_mounts_path() -> String:
	ensure_initialized()
	var active_path: String = get_mounts_path_for(active_id)
	if not FileAccess.file_exists(active_path) and _legacy_mounts_fallback_id == active_id:
		var legacy_path: String = get_legacy_mounts_path()
		if FileAccess.file_exists(legacy_path):
			return legacy_path
	return active_path


func get_write_mounts_path() -> String:
	ensure_initialized()
	var char_dir: String = get_character_dir(active_id)
	DirAccess.make_dir_recursive_absolute(char_dir)
	return get_mounts_path_for(active_id)


func mark_profile_written_for_active() -> void:
	if _legacy_profile_fallback_id == active_id:
		_legacy_profile_fallback_id = ""


func mark_mounts_written_for_active() -> void:
	if _legacy_mounts_fallback_id == active_id:
		_legacy_mounts_fallback_id = ""


func set_copy_override_for_test(fn: Callable) -> void:
	_copy_override = fn


func set_write_override_for_test(fn: Callable) -> void:
	_write_override = fn


func ensure_initialized() -> void:
	if _initialized and not active_id.is_empty():
		return
	var folders: Array[String] = _scan_character_folders()
	if folders.is_empty():
		_bootstrap_first_character()
	else:
		_load_or_recover_roster(folders)
	_initialized = true


func reload_from_disk() -> void:
	_initialized = false
	active_id = ""
	ensure_initialized()


func list_characters() -> Array[Dictionary]:
	ensure_initialized()
	var folders: Array[String] = _scan_character_folders()
	var entries: Array[Dictionary] = []
	for char_id: String in folders:
		entries.append(_build_character_entry(char_id))
	entries.sort_custom(_sort_entries)
	return entries


func get_active_character() -> Dictionary:
	ensure_initialized()
	return _build_character_entry(active_id)


func get_character_meta(char_id: String) -> Dictionary:
	ensure_initialized()
	return _read_json_dict(get_character_meta_path(char_id))


func get_mode_for(char_id: String) -> String:
	var meta: Dictionary = _read_json_dict(get_character_meta_path(char_id))
	var mode: String = String(meta.get("mode", DEFAULT_MODE)).strip_edges().to_lower()
	return MODE_STANDARD if mode == MODE_STANDARD else MODE_FREE


func get_active_mode() -> String:
	ensure_initialized()
	return get_mode_for(active_id)


func is_active_standard_mode() -> bool:
	return get_active_mode() == MODE_STANDARD


func get_owned_mounts_for(char_id: String) -> Array[String]:
	var meta: Dictionary = _read_json_dict(get_character_meta_path(char_id))
	var out: Array[String] = []
	var raw: Variant = meta.get("owned_mounts", [])
	if raw is Array:
		for item: Variant in (raw as Array):
			var s: String = String(item).strip_edges()
			if not s.is_empty() and not out.has(s):
				out.append(s)
	return out


func is_mount_owned_for(char_id: String, mount_id: StringName) -> bool:
	if get_mode_for(char_id) != MODE_STANDARD:
		return true
	var mid: String = String(mount_id).strip_edges()
	if mid.is_empty():
		return false
	return get_owned_mounts_for(char_id).has(mid)


func is_character_finished(char_id: String) -> bool:
	var meta: Dictionary = _read_json_dict(get_character_meta_path(char_id))
	return bool(meta.get("finished", true))


static func apply_standard_starter_outfit(prof: PrincessProfile) -> void:
	if prof == null:
		return
	for sk: String in GarmentData.SLOT_KEYS:
		prof.set_equipped_item(sk, &"")
	for sk: Variant in STANDARD_STARTER_OUTFIT.keys():
		prof.set_equipped_item(String(sk), STANDARD_STARTER_OUTFIT[sk] as StringName)


static func validate_name(raw_name: String) -> Dictionary:
	var clean: String = raw_name.strip_edges()
	if clean.is_empty():
		return {"ok": false, "name": "", "error": "Please enter a name."}
	if clean.length() > MAX_NAME_LENGTH:
		return {"ok": false, "name": clean, "error": "Name must be at most %d characters." % MAX_NAME_LENGTH}
	return {"ok": true, "name": clean, "error": ""}


func create_character(
	raw_name: String,
	mode: String = DEFAULT_MODE,
	start_unfinished: bool = false,
	creation_step: int = 1,
	previous_active_id: String = ""
) -> Dictionary:
	ensure_initialized()
	var check: Dictionary = validate_name(raw_name)
	if not bool(check["ok"]):
		return {"ok": false, "error": String(check["error"])}
	var clean_name: String = String(check["name"])
	var clean_mode: String = mode.strip_edges().to_lower()
	if clean_mode != MODE_STANDARD:
		clean_mode = MODE_FREE

	var new_id: String = _generate_unique_id()
	var char_dir: String = get_character_dir(new_id)
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(char_dir)
	if mk_err != OK:
		return {"ok": false, "error": "Could not create character folder (error %d)." % mk_err}

	var prof: PrincessProfile = PrincessProfile.new()
	prof.princess_name = clean_name
	if clean_mode == MODE_STANDARD:
		apply_standard_starter_outfit(prof)
	var p_err: Error = _write_json_file(get_profile_path_for(new_id), prof.to_dict())
	if p_err != OK:
		_remove_created_character_dir(char_dir)
		return {"ok": false, "error": "Could not write princess profile (error %d)." % p_err}

	var mounts: MountsProfile = MountsProfile.new()
	if clean_mode == MODE_STANDARD:
		mounts.unlocked_flying_mount_ids = [&"mount_pegasus"]
	var m_err: Error = _write_json_file(get_mounts_path_for(new_id), mounts.to_dict())
	if m_err != OK:
		_remove_created_character_dir(char_dir)
		return {"ok": false, "error": "Could not write mounts profile (error %d)." % m_err}

	var extra_meta: Dictionary = {
		"castle": "",
		"owned_mounts": [] as Array[String],
		"finished": not start_unfinished,
		"creation_step": clampi(creation_step, 1, 6) if start_unfinished else 0,
	}
	if start_unfinished and not previous_active_id.is_empty():
		extra_meta["previous_active_id"] = previous_active_id
	var meta_err: Error = _write_character_meta(new_id, clean_mode, [], extra_meta)
	if meta_err != OK:
		_remove_created_character_dir(char_dir)
		return {"ok": false, "error": "Could not write character metadata (error %d)." % meta_err}

	if not start_unfinished:
		var r_err: Error = _write_roster(new_id)
		if r_err != OK:
			_remove_created_character_dir(char_dir)
			return {"ok": false, "error": "Could not update roster (error %d)." % r_err}

	active_id = new_id
	return {"ok": true, "id": new_id, "name": clean_name, "mode": clean_mode, "finished": not start_unfinished}


func update_character_meta(char_id: String, updates: Dictionary) -> Error:
	ensure_initialized()
	if not _scan_character_folders().has(char_id):
		return ERR_DOES_NOT_EXIST
	var meta: Dictionary = _read_json_dict(get_character_meta_path(char_id))
	if meta.is_empty():
		meta = {
			"id": char_id,
			"mode": DEFAULT_MODE,
			"created_at": Time.get_datetime_string_from_system(true, true),
			"pending_import": [],
		}
	for k: Variant in updates.keys():
		var ks: String = String(k)
		if updates[k] == null:
			meta.erase(ks)
		else:
			meta[ks] = updates[k]
	return _write_json_file(get_character_meta_path(char_id), meta)


func begin_editing_unfinished_character(char_id: String) -> Error:
	ensure_initialized()
	if not _scan_character_folders().has(char_id):
		return ERR_DOES_NOT_EXIST
	if is_character_finished(char_id):
		return ERR_INVALID_PARAMETER
	active_id = char_id
	return OK


func restore_finished_active_character(preferred_id: String = "") -> String:
	ensure_initialized()
	var folders: Array[String] = _scan_character_folders()
	var clean_pref: String = preferred_id.strip_edges()
	var target: String = ""
	if not clean_pref.is_empty() and folders.has(clean_pref) and is_character_finished(clean_pref):
		target = clean_pref
	elif not active_id.is_empty() and folders.has(active_id) and is_character_finished(active_id):
		target = active_id
	else:
		target = _pick_best_active_id(folders)
	if not target.is_empty() and is_character_finished(target):
		active_id = target
		_write_roster(active_id)
	return active_id


func finish_character_creation(char_id: String, castle_id: String, ground_mount_id: String, flying_mount_id: String) -> Error:
	ensure_initialized()
	if not _scan_character_folders().has(char_id):
		return ERR_DOES_NOT_EXIST
	var clean_castle: String = castle_id.strip_edges().to_lower()
	if not VALID_CASTLES.has(clean_castle):
		clean_castle = "palace"
	var clean_ground: String = ground_mount_id.strip_edges()
	if not STARTER_GROUND_MOUNTS.has(clean_ground):
		clean_ground = "mount_horse"
	var clean_flying: String = flying_mount_id.strip_edges()
	if not STARTER_FLYING_MOUNTS.has(clean_flying):
		clean_flying = "mount_pegasus"

	var mounts_path: String = get_mounts_path_for(char_id)
	var mounts_dict: Dictionary = _read_json_dict(mounts_path)
	var mounts: MountsProfile = MountsProfile.from_dict(mounts_dict) if not mounts_dict.is_empty() else MountsProfile.new()
	mounts.equipped_ground_mount_id = StringName(clean_ground)
	mounts.equipped_flying_mount_id = StringName(clean_flying)
	if get_mode_for(char_id) == MODE_STANDARD:
		mounts.unlocked_flying_mount_ids = [StringName(clean_flying)]
	var m_err: Error = _write_json_file(mounts_path, mounts.to_dict())
	if m_err != OK:
		return m_err

	var r_err: Error = _write_roster(char_id)
	if r_err != OK:
		return r_err

	var owned: Array[String] = [clean_ground, clean_flying]
	var meta_err: Error = update_character_meta(char_id, {
		"castle": clean_castle,
		"owned_mounts": owned,
		"finished": true,
		"creation_step": 0,
		"previous_active_id": null,
	})
	if meta_err != OK:
		return meta_err

	active_id = char_id
	return OK


func cancel_unfinished_character(char_id: String, fallback_previous_id: String = "") -> Dictionary:
	ensure_initialized()
	var folders: Array[String] = _scan_character_folders()
	if not folders.has(char_id):
		if not is_character_finished(active_id):
			restore_finished_active_character(fallback_previous_id)
		return {"ok": false, "error": "Princess not found."}
	if is_character_finished(char_id):
		return {"ok": false, "error": "Cannot cancel a finished princess."}

	var meta: Dictionary = _read_json_dict(get_character_meta_path(char_id))
	var prev_id: String = fallback_previous_id.strip_edges()
	if prev_id.is_empty():
		prev_id = String(meta.get("previous_active_id", "")).strip_edges()

	var move_res: Dictionary = _move_character_to_deleted(char_id)
	if not bool(move_res.get("ok", false)):
		restore_finished_active_character(prev_id)
		return move_res

	restore_finished_active_character(prev_id)

	return {
		"ok": true,
		"deleted_id": char_id,
		"moved_to": String(move_res.get("moved_to", "")),
		"active_id": active_id,
		"switched_active": true,
	}


func set_active_character(char_id: String) -> Error:
	ensure_initialized()
	var folders: Array[String] = _scan_character_folders()
	if not folders.has(char_id):
		return ERR_DOES_NOT_EXIST
	if not is_character_finished(char_id):
		return ERR_INVALID_PARAMETER
	var err: Error = _write_roster(char_id)
	if err != OK:
		return err
	active_id = char_id
	return OK


func delete_character(char_id: String) -> Dictionary:
	ensure_initialized()
	var folders: Array[String] = _scan_character_folders()
	if not folders.has(char_id):
		return {"ok": false, "error": "Princess not found."}
	if folders.size() <= 1:
		return {"ok": false, "error": "The last remaining princess cannot be deleted."}
	if is_character_finished(char_id):
		var finished_count: int = 0
		for fid: String in folders:
			if is_character_finished(fid):
				finished_count += 1
		if finished_count <= 1:
			return {"ok": false, "error": "The last finished princess cannot be deleted."}

	var move_res: Dictionary = _move_character_to_deleted(char_id)
	if not bool(move_res.get("ok", false)):
		return move_res

	var switched_active: bool = false
	if active_id == char_id:
		var next_id: String = _pick_best_active_id(_scan_character_folders())
		if not next_id.is_empty():
			active_id = next_id
			_write_roster(active_id)
			switched_active = true

	return {
		"ok": true,
		"deleted_id": char_id,
		"moved_to": String(move_res.get("moved_to", "")),
		"active_id": active_id,
		"switched_active": switched_active,
	}


func _move_character_to_deleted(char_id: String) -> Dictionary:
	var del_root: String = get_deleted_dir()
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(del_root)
	if mk_err != OK:
		return {"ok": false, "error": "Could not create deleted archive folder (error %d)." % mk_err}

	var stamp: String = Time.get_datetime_string_from_system(true, false).replace(":", "").replace("-", "").replace(" ", "_").replace("T", "_")
	var dest_name: String = "%s_%s" % [char_id, stamp]
	var dst_dir: String = del_root.path_join(dest_name)
	var suffix: int = 1
	while DirAccess.dir_exists_absolute(dst_dir):
		dst_dir = del_root.path_join("%s_%d" % [dest_name, suffix])
		suffix += 1

	var src_dir: String = get_character_dir(char_id)
	var move_err: Error = DirAccess.rename_absolute(src_dir, dst_dir)
	if move_err != OK:
		return {"ok": false, "error": "Could not move princess folder (error %d)." % move_err}

	if _legacy_profile_fallback_id == char_id:
		_legacy_profile_fallback_id = ""
	if _legacy_mounts_fallback_id == char_id:
		_legacy_mounts_fallback_id = ""
	return {"ok": true, "moved_to": dst_dir}


func _pick_best_active_id(folders: Array[String]) -> String:
	var finished_entries: Array[Dictionary] = []
	var all_entries: Array[Dictionary] = []
	for rem_id: String in folders:
		var e: Dictionary = _build_character_entry(rem_id)
		all_entries.append(e)
		if bool(e.get("finished", true)):
			finished_entries.append(e)
	if not finished_entries.is_empty():
		finished_entries.sort_custom(_sort_entries)
		return String(finished_entries[0]["id"])
	if not all_entries.is_empty():
		all_entries.sort_custom(_sort_entries)
		return String(all_entries[0]["id"])
	return ""


func _bootstrap_first_character() -> void:
	DirAccess.make_dir_recursive_absolute(get_characters_dir())

	var first_id: String = _generate_unique_id()
	DirAccess.make_dir_recursive_absolute(get_character_dir(first_id))

	var pending: Array[String] = []
	for file_name: String in [PROFILE_FILE_NAME, MOUNTS_PROFILE_FILE_NAME]:
		if FileAccess.file_exists(base_dir.path_join(file_name)):
			pending.append(file_name)
	# The note about the import is written before the copies, so that a failed or
	# interrupted copy is tried again at the next start.
	_write_character_meta(first_id, DEFAULT_MODE, pending)

	if not pending.has(PROFILE_FILE_NAME):
		_write_json_file(get_profile_path_for(first_id), PrincessProfile.new().to_dict())
	if not pending.has(MOUNTS_PROFILE_FILE_NAME):
		_write_json_file(get_mounts_path_for(first_id), MountsProfile.new().to_dict())
	_finish_pending_import(first_id)

	active_id = first_id
	_write_roster(active_id)


## Copies the old save files that the note in character.json still lists. A file that
## the character already has is never overwritten.
func _finish_pending_import(char_id: String) -> void:
	var meta: Dictionary = _read_json_dict(get_character_meta_path(char_id))
	var pending: Array = meta.get("pending_import", []) as Array
	if pending.is_empty():
		return
	var still_pending: Array[String] = []
	for item: Variant in pending:
		var file_name: String = String(item)
		var source: String = base_dir.path_join(file_name)
		var target: String = get_character_dir(char_id).path_join(file_name)
		if FileAccess.file_exists(target) or not FileAccess.file_exists(source):
			continue
		var copy_err: Error = _copy_file_exact(source, target)
		if copy_err == OK:
			continue
		still_pending.append(file_name)
		if file_name == PROFILE_FILE_NAME:
			_legacy_profile_fallback_id = char_id
		else:
			_legacy_mounts_fallback_id = char_id
		push_warning("CharacterRoster: could not copy %s (err=%d); reading the old file." % [file_name, copy_err])
	meta["pending_import"] = still_pending
	_write_json_file(get_character_meta_path(char_id), meta)


func _load_or_recover_roster(folders: Array[String]) -> void:
	# A lone folder without a readable note and looks is a first start that was cut off.
	if folders.size() == 1 and _read_json_dict(get_character_meta_path(folders[0])).is_empty():
		if not FileAccess.file_exists(get_profile_path_for(folders[0])):
			_write_character_meta(folders[0], DEFAULT_MODE, [PROFILE_FILE_NAME, MOUNTS_PROFILE_FILE_NAME])
	for char_id: String in folders:
		_finish_pending_import(char_id)
		if _read_json_dict(get_character_meta_path(char_id)).is_empty():
			_write_character_meta(char_id, DEFAULT_MODE)

	var roster_data: Dictionary = _read_json_dict(get_roster_path())
	var saved_active: String = String(roster_data.get("active_id", "")).strip_edges()
	if not saved_active.is_empty() and folders.has(saved_active) and is_character_finished(saved_active):
		active_id = saved_active
		return

	# Roster is missing, broken, or points to a non-existent or unfinished folder:
	# recover from existing folders (preferring finished princesses) and NEVER import over or overwrite character files.
	active_id = _pick_best_active_id(folders)
	if not active_id.is_empty():
		_write_roster(active_id)


func _scan_character_folders() -> Array[String]:
	var result: Array[String] = []
	var chars_dir: String = get_characters_dir()
	var dir: DirAccess = DirAccess.open(chars_dir)
	if dir == null:
		return result
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if not entry.begins_with(".") and dir.current_is_dir():
			result.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	result.sort()
	return result


func _build_character_entry(char_id: String) -> Dictionary:
	var meta: Dictionary = _read_json_dict(get_character_meta_path(char_id))
	var prof_path: String = get_profile_path_for(char_id)
	if not FileAccess.file_exists(prof_path) and _legacy_profile_fallback_id == char_id:
		prof_path = get_legacy_profile_path()
	var mounts_path: String = get_mounts_path_for(char_id)
	if not FileAccess.file_exists(mounts_path) and _legacy_mounts_fallback_id == char_id:
		mounts_path = get_legacy_mounts_path()

	var prof_dict: Dictionary = _read_json_dict(prof_path)
	var mounts_dict: Dictionary = _read_json_dict(mounts_path)

	var pname: String = String(prof_dict.get("princess_name", "")).strip_edges()
	if pname.is_empty():
		pname = "Princess Aurelia"
	var mode: String = String(meta.get("mode", DEFAULT_MODE)).strip_edges().to_lower()
	if mode.is_empty():
		mode = DEFAULT_MODE
	var created_at: String = String(meta.get("created_at", "")).strip_edges()
	var ground_mount_id: String = String(mounts_dict.get("equipped_ground_mount_id", "mount_horse")).strip_edges()
	if ground_mount_id.is_empty():
		ground_mount_id = "mount_horse"
	var flying_mount_id: String = String(mounts_dict.get("equipped_flying_mount_id", "mount_pegasus")).strip_edges()
	if flying_mount_id.is_empty():
		flying_mount_id = "mount_pegasus"

	var castle: String = String(meta.get("castle", "")).strip_edges().to_lower()
	var owned_mounts: Array[String] = []
	var raw_owned: Variant = meta.get("owned_mounts", [])
	if raw_owned is Array:
		for om: Variant in (raw_owned as Array):
			var oms: String = String(om).strip_edges()
			if not oms.is_empty():
				owned_mounts.append(oms)
	var finished: bool = bool(meta.get("finished", true))
	var creation_step: int = int(meta.get("creation_step", 0)) if not finished else 0
	var prev_active_id: String = String(meta.get("previous_active_id", "")).strip_edges()

	return {
		"id": char_id,
		"name": pname,
		"mode": mode,
		"created_at": created_at,
		"castle": castle,
		"owned_mounts": owned_mounts,
		"finished": finished,
		"creation_step": creation_step,
		"previous_active_id": prev_active_id,
		"ground_mount_id": ground_mount_id,
		"flying_mount_id": flying_mount_id,
		"is_active": char_id == active_id,
	}


func _generate_unique_id() -> String:
	var chars_dir: String = get_characters_dir()
	var idx: int = 1
	while true:
		var cand: String = "princess_%d" % idx
		if not DirAccess.dir_exists_absolute(chars_dir.path_join(cand)):
			return cand
		idx += 1
	return "princess_1"


func _write_character_meta(char_id: String, mode: String, pending_import: Array = [], extra: Dictionary = {}) -> Error:
	var data: Dictionary = {
		"id": char_id,
		"mode": mode,
		"created_at": Time.get_datetime_string_from_system(true, true),
		"pending_import": pending_import,
		"castle": "",
		"owned_mounts": [] as Array[String],
		"finished": true,
		"creation_step": 0,
	}
	for k: Variant in extra.keys():
		data[String(k)] = extra[k]
	return _write_json_file(get_character_meta_path(char_id), data)


func _write_roster(p_active_id: String) -> Error:
	DirAccess.make_dir_recursive_absolute(get_characters_dir())
	var data: Dictionary = {
		"version": ROSTER_VERSION,
		"active_id": p_active_id,
	}
	return _write_json_file(get_roster_path(), data)


func _copy_file_exact(src_path: String, dst_path: String) -> Error:
	if _copy_override.is_valid():
		return int(_copy_override.call(src_path, dst_path)) as Error
	var src_file: FileAccess = FileAccess.open(src_path, FileAccess.READ)
	if src_file == null:
		return FileAccess.get_open_error()
	var bytes: PackedByteArray = src_file.get_buffer(src_file.get_length())
	src_file.close()

	var tmp_path: String = dst_path + ".tmp"
	var dst_file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if dst_file == null:
		return FileAccess.get_open_error()
	dst_file.store_buffer(bytes)
	dst_file.flush()
	dst_file.close()

	if FileAccess.get_file_as_bytes(tmp_path) != bytes:
		return ERR_FILE_CORRUPT
	return DirAccess.rename_absolute(tmp_path, dst_path)


func _write_json_file(path: String, data: Dictionary) -> Error:
	if _write_override.is_valid():
		return int(_write_override.call(path, data)) as Error
	return write_json_atomic(path, data)


static func write_json_atomic(path: String, data: Dictionary) -> Error:
	var json_text: String = JSON.stringify(data, "\t")
	var bytes: PackedByteArray = json_text.to_utf8_buffer()
	var tmp_path: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(bytes)
	file.flush()
	file.close()

	var written: PackedByteArray = FileAccess.get_file_as_bytes(tmp_path)
	if written != bytes or not (JSON.parse_string(written.get_string_from_utf8()) is Dictionary):
		DirAccess.remove_absolute(tmp_path)
		return ERR_FILE_CORRUPT

	var ren_err: Error = DirAccess.rename_absolute(tmp_path, path)
	if ren_err != OK:
		DirAccess.remove_absolute(tmp_path)
		return ren_err
	return OK


static func backup_corrupt_file(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var corrupt_path: String = path + ".corrupt"
	if FileAccess.file_exists(corrupt_path):
		return
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var tmp_path: String = corrupt_path + ".tmp"
	var out: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if out == null:
		return
	out.store_buffer(bytes)
	out.flush()
	out.close()
	if FileAccess.get_file_as_bytes(tmp_path) == bytes:
		var ren_err: Error = DirAccess.rename_absolute(tmp_path, corrupt_path)
		if ren_err != OK:
			DirAccess.remove_absolute(tmp_path)
	else:
		DirAccess.remove_absolute(tmp_path)


func _remove_created_character_dir(char_dir: String) -> void:
	var chars_root: String = get_characters_dir()
	if char_dir.is_empty() or char_dir == chars_root or not char_dir.begins_with(chars_root):
		return
	var dir: DirAccess = DirAccess.open(char_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != ".." and not dir.current_is_dir():
			DirAccess.remove_absolute(char_dir.path_join(entry))
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(char_dir)


func _read_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text: String = file.get_as_text()
	file.close()
	var json: JSON = JSON.new()
	if json.parse(text) == OK and json.data is Dictionary:
		return json.data as Dictionary
	backup_corrupt_file(path)
	return {}


static func _sort_entries(a: Dictionary, b: Dictionary) -> bool:
	var ca: String = String(a.get("created_at", ""))
	var cb: String = String(b.get("created_at", ""))
	if ca != cb:
		if ca.is_empty():
			return false
		if cb.is_empty():
			return true
		return ca < cb
	return String(a.get("id", "")) < String(b.get("id", ""))
