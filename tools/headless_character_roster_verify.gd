extends SceneTree

## Headless verification for multi-princess character roster & SaveManager isolation.
## Runs exclusively against throwaway temporary directories via CharacterRoster(base_dir)
## so it NEVER touches user://characters or the player's real savegame.

const SAVE_MANAGER_SCRIPT: Script = preload("res://scripts/autoloads/save_manager.gd")
const CHARACTER_LIST_SCENE: String = "res://scenes/ui/character_list.tscn"
const CREATION_WIZARD_SCENE: String = "res://scenes/ui/princess_creation_wizard.tscn"

var _failures: int = 0
var _tmp_root: String = ""


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_tmp_root = ProjectSettings.globalize_path("user://_roster_verify_tmp_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_tmp_root)

	_test_legacy_import_and_no_reimport()
	_test_copy_failure_fallback()
	_test_broken_and_missing_roster_recovery()
	_test_default_princess_when_empty()
	_test_create_switch_signals_and_explicit_paths()
	_test_delete_moves_folder_and_protects_last()
	_test_failed_writes_preserve_active_and_cleanup()
	_test_atomic_writes_corrupt_backup_and_unreadable_meta()
	_test_standard_creation_unfinished_cancel_and_rules()
	await _test_character_list_scene_loads()
	await _test_creation_wizard_scene_loads()

	_remove_dir_recursive(_tmp_root)

	if _failures > 0:
		print("FAIL: %d character roster check(s) failed." % _failures)
		quit(1)
		return
	print("PASS: character roster import, recovery, create, switch, delete, and UI.")
	quit(0)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		print("FAIL: ", msg)


func _make_case_dir(label: String) -> String:
	var d: String = _tmp_root.path_join(label)
	DirAccess.make_dir_recursive_absolute(d)
	return d


func _write_json(path: String, data: Dictionary) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	_assert(f != null, "open for write: %s" % path)
	if f != null:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()


func _read_bytes(path: String) -> PackedByteArray:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return PackedByteArray()
	var b: PackedByteArray = f.get_buffer(f.get_length())
	f.close()
	return b


func _make_local_save_manager(base_dir: String) -> Node:
	var sm: Node = SAVE_MANAGER_SCRIPT.new()
	sm.call("set_roster_base_dir", base_dir)
	return sm


func _test_legacy_import_and_no_reimport() -> void:
	var case_dir: String = _make_case_dir("legacy_import")
	var legacy_prof_path: String = case_dir.path_join("princess_profile.json")
	var legacy_mounts_path: String = case_dir.path_join("mounts_profile.json")

	var old_prof: PrincessProfile = PrincessProfile.new()
	old_prof.princess_name = "Princess Seraphina"
	old_prof.height_meters = 1.72
	old_prof.preferred_atmosphere_id = "moonlit_courtyard"
	old_prof.skin_color = Color(0.92, 0.80, 0.72, 1.0)
	_write_json(legacy_prof_path, old_prof.to_dict())

	var old_mounts: MountsProfile = MountsProfile.new()
	old_mounts.equipped_ground_mount_id = &"mount_lion"
	old_mounts.equipped_flying_mount_id = &"mount_dragon"
	_write_json(legacy_mounts_path, old_mounts.to_dict())

	var orig_prof_bytes: PackedByteArray = _read_bytes(legacy_prof_path)
	var orig_mounts_bytes: PackedByteArray = _read_bytes(legacy_mounts_path)
	_assert(orig_prof_bytes.size() > 0 and orig_mounts_bytes.size() > 0, "legacy seed files written")

	# First start: should copy legacy files into characters/<id>/
	var sm1: Node = _make_local_save_manager(case_dir)
	var chars1: Array[Dictionary] = sm1.call("list_characters") as Array[Dictionary]
	_assert(chars1.size() == 1, "first start created 1 character from legacy save")
	var cid: String = String(chars1[0]["id"])
	_assert(String(chars1[0]["mode"]) == "free", "imported character has mode free")
	_assert(not String(chars1[0]["created_at"]).is_empty(), "imported character has created_at timestamp")
	_assert(String(sm1.get("current_profile").princess_name) == "Princess Seraphina", "imported profile name matches")
	_assert(is_equal_approx(float(sm1.get("current_profile").height_meters), 1.72), "imported profile height matches")
	_assert(String(sm1.get("active_atmosphere_id")) == "moonlit_courtyard", "imported atmosphere matches")
	_assert(sm1.get("current_mounts_profile").equipped_ground_mount_id == &"mount_lion", "imported ground mount matches")
	_assert(sm1.get("current_mounts_profile").equipped_flying_mount_id == &"mount_dragon", "imported sky mount matches")

	# Old files must remain byte-identical!
	_assert(_read_bytes(legacy_prof_path) == orig_prof_bytes, "legacy princess_profile.json is byte-identical after import")
	_assert(_read_bytes(legacy_mounts_path) == orig_mounts_bytes, "legacy mounts_profile.json is byte-identical after import")
	# Copied files match byte-for-byte
	var copied_prof_path: String = case_dir.path_join("characters").path_join(cid).path_join("princess_profile.json")
	var copied_mounts_path: String = case_dir.path_join("characters").path_join(cid).path_join("mounts_profile.json")
	_assert(_read_bytes(copied_prof_path) == orig_prof_bytes, "copied princess_profile.json matches legacy bytes")
	_assert(_read_bytes(copied_mounts_path) == orig_mounts_bytes, "copied mounts_profile.json matches legacy bytes")

	# Modify the imported character's profile and verify a second start does NOT re-import over her
	var edited_prof: PrincessProfile = sm1.get("current_profile") as PrincessProfile
	edited_prof.princess_name = "Princess Seraphina II"
	_assert(sm1.call("save_profile", edited_prof) == OK, "save edited imported profile")
	sm1.free()

	var sm2: Node = _make_local_save_manager(case_dir)
	var chars2: Array[Dictionary] = sm2.call("list_characters") as Array[Dictionary]
	_assert(chars2.size() == 1, "second start did not duplicate character")
	_assert(String(sm2.get("current_profile").princess_name) == "Princess Seraphina II", "second start did not re-import over existing character")
	_assert(_read_bytes(legacy_prof_path) == orig_prof_bytes, "legacy princess_profile.json still byte-identical after second start and save")
	_assert(_read_bytes(legacy_mounts_path) == orig_mounts_bytes, "legacy mounts_profile.json still byte-identical after second start")
	sm2.free()


func _test_copy_failure_fallback() -> void:
	var case_dir: String = _make_case_dir("copy_fail")
	var legacy_prof_path: String = case_dir.path_join("princess_profile.json")
	var legacy_mounts_path: String = case_dir.path_join("mounts_profile.json")

	var old_prof: PrincessProfile = PrincessProfile.new()
	old_prof.princess_name = "Princess Unbroken"
	old_prof.height_meters = 1.69
	_write_json(legacy_prof_path, old_prof.to_dict())

	var old_mounts: MountsProfile = MountsProfile.new()
	old_mounts.equipped_ground_mount_id = &"mount_unicorn"
	_write_json(legacy_mounts_path, old_mounts.to_dict())

	var orig_bytes: PackedByteArray = _read_bytes(legacy_prof_path)

	var roster: CharacterRoster = CharacterRoster.new(case_dir)
	roster.set_copy_override_for_test(func(_s: String, _d: String) -> Error: return ERR_CANT_CREATE)
	roster.ensure_initialized()

	var sm: Node = SAVE_MANAGER_SCRIPT.new()
	sm.set("character_roster", roster)
	var loaded_p: PrincessProfile = sm.call("load_profile") as PrincessProfile
	var loaded_m: MountsProfile = sm.call("load_mounts_profile") as MountsProfile
	_assert(loaded_p.princess_name == "Princess Unbroken", "copy failure still loads old princess looks")
	_assert(is_equal_approx(loaded_p.height_meters, 1.69), "copy failure preserves old height")
	_assert(loaded_m.equipped_ground_mount_id == &"mount_unicorn", "copy failure still loads old mounts")
	_assert(_read_bytes(legacy_prof_path) == orig_bytes, "copy failure leaves legacy file untouched")
	sm.free()

	# The next start, with copying working again, brings the old save over.
	var retry: CharacterRoster = CharacterRoster.new(case_dir)
	retry.ensure_initialized()
	var entries: Array[Dictionary] = retry.list_characters()
	_assert(entries.size() == 1 and String(entries[0]["name"]) == "Princess Unbroken", "a failed import is tried again at the next start")
	_assert(_read_bytes(retry.get_profile_path_for(retry.active_id)) == orig_bytes, "the retried copy matches the old file")
	_assert(_read_bytes(legacy_prof_path) == orig_bytes, "the retried import leaves the old file untouched")


func _test_broken_and_missing_roster_recovery() -> void:
	var case_dir: String = _make_case_dir("roster_recovery")
	# Also plant a legacy file to prove recovery NEVER imports over existing folders
	var decoy_legacy: PrincessProfile = PrincessProfile.new()
	decoy_legacy.princess_name = "Decoy Legacy"
	_write_json(case_dir.path_join("princess_profile.json"), decoy_legacy.to_dict())

	# Seed an existing character folder directly
	var char_dir: String = case_dir.path_join("characters").path_join("princess_keep")
	DirAccess.make_dir_recursive_absolute(char_dir)
	var keep_prof: PrincessProfile = PrincessProfile.new()
	keep_prof.princess_name = "Princess Survivor"
	_write_json(char_dir.path_join("princess_profile.json"), keep_prof.to_dict())
	_write_json(char_dir.path_join("mounts_profile.json"), MountsProfile.new().to_dict())

	# Write broken JSON to roster.json
	var roster_path: String = case_dir.path_join("characters").path_join("roster.json")
	var rf: FileAccess = FileAccess.open(roster_path, FileAccess.WRITE)
	rf.store_string("{broken json!!!")
	rf.close()

	var sm1: Node = _make_local_save_manager(case_dir)
	_assert(String(sm1.call("get_active_character_id")) == "princess_keep", "broken roster.json recovered existing folder")
	_assert(String(sm1.get("current_profile").princess_name) == "Princess Survivor", "broken roster recovery kept existing profile")
	_assert((sm1.call("list_characters") as Array).size() == 1, "broken roster recovery did not import decoy legacy")
	sm1.free()

	# Remove roster.json completely and recover again
	DirAccess.remove_absolute(roster_path)
	var sm2: Node = _make_local_save_manager(case_dir)
	_assert(String(sm2.call("get_active_character_id")) == "princess_keep", "missing roster.json recovered existing folder")
	_assert(FileAccess.file_exists(roster_path), "missing roster.json was recreated")
	_assert(String(sm2.get("current_profile").princess_name) == "Princess Survivor", "missing roster recovery kept existing profile")
	sm2.free()


func _test_default_princess_when_empty() -> void:
	var case_dir: String = _make_case_dir("empty_start")
	var sm: Node = _make_local_save_manager(case_dir)
	var chars: Array[Dictionary] = sm.call("list_characters") as Array[Dictionary]
	_assert(chars.size() == 1, "empty start creates 1 default princess")
	_assert(String(chars[0]["mode"]) == "free", "default princess is in mode free")
	_assert(bool(sm.call("has_saved_profile")), "default princess has saved profile")
	_assert(bool(sm.call("has_saved_mounts_profile")), "default princess has saved mounts profile")
	sm.free()


func _test_create_switch_signals_and_explicit_paths() -> void:
	var case_dir: String = _make_case_dir("create_switch")
	var sm: Node = _make_local_save_manager(case_dir)

	var counts: Dictionary = {"prof": 0, "mounts": 0, "char": 0}
	sm.connect("profile_loaded", func(_p: PrincessProfile) -> void: counts["prof"] = int(counts["prof"]) + 1)
	sm.connect("mounts_profile_loaded", func(_m: MountsProfile) -> void: counts["mounts"] = int(counts["mounts"]) + 1)
	sm.connect("active_character_changed", func(_id: String) -> void: counts["char"] = int(counts["char"]) + 1)

	# Validation checks
	var bad_empty: Dictionary = sm.call("create_character", "   ") as Dictionary
	_assert(not bool(bad_empty["ok"]), "blank name rejected")
	var bad_long: Dictionary = sm.call("create_character", "1234567890123456789012345") as Dictionary
	_assert(not bool(bad_long["ok"]), "25-char name rejected")

	# Customize first princess
	var id1: String = String(sm.call("get_active_character_id"))
	var p1: PrincessProfile = sm.get("current_profile") as PrincessProfile
	p1.princess_name = "Princess Rose"
	p1.height_meters = 1.54
	sm.call("set_active_atmosphere_id", "starlight_terrace")
	_assert(sm.call("save_profile", p1) == OK, "save princess 1 profile")
	var m1: MountsProfile = sm.get("current_mounts_profile") as MountsProfile
	m1.equipped_ground_mount_id = &"mount_unicorn"
	m1.equipped_flying_mount_id = &"mount_alicorn"
	_assert(sm.call("save_mounts_profile", m1) == OK, "save princess 1 mounts")

	# Create second princess (trimmed name)
	var created: Dictionary = sm.call("create_character", "  Princess Violet  ") as Dictionary
	_assert(bool(created["ok"]), "create princess 2 succeeded")
	var id2: String = String(created["id"])
	_assert(id2 != id1, "new princess has distinct id")
	_assert(String(sm.get("current_profile").princess_name) == "Princess Violet", "trimmed name applied")
	_assert(String(sm.get("active_atmosphere_id")) == "royal_rose_garden", "atmosphere reset on new princess (no stale state)")
	_assert(int(counts["prof"]) >= 1 and int(counts["mounts"]) >= 1 and int(counts["char"]) >= 1, "signals emitted on create")

	# Customize second princess differently
	var p2: PrincessProfile = sm.get("current_profile") as PrincessProfile
	p2.height_meters = 1.75
	sm.call("set_active_atmosphere_id", "sunlit_meadow")
	_assert(sm.call("save_profile", p2) == OK, "save princess 2 profile")
	var m2: MountsProfile = sm.get("current_mounts_profile") as MountsProfile
	m2.equipped_ground_mount_id = &"mount_lion"
	m2.equipped_flying_mount_id = &"mount_dragon"
	_assert(sm.call("save_mounts_profile", m2) == OK, "save princess 2 mounts")

	# Switch back to Princess 1
	var prev_prof_sig: int = int(counts["prof"])
	var prev_mounts_sig: int = int(counts["mounts"])
	_assert(sm.call("switch_character", id1) == OK, "switch back to princess 1")
	_assert(int(counts["prof"]) > prev_prof_sig, "profile_loaded emitted on switch")
	_assert(int(counts["mounts"]) > prev_mounts_sig, "mounts_profile_loaded emitted on switch")
	_assert(String(sm.get("current_profile").princess_name) == "Princess Rose", "princess 1 name restored")
	_assert(is_equal_approx(float(sm.get("current_profile").height_meters), 1.54), "princess 1 height restored")
	_assert(String(sm.get("active_atmosphere_id")) == "starlight_terrace", "princess 1 atmosphere restored")
	_assert(sm.get("current_mounts_profile").equipped_ground_mount_id == &"mount_unicorn", "princess 1 ground mount restored")
	_assert(sm.get("current_mounts_profile").equipped_flying_mount_id == &"mount_alicorn", "princess 1 sky mount restored")

	# Switch to Princess 2
	_assert(sm.call("switch_character", id2) == OK, "switch to princess 2")
	_assert(String(sm.get("current_profile").princess_name) == "Princess Violet", "princess 2 name restored")
	_assert(is_equal_approx(float(sm.get("current_profile").height_meters), 1.75), "princess 2 height restored")
	_assert(String(sm.get("active_atmosphere_id")) == "sunlit_meadow", "princess 2 atmosphere restored")
	_assert(sm.get("current_mounts_profile").equipped_ground_mount_id == &"mount_lion", "princess 2 ground mount restored")
	_assert(sm.get("current_mounts_profile").equipped_flying_mount_id == &"mount_dragon", "princess 2 sky mount restored")

	# Explicit path arguments still work independently
	var explicit_p_path: String = case_dir.path_join("explicit_profile.json")
	var explicit_p: PrincessProfile = PrincessProfile.new()
	explicit_p.princess_name = "Explicit Test"
	_assert(sm.call("save_profile", explicit_p, explicit_p_path) == OK, "explicit save_profile succeeded")
	_assert(bool(sm.call("has_saved_profile", explicit_p_path)), "explicit has_saved_profile returned true")
	var loaded_exp: PrincessProfile = sm.call("load_profile", explicit_p_path) as PrincessProfile
	_assert(loaded_exp.princess_name == "Explicit Test", "explicit load_profile round-tripped")

	sm.free()


func _test_delete_moves_folder_and_protects_last() -> void:
	var case_dir: String = _make_case_dir("delete_move")
	var sm: Node = _make_local_save_manager(case_dir)
	var id1: String = String(sm.call("get_active_character_id"))
	var c2: Dictionary = sm.call("create_character", "Princess Temp") as Dictionary
	var id2: String = String(c2["id"])
	_assert(String(sm.call("get_active_character_id")) == id2, "newly created princess is active")

	# Delete the active princess -> must move folder to characters_deleted/<id>_<timestamp>/ and activate id1
	var del_res: Dictionary = sm.call("delete_character", id2) as Dictionary
	_assert(bool(del_res.get("ok", false)), "delete active princess succeeded")
	_assert(bool(del_res.get("switched_active", false)), "deleting active switched active princess")
	_assert(String(sm.call("get_active_character_id")) == id1, "active switched to remaining princess")
	var moved_to: String = String(del_res.get("moved_to", ""))
	_assert(moved_to.find("characters_deleted") >= 0, "deleted folder moved under characters_deleted")
	_assert(DirAccess.dir_exists_absolute(moved_to), "moved deleted folder exists on disk")
	_assert(FileAccess.file_exists(moved_to.path_join("princess_profile.json")), "moved folder retains princess_profile.json")
	_assert(not DirAccess.dir_exists_absolute(case_dir.path_join("characters").path_join(id2)), "deleted folder removed from active characters dir")

	# Attempt to delete the last remaining princess -> must refuse!
	var last_del: Dictionary = sm.call("delete_character", id1) as Dictionary
	_assert(not bool(last_del.get("ok", false)), "deleting last remaining princess refused")
	_assert(DirAccess.dir_exists_absolute(case_dir.path_join("characters").path_join(id1)), "last remaining princess folder still intact")
	sm.free()


func _test_failed_writes_preserve_active_and_cleanup() -> void:
	var case_dir: String = _make_case_dir("failed_writes")
	var sm: Node = _make_local_save_manager(case_dir)
	var roster: CharacterRoster = sm.get("character_roster") as CharacterRoster
	var id1: String = roster.active_id
	var c2: Dictionary = sm.call("create_character", "Princess Second") as Dictionary
	_assert(bool(c2.get("ok", false)), "setup second princess succeeded")
	var id2: String = String(c2["id"])
	_assert(roster.active_id == id2, "second princess is active before failure tests")

	# 1a. Failing roster.json write during set_active_character keeps old active_id
	var roster_path: String = roster.get_roster_path()
	roster.set_write_override_for_test(func(p: String, d: Dictionary) -> Error:
		if p == roster_path:
			return ERR_FILE_CANT_WRITE
		return CharacterRoster.write_json_atomic(p, d)
	)
	var sw_err: Error = sm.call("switch_character", id1) as Error
	_assert(sw_err != OK, "switch_character fails when roster.json write fails")
	_assert(roster.active_id == id2, "active_id preserved after failed set_active_character")

	# 1b. Failing roster.json write during create_character removes only the newly created folder and keeps active_id
	var bad_create_roster: Dictionary = sm.call("create_character", "Princess Rolled Back") as Dictionary
	_assert(not bool(bad_create_roster.get("ok", false)), "create_character fails when roster.json write fails")
	_assert(roster.active_id == id2, "active_id preserved after failed create_character roster write")
	var folders_after_roster_fail: Array[Dictionary] = roster.list_characters()
	_assert(folders_after_roster_fail.size() == 2, "failed create_character removed the new folder and kept existing 2")
	_assert(DirAccess.dir_exists_absolute(roster.get_character_dir(id1)) and DirAccess.dir_exists_absolute(roster.get_character_dir(id2)), "existing princess folders intact after failed create")

	# 1c. Failing mid-create (mounts_profile.json) removes only the newly created folder and keeps active_id
	roster.set_write_override_for_test(func(p: String, d: Dictionary) -> Error:
		if p.ends_with(CharacterRoster.MOUNTS_PROFILE_FILE_NAME):
			return ERR_FILE_CANT_WRITE
		return CharacterRoster.write_json_atomic(p, d)
	)
	var bad_create_mid: Dictionary = sm.call("create_character", "Princess Halfway") as Dictionary
	_assert(not bool(bad_create_mid.get("ok", false)), "create_character fails when mounts_profile.json write fails")
	_assert(roster.active_id == id2, "active_id preserved after halfway create_character failure")
	_assert(roster.list_characters().size() == 2, "halfway create_character cleaned up only the new folder")
	roster.set_write_override_for_test(Callable())
	sm.free()


func _test_atomic_writes_corrupt_backup_and_unreadable_meta() -> void:
	var case_dir: String = _make_case_dir("atomic_and_corrupt")
	var sm: Node = _make_local_save_manager(case_dir)
	var roster: CharacterRoster = sm.get("character_roster") as CharacterRoster
	var cid: String = roster.active_id

	# 2a. Atomic saves leave no .tmp files for default and explicit paths
	var prof: PrincessProfile = sm.get("current_profile") as PrincessProfile
	prof.princess_name = "Princess Atomic"
	_assert(sm.call("save_profile", prof) == OK, "atomic save_profile default path")
	var mprof: MountsProfile = sm.get("current_mounts_profile") as MountsProfile
	mprof.equipped_ground_mount_id = &"mount_kirin"
	_assert(sm.call("save_mounts_profile", mprof) == OK, "atomic save_mounts_profile default path")
	var exp_p: String = case_dir.path_join("exp_profile.json")
	var exp_m: String = case_dir.path_join("exp_mounts.json")
	_assert(sm.call("save_profile", prof, exp_p) == OK, "atomic save_profile explicit path")
	_assert(sm.call("save_mounts_profile", mprof, exp_m) == OK, "atomic save_mounts_profile explicit path")
	_assert(not FileAccess.file_exists(roster.get_profile_path_for(cid) + ".tmp"), "no leftover .tmp for active princess_profile.json")
	_assert(not FileAccess.file_exists(roster.get_mounts_path_for(cid) + ".tmp"), "no leftover .tmp for active mounts_profile.json")
	_assert(not FileAccess.file_exists(roster.get_roster_path() + ".tmp"), "no leftover .tmp for roster.json")
	_assert(not FileAccess.file_exists(roster.get_character_meta_path(cid) + ".tmp"), "no leftover .tmp for character.json")
	_assert(not FileAccess.file_exists(exp_p + ".tmp"), "no leftover .tmp for explicit princess_profile.json")
	_assert(not FileAccess.file_exists(exp_m + ".tmp"), "no leftover .tmp for explicit mounts_profile.json")

	# 2b. Corrupt save files copy once to <file>.corrupt and never overwrite an existing .corrupt
	var p_path: String = roster.get_profile_path_for(cid)
	var first_bad: String = "{not valid json #1"
	var f1: FileAccess = FileAccess.open(p_path, FileAccess.WRITE)
	f1.store_string(first_bad)
	f1.close()
	var fallback_p: PrincessProfile = sm.call("load_profile") as PrincessProfile
	_assert(fallback_p.princess_name == "Princess Aurelia", "corrupt princess_profile.json falls back to default")
	var p_corrupt: String = p_path + ".corrupt"
	_assert(FileAccess.file_exists(p_corrupt), "corrupt princess_profile.json copied to .corrupt")
	_assert(_read_bytes(p_corrupt) == first_bad.to_utf8_buffer(), ".corrupt matches first broken bytes")

	# Overwrite with a second broken payload and load again -> existing .corrupt must NOT be overwritten
	var second_bad: String = "{not valid json #2"
	var f2: FileAccess = FileAccess.open(p_path, FileAccess.WRITE)
	f2.store_string(second_bad)
	f2.close()
	sm.call("load_profile")
	_assert(_read_bytes(p_corrupt) == first_bad.to_utf8_buffer(), "existing .corrupt is never overwritten on later parse failure")

	# Same for mounts_profile.json
	var m_path: String = roster.get_mounts_path_for(cid)
	var bad_mounts: String = "[[[broken mounts"
	var fm: FileAccess = FileAccess.open(m_path, FileAccess.WRITE)
	fm.store_string(bad_mounts)
	fm.close()
	var fallback_m: MountsProfile = sm.call("load_mounts_profile") as MountsProfile
	_assert(fallback_m.equipped_ground_mount_id == &"mount_horse", "corrupt mounts_profile.json falls back to default")
	_assert(_read_bytes(m_path + ".corrupt") == bad_mounts.to_utf8_buffer(), "corrupt mounts_profile.json copied to .corrupt")
	sm.free()

	# 2c. In _load_or_recover_roster, treat an unreadable character.json like a missing one
	var meta_case: String = _make_case_dir("unreadable_meta_cutoff")
	var leg_prof: PrincessProfile = PrincessProfile.new()
	leg_prof.princess_name = "Princess Rescued"
	_write_json(meta_case.path_join("princess_profile.json"), leg_prof.to_dict())
	var lone_dir: String = meta_case.path_join("characters").path_join("princess_1")
	DirAccess.make_dir_recursive_absolute(lone_dir)
	var meta_path: String = lone_dir.path_join("character.json")
	var bad_meta: String = "{corrupt meta"
	var fmeta: FileAccess = FileAccess.open(meta_path, FileAccess.WRITE)
	fmeta.store_string(bad_meta)
	fmeta.close()

	var sm_meta: Node = _make_local_save_manager(meta_case)
	_assert(_read_bytes(meta_path + ".corrupt") == bad_meta.to_utf8_buffer(), "unreadable character.json backed up to .corrupt")
	_assert(String(sm_meta.get("current_profile").princess_name) == "Princess Rescued", "unreadable character.json on lone cutoff folder treated as missing and imported legacy")
	var repaired_meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	_assert(repaired_meta is Dictionary and String((repaired_meta as Dictionary).get("id", "")) == "princess_1", "unreadable character.json rewritten with valid metadata")
	sm_meta.free()


func _test_standard_creation_unfinished_cancel_and_rules() -> void:
	var case_dir: String = _make_case_dir("standard_wizard_and_rules")
	var sm: Node = _make_local_save_manager(case_dir)
	var free_id: String = String(sm.call("get_active_character_id"))
	_assert(String(sm.call("get_active_character_mode")) == "free", "initial princess is free mode")

	# 1. Start creating an unfinished Standard princess, quit mid-way (simulated by new SaveManager)
	var start_res: Dictionary = sm.call("begin_new_character_creation", "Princess Clara", "standard", free_id) as Dictionary
	_assert(bool(start_res.get("ok", false)), "begin_new_character_creation succeeded")
	var std_id: String = String(start_res.get("id", ""))
	_assert(std_id != free_id, "unfinished standard princess has distinct id")
	_assert(sm.call("update_character_meta", std_id, {"creation_step": 4, "castle": "tower"}) == OK, "update unfinished step to 4")

	# Verify starter outfit for Standard princess is base-only
	var init_prof: PrincessProfile = sm.get("current_profile") as PrincessProfile
	for sk: String in GarmentData.SLOT_KEYS:
		var eq_id: StringName = init_prof.get_equipped_item(sk)
		if not eq_id.is_empty() and eq_id != &"none":
			_assert(OutfitTiers.tier_of(String(eq_id)) == "base", "Standard starter slot %s (%s) is base tier" % [sk, String(eq_id)])

	# Force roster.json to point to the unfinished princess to verify startup NEVER treats unfinished as ready
	var roster_path: String = case_dir.path_join("characters").path_join("roster.json")
	_write_json(roster_path, {"version": 1, "active_id": std_id})
	sm.free()

	# Simulated restart: active must revert to finished free_id, while std_id remains unfinished at step 4
	var sm_restart: Node = _make_local_save_manager(case_dir)
	_assert(String(sm_restart.call("get_active_character_id")) == free_id, "startup never activates an unfinished princess")
	var entries_after_restart: Array[Dictionary] = sm_restart.call("list_characters") as Array[Dictionary]
	var found_unfin: Dictionary = {}
	for e: Dictionary in entries_after_restart:
		if String(e.get("id", "")) == std_id:
			found_unfin = e
	_assert(not found_unfin.is_empty(), "unfinished princess survived restart")
	_assert(not bool(found_unfin.get("finished", true)), "unfinished flag survived restart")
	_assert(int(found_unfin.get("creation_step", 0)) == 4, "saved creation_step (4) survived restart")
	_assert(String(found_unfin.get("castle", "")) == "tower", "draft castle survived restart")

	# 2. set_active_character refuses unfinished ids; exit_creation_wizard restores a finished princess even on failure
	_assert(sm_restart.call("switch_character", std_id) != OK, "set_active_character refuses unfinished id")
	_assert(String(sm_restart.call("get_active_character_id")) == free_id, "active_id unchanged after refusing unfinished id")

	var res_resume: Dictionary = sm_restart.call("resume_unfinished_character", std_id) as Dictionary
	_assert(bool(res_resume.get("ok", false)), "resume_unfinished_character succeeded")
	_assert(String(sm_restart.call("get_active_character_id")) == std_id, "resume activates unfinished princess in wizard")

	# Leaving wizard via Back when preferred id is missing or roster write fails must still leave a finished princess active
	var roster_ref: CharacterRoster = sm_restart.get("character_roster") as CharacterRoster
	var roster_file_path: String = roster_ref.get_roster_path()
	roster_ref.set_write_override_for_test(func(p: String, d: Dictionary) -> Error:
		if p == roster_file_path:
			return ERR_FILE_CANT_WRITE
		return CharacterRoster.write_json_atomic(p, d)
	)
	sm_restart.call("exit_creation_wizard", "nonexistent_id")
	_assert(String(sm_restart.call("get_active_character_id")) == free_id, "exit_creation_wizard falls back to finished princess even when preferred missing and roster write fails")
	roster_ref.set_write_override_for_test(Callable())

	# 2b. finish_character_creation writes mounts and roster first, "finished": true last
	_assert(bool((sm_restart.call("resume_unfinished_character", std_id) as Dictionary).get("ok", false)), "re-resume unfinished princess for finish failure checks")
	roster_ref.set_write_override_for_test(func(p: String, d: Dictionary) -> Error:
		if p == roster_file_path:
			return ERR_FILE_CANT_WRITE
		return CharacterRoster.write_json_atomic(p, d)
	)
	_assert(sm_restart.call("finish_character_creation", std_id, "tower", "mount_unicorn", "mount_griffin") != OK, "finish fails when roster write fails")
	_assert(not roster_ref.is_character_finished(std_id), "failed roster write leaves princess unfinished")

	var std_meta_path: String = roster_ref.get_character_meta_path(std_id)
	roster_ref.set_write_override_for_test(func(p: String, d: Dictionary) -> Error:
		if p == std_meta_path:
			return ERR_FILE_CANT_WRITE
		return CharacterRoster.write_json_atomic(p, d)
	)
	_assert(sm_restart.call("finish_character_creation", std_id, "tower", "mount_unicorn", "mount_griffin") != OK, "finish fails when character.json write fails")
	_assert(not roster_ref.is_character_finished(std_id), "failed character.json write leaves princess unfinished")
	roster_ref.set_write_override_for_test(Callable())

	# Now let finish succeed
	_assert(sm_restart.call("finish_character_creation", std_id, "tower", "mount_unicorn", "mount_griffin") == OK, "finish_character_creation succeeded")
	_assert(String(sm_restart.call("get_active_character_id")) == std_id, "finished Standard princess is now active")
	_assert(bool(sm_restart.call("is_standard_mode")), "active character is in standard mode")
	var fin_entry: Dictionary = roster_ref.get_active_character()
	_assert(bool(fin_entry.get("finished", false)), "finished flag is true after finish")
	_assert(String(fin_entry.get("castle", "")) == "tower", "castle stored in character.json")
	var owned: Array[String] = sm_restart.call("get_owned_mounts") as Array[String]
	_assert(owned.size() == 2 and owned.has("mount_unicorn") and owned.has("mount_griffin"), "owned_mounts stored in character.json")

	# cancel_unfinished_character must refuse a finished princess
	var cancel_fin_res: Dictionary = sm_restart.call("cancel_unfinished_character", std_id, free_id) as Dictionary
	_assert(not bool(cancel_fin_res.get("ok", false)), "cancel_unfinished_character refuses a finished princess")
	_assert(DirAccess.dir_exists_absolute(roster_ref.get_character_dir(std_id)), "finished princess folder untouched after refused cancel")
	_assert(String(sm_restart.call("get_active_character_id")) == std_id, "finished princess remains active after refused cancel")

	# 3. Standard wardrobe rule: base allowed, non-base NOT written, slot keeps last saved (or empty), memory matches disk
	var std_prof: PrincessProfile = sm_restart.get("current_profile") as PrincessProfile
	std_prof.set_equipped_item("HAT", &"hat_09a_french_ribbon_beret") # base
	std_prof.set_equipped_item("MID_TOP", &"mid_09a_underbust_leather_cincher") # base corset
	std_prof.set_equipped_item("CROWN", &"crown_01a_sovereign_imperial") # gold (locked)
	std_prof.set_equipped_item("SHOES", &"shoe_02a_valkyrie_winged_sabatons") # gold (locked; previous was base shoe_03b)
	std_prof.under_top_style = 3 # underwear is base/free
	std_prof.hair_root_color = Color(0.2, 0.4, 0.8, 1.0) # colors/hair free
	_assert(sm_restart.call("save_profile", std_prof) == OK, "save_profile in Standard mode succeeded")
	var rejected_w: Array[String] = sm_restart.get("last_unsaved_wardrobe_ids") as Array[String]
	_assert(rejected_w.has("crown_01a_sovereign_imperial") and rejected_w.has("shoe_02a_valkyrie_winged_sabatons"), "rejected non-base items reported")
	_assert(std_prof.get_equipped_item("HAT") == &"hat_09a_french_ribbon_beret", "base hat kept in memory")
	_assert(std_prof.get_equipped_item("MID_TOP") == &"mid_09a_underbust_leather_cincher", "base corset kept in memory")
	_assert(std_prof.get_equipped_item("CROWN") == &"", "locked crown reverted to empty in memory")
	_assert(std_prof.get_equipped_item("SHOES") == &"shoe_03b_jewel_maryjane_pumps", "locked shoes reverted to last saved base shoe in memory")
	var reloaded_std: PrincessProfile = sm_restart.call("load_profile") as PrincessProfile
	_assert(reloaded_std.get_equipped_item("HAT") == &"hat_09a_french_ribbon_beret", "base hat persisted to disk")
	_assert(reloaded_std.get_equipped_item("MID_TOP") == &"mid_09a_underbust_leather_cincher", "base corset persisted to disk")
	_assert(reloaded_std.get_equipped_item("CROWN") == &"", "locked crown NOT written to disk")
	_assert(reloaded_std.get_equipped_item("SHOES") == &"shoe_03b_jewel_maryjane_pumps", "last saved base shoe preserved on disk")
	_assert(reloaded_std.under_top_style == 3, "underwear changes saved in Standard mode")
	_assert(reloaded_std.hair_root_color.is_equal_approx(Color(0.2, 0.4, 0.8, 1.0)), "hair color saved in Standard mode")

	# 3b. Trying on a locked dress clears INNER_TOP and MID_TOP; saving must restore saved base top, corset, and bottom
	reloaded_std.set_equipped_item("BOTTOM", &"dress_01a_rose_court_ballgown") # gold (locked dress)
	_assert(reloaded_std.get_equipped_item("INNER_TOP") == &"" and reloaded_std.get_equipped_item("MID_TOP") == &"", "trying on locked dress cleared INNER_TOP and MID_TOP")
	_assert(sm_restart.call("save_profile", reloaded_std) == OK, "save_profile after trying on locked dress succeeded")
	_assert((sm_restart.get("last_unsaved_wardrobe_ids") as Array[String]).has("dress_01a_rose_court_ballgown"), "locked dress reported as unsaved")
	_assert(reloaded_std.get_equipped_item("BOTTOM") == &"bottom_12b_sleek_riding_leggings", "locked dress reverted to saved base bottom in memory")
	_assert(reloaded_std.get_equipped_item("INNER_TOP") == &"inner_11a_tiefront_puff_crop", "saved base INNER_TOP restored in memory after locked dress rejected")
	_assert(reloaded_std.get_equipped_item("MID_TOP") == &"mid_09a_underbust_leather_cincher", "saved base MID_TOP corset restored in memory after locked dress rejected")
	var reloaded_after_dress: PrincessProfile = sm_restart.call("load_profile") as PrincessProfile
	_assert(reloaded_after_dress.get_equipped_item("BOTTOM") == &"bottom_12b_sleek_riding_leggings", "saved base bottom preserved on disk")
	_assert(reloaded_after_dress.get_equipped_item("INNER_TOP") == &"inner_11a_tiefront_puff_crop", "saved base INNER_TOP preserved on disk")
	_assert(reloaded_after_dress.get_equipped_item("MID_TOP") == &"mid_09a_underbust_leather_cincher", "saved base MID_TOP corset preserved on disk")

	# 4. Standard mounts rule: only owned mounts can be owned/saved; unowned are rejected & reverted
	_assert(bool(sm_restart.call("is_mount_owned", &"mount_unicorn")), "chosen ground mount is owned")
	_assert(bool(sm_restart.call("is_mount_owned", &"mount_griffin")), "chosen flying mount is owned")
	_assert(not bool(sm_restart.call("is_mount_owned", &"mount_lion")), "unowned ground mount is locked")
	_assert(not bool(sm_restart.call("is_mount_owned", &"mount_dragon")), "unowned flying mount is locked")
	var std_mounts: MountsProfile = sm_restart.get("current_mounts_profile") as MountsProfile
	std_mounts.equipped_ground_mount_id = &"mount_lion"
	std_mounts.equipped_flying_mount_id = &"mount_dragon"
	_assert(sm_restart.call("save_mounts_profile", std_mounts) == OK, "save_mounts_profile in Standard mode succeeded")
	var rejected_m: Array[String] = sm_restart.get("last_unsaved_mount_ids") as Array[String]
	_assert(rejected_m.has("mount_lion") and rejected_m.has("mount_dragon"), "unowned mounts reported as unsaved")
	_assert(std_mounts.equipped_ground_mount_id == &"mount_unicorn", "in-memory ground mount reverted to owned")
	_assert(std_mounts.equipped_flying_mount_id == &"mount_griffin", "in-memory flying mount reverted to owned")
	var reloaded_m: MountsProfile = sm_restart.call("load_mounts_profile") as MountsProfile
	_assert(reloaded_m.equipped_ground_mount_id == &"mount_unicorn", "unowned ground mount NOT written to disk")
	_assert(reloaded_m.equipped_flying_mount_id == &"mount_griffin", "unowned flying mount NOT written to disk")

	# 5. Free mode: non-base wardrobe and any mount ARE written without restriction
	_assert(sm_restart.call("switch_character", free_id) == OK, "switch to free princess")
	_assert(not bool(sm_restart.call("is_standard_mode")), "free princess is not standard mode")
	_assert(bool(sm_restart.call("is_mount_owned", &"mount_dragon")), "free princess owns all mounts")
	var free_prof: PrincessProfile = sm_restart.get("current_profile") as PrincessProfile
	free_prof.set_equipped_item("CROWN", &"crown_01a_sovereign_imperial")
	_assert(sm_restart.call("save_profile", free_prof) == OK, "save_profile in Free mode succeeded")
	_assert((sm_restart.get("last_unsaved_wardrobe_ids") as Array).is_empty(), "Free mode rejects no wardrobe items")
	var reloaded_free: PrincessProfile = sm_restart.call("load_profile") as PrincessProfile
	_assert(reloaded_free.get_equipped_item("CROWN") == &"crown_01a_sovereign_imperial", "Free mode writes non-base piece to disk")
	var free_mounts: MountsProfile = sm_restart.get("current_mounts_profile") as MountsProfile
	free_mounts.equipped_ground_mount_id = &"mount_lion"
	free_mounts.equipped_flying_mount_id = &"mount_dragon"
	_assert(sm_restart.call("save_mounts_profile", free_mounts) == OK, "save_mounts_profile in Free mode succeeded")
	var reloaded_fm: MountsProfile = sm_restart.call("load_mounts_profile") as MountsProfile
	_assert(reloaded_fm.equipped_ground_mount_id == &"mount_lion" and reloaded_fm.equipped_flying_mount_id == &"mount_dragon", "Free mode writes any mount")

	# 6. Cancel unfinished princess prefers current previous_active_id over stale disk value and moves folder to characters_deleted
	var cancel_start: Dictionary = sm_restart.call("begin_new_character_creation", "Princess Cancelled", "standard", free_id) as Dictionary
	_assert(bool(cancel_start.get("ok", false)), "begin second unfinished princess for cancel test")
	var cancel_id: String = String(cancel_start.get("id", ""))
	# Failed cancel (missing id) while unfinished is active must still restore a finished princess
	var bad_cancel: Dictionary = sm_restart.call("cancel_unfinished_character", "missing_princess_id", std_id) as Dictionary
	_assert(not bool(bad_cancel.get("ok", false)), "cancel of missing id reports failure")
	_assert(String(sm_restart.call("get_active_character_id")) == std_id, "failed cancel still restores finished princess")
	_assert(bool((sm_restart.call("resume_unfinished_character", cancel_id) as Dictionary).get("ok", false)), "resume unfinished princess before real cancel")
	var cancel_res: Dictionary = sm_restart.call("cancel_unfinished_character", cancel_id, std_id) as Dictionary
	_assert(bool(cancel_res.get("ok", false)), "cancel_unfinished_character succeeded")
	_assert(String(sm_restart.call("get_active_character_id")) == std_id, "cancel restored current finished princess over stale disk previous_active_id")
	_assert(String(cancel_res.get("moved_to", "")).find("characters_deleted") >= 0, "cancelled princess moved to characters_deleted")
	_assert(not DirAccess.dir_exists_absolute(case_dir.path_join("characters").path_join(cancel_id)), "cancelled princess removed from characters dir")
	sm_restart.free()


func _test_creation_wizard_scene_loads() -> void:
	for cid: String in ["palace", "tower", "cottage"]:
		var tex: Texture2D = load("res://scenes/ui/art/castles/castle_%s.jpg" % cid) as Texture2D
		_assert(tex != null, "castle_%s.jpg loads as Texture2D" % cid)
	var packed: PackedScene = ResourceLoader.load(CREATION_WIZARD_SCENE) as PackedScene
	_assert(packed != null, "princess_creation_wizard.tscn loads as PackedScene")
	if packed == null:
		return
	var inst: Node = packed.instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame
	_assert(is_instance_valid(inst), "princess_creation_wizard.tscn instantiated cleanly")
	inst.queue_free()
	await process_frame


func _test_character_list_scene_loads() -> void:
	var packed: PackedScene = ResourceLoader.load(CHARACTER_LIST_SCENE) as PackedScene
	_assert(packed != null, "character_list.tscn loads as PackedScene")
	if packed == null:
		return
	var inst: Node = packed.instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame
	_assert(is_instance_valid(inst), "character_list.tscn instantiated cleanly")
	inst.queue_free()
	await process_frame


func _remove_dir_recursive(path: String) -> void:
	var dir: DirAccess = DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var full: String = path.path_join(entry)
			if dir.current_is_dir():
				_remove_dir_recursive(full)
			else:
				DirAccess.remove_absolute(full)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)
