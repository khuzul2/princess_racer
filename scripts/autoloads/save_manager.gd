extends Node

const PROFILE_PATH: String = "user://princess_profile.json"
const MOUNTS_PROFILE_PATH: String = "user://mounts_profile.json"
const GAMEPLAY_SETTINGS_PATH: String = "user://gameplay_settings.json"
const GROUND_MOUNT_IDS_ALL: PackedStringArray = ["mount_pony", "mount_horse", "mount_unicorn", "mount_kirin", "mount_lion"]
const FLYING_MOUNT_IDS_ALL: PackedStringArray = ["mount_pegasus", "mount_griffin", "mount_wyvern", "mount_alicorn", "mount_dragon"]

signal profile_saved(profile: PrincessProfile)
signal profile_loaded(profile: PrincessProfile)
signal mounts_profile_saved(profile: MountsProfile)
signal mounts_profile_loaded(profile: MountsProfile)
signal progression_changed(progression: Progression)
signal gameplay_settings_changed()
signal active_character_changed(character_id: String)

var character_roster: CharacterRoster = CharacterRoster.new()
var current_profile: PrincessProfile = PrincessProfile.new()
var current_mounts_profile: MountsProfile = MountsProfile.new()
var current_progression: Progression = Progression.new()
var active_atmosphere_id: String = "royal_rose_garden"
var last_unsaved_wardrobe_ids: Array[String] = []
var last_unsaved_mount_ids: Array[String] = []
var creation_wizard_state: Dictionary = {}

# Gameplay, Flight & Accessibility Settings (architecture.md §6)
var flight_wind_assist: bool = true
var flight_steady_camera: bool = false
var flight_invert_pitch: bool = false
var flight_control_mode: int = 0 # 0 = Option F1 Skyriding (Default), 1 = Option F2 Arcade Horizon, 2 = Option F3 Hybrid Cruise+Hover
var bow_aim_mode: int = 0 # 0 = Option A1 Over-Shoulder + Exact Aim (Default), 1 = Option A2 First-Person ADS, 2 = Option A3 Over-Shoulder + 3D Arc
var melee_lock_mode: int = 0 # 0 = Option L1 Dual Hard-Lock + Auto Soft-Lock (Default), 1 = Option L2 Pure Smart Soft-Lock, 2 = Option L3 Focus-Cam + Camera Facing
var auto_gallop_assist: bool = false
var camera_shake_enabled: bool = true
var mouse_steers_mount: bool = false
var race_guide_enabled: bool = false
var race_rail_assist_enabled: bool = false
var castle_lighting_preset: String = ""


func _ready() -> void:
	character_roster.ensure_initialized()
	_reload_active_character(false)
	load_gameplay_settings()


func set_roster_base_dir(base_dir: String) -> void:
	character_roster = CharacterRoster.new(base_dir)
	character_roster.ensure_initialized()
	_reload_active_character(true)


func get_active_character_id() -> String:
	character_roster.ensure_initialized()
	return character_roster.active_id


func list_characters() -> Array[Dictionary]:
	return character_roster.list_characters()


func create_character(princess_name: String, mode: String = CharacterRoster.DEFAULT_MODE) -> Dictionary:
	var result: Dictionary = character_roster.create_character(princess_name, mode)
	if bool(result.get("ok", false)):
		_reload_active_character(true)
	return result


func switch_character(character_id: String) -> Error:
	var err: Error = character_roster.set_active_character(character_id)
	if err != OK:
		return err
	_reload_active_character(true)
	return OK


func delete_character(character_id: String) -> Dictionary:
	var result: Dictionary = character_roster.delete_character(character_id)
	if bool(result.get("ok", false)) and bool(result.get("switched_active", false)):
		_reload_active_character(true)
	return result


func get_active_character_mode() -> String:
	return character_roster.get_active_mode()


func is_standard_mode() -> bool:
	return character_roster.is_active_standard_mode()


func get_owned_mounts() -> Array[String]:
	character_roster.ensure_initialized()
	return character_roster.get_owned_mounts_for(character_roster.active_id)


func is_mount_owned(mount_id: StringName) -> bool:
	character_roster.ensure_initialized()
	return character_roster.is_mount_owned_for(character_roster.active_id, mount_id)


func get_open_wardrobe_tiers() -> PackedStringArray:
	if current_progression == null:
		load_progression()
	return current_progression.open_tiers()


func should_show_wardrobe_locks() -> bool:
	if is_standard_mode():
		return true
	if current_progression == null:
		load_progression()
	return current_progression.show_standard_locks


func is_wardrobe_item_allowed(item_id: StringName) -> bool:
	if item_id.is_empty() or item_id == &"none":
		return true
	if not is_standard_mode():
		return true
	return get_open_wardrobe_tiers().has(OutfitTiers.tier_of(String(item_id)))


func format_unsaved_wardrobe_toast(ids: Array[String]) -> String:
	if ids.is_empty():
		return ""
	var wdb: Node = get_node_or_null("/root/WardrobeDB") if is_inside_tree() else null
	var names: Array[String] = []
	for raw_id: String in ids:
		var label: String = raw_id
		if wdb != null and wdb.has_method("get_garment"):
			var g: Variant = wdb.call("get_garment", StringName(raw_id))
			if g is Resource and not String((g as Resource).get("display_name")).strip_edges().is_empty():
				label = String((g as Resource).get("display_name")).strip_edges()
		names.append(label)
	if names.size() <= 2:
		return "Not saved (locked): %s" % ", ".join(names)
	return "Not saved (locked): %s, %s (+%d more)" % [names[0], names[1], names.size() - 2]


func is_creation_wizard_active() -> bool:
	return bool(creation_wizard_state.get("active", false))


func clear_creation_wizard_state() -> void:
	creation_wizard_state = {}


func begin_new_character_creation(princess_name: String, mode: String, previous_active_id: String = "") -> Dictionary:
	var prev_id: String = previous_active_id if not previous_active_id.is_empty() else get_active_character_id()
	var result: Dictionary = character_roster.create_character(princess_name, mode, true, 2, prev_id)
	if bool(result.get("ok", false)):
		_reload_active_character(true)
	return result


func resume_unfinished_character(char_id: String) -> Dictionary:
	var err: Error = character_roster.begin_editing_unfinished_character(char_id)
	if err != OK:
		return {"ok": false, "error": "Could not resume princess (error %d)." % err}
	_reload_active_character(true)
	return {"ok": true, "entry": character_roster.get_active_character()}


func update_character_meta(char_id: String, updates: Dictionary) -> Error:
	return character_roster.update_character_meta(char_id, updates)


func finish_character_creation(char_id: String, castle_id: String, ground_mount_id: String, flying_mount_id: String) -> Error:
	var err: Error = character_roster.finish_character_creation(char_id, castle_id, ground_mount_id, flying_mount_id)
	if err != OK:
		return err
	clear_creation_wizard_state()
	_reload_active_character(true)
	return OK


func exit_creation_wizard(preferred_active_id: String = "") -> String:
	clear_creation_wizard_state()
	var resolved: String = character_roster.restore_finished_active_character(preferred_active_id)
	_reload_active_character(true)
	return resolved


func cancel_unfinished_character(char_id: String, fallback_previous_id: String = "") -> Dictionary:
	var before_id: String = character_roster.active_id
	var result: Dictionary = character_roster.cancel_unfinished_character(char_id, fallback_previous_id)
	if bool(result.get("ok", false)) or character_roster.active_id != before_id:
		clear_creation_wizard_state()
		_reload_active_character(true)
	elif not character_roster.is_character_finished(character_roster.active_id):
		exit_creation_wizard(fallback_previous_id)
	return result


func _reload_active_character(emit_character_signal: bool = true) -> void:
	load_profile()
	load_mounts_profile()
	load_progression()
	if emit_character_signal:
		active_character_changed.emit(character_roster.active_id)


func load_progression(path: String = "") -> Progression:
	character_roster.ensure_initialized()
	var target_path: String = character_roster.get_progression_path_for(character_roster.active_id) if path.is_empty() else path
	var mode: String = get_active_character_mode()
	current_progression = Progression.load_from_file(target_path, mode)
	progression_changed.emit(current_progression)
	return current_progression


func save_progression(prog: Progression = current_progression, path: String = "") -> Error:
	if prog == null:
		return ERR_INVALID_PARAMETER
	character_roster.ensure_initialized()
	var target_path: String = character_roster.get_progression_path_for(character_roster.active_id) if path.is_empty() else path
	current_progression = prog
	var err: Error = prog.save_to_file(target_path)
	if err == OK:
		progression_changed.emit(current_progression)
	return err


func has_saved_profile(path: String = "") -> bool:
	var target_path: String = character_roster.get_read_profile_path() if path.is_empty() else path
	return FileAccess.file_exists(target_path)


func save_profile(profile: PrincessProfile = current_profile, path: String = "") -> Error:
	if profile == null:
		return ERR_INVALID_PARAMETER
	last_unsaved_wardrobe_ids.clear()
	if profile == current_profile and not active_atmosphere_id.is_empty():
		profile.preferred_atmosphere_id = active_atmosphere_id
	var use_active: bool = path.is_empty()
	var target_path: String = character_roster.get_write_profile_path() if use_active else path
	if use_active and is_standard_mode():
		_enforce_standard_wardrobe_on_save(profile, target_path)
	current_profile = profile
	var write_err: Error = CharacterRoster.write_json_atomic(target_path, profile.to_dict())
	if write_err != OK:
		return write_err
	if use_active:
		character_roster.mark_profile_written_for_active()
	profile_saved.emit(current_profile)
	return OK


func _enforce_standard_wardrobe_on_save(profile: PrincessProfile, target_path: String) -> void:
	var prev_profile: PrincessProfile = null
	if FileAccess.file_exists(target_path):
		var f: FileAccess = FileAccess.open(target_path, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				prev_profile = PrincessProfile.from_dict(parsed as Dictionary)
	var open_tiers: PackedStringArray = get_open_wardrobe_tiers()
	var restore_emptied_slots: Array[String] = []
	for sk: String in GarmentData.SLOT_KEYS:
		var eq_id: StringName = profile.get_equipped_item(sk)
		if eq_id.is_empty() or eq_id == &"none":
			continue
		if not open_tiers.has(OutfitTiers.tier_of(String(eq_id))):
			last_unsaved_wardrobe_ids.append(String(eq_id))
			if sk == "BOTTOM" and GarmentData.is_one_piece_id(eq_id):
				for cleared_sk: String in ["INNER_TOP", "MID_TOP"]:
					if not restore_emptied_slots.has(cleared_sk):
						restore_emptied_slots.append(cleared_sk)
			elif sk == "INNER_TOP" or sk == "MID_TOP":
				if prev_profile != null and GarmentData.is_one_piece_id(prev_profile.get_equipped_item("BOTTOM")):
					if not restore_emptied_slots.has("BOTTOM"):
						restore_emptied_slots.append("BOTTOM")
			var keep_id: StringName = &""
			if prev_profile != null:
				var prev_id: StringName = prev_profile.get_equipped_item(sk)
				if prev_id.is_empty() or prev_id == &"none" or open_tiers.has(OutfitTiers.tier_of(String(prev_id))):
					keep_id = prev_id
			profile.set_equipped_item(sk, keep_id)
	if prev_profile != null:
		for sk: String in restore_emptied_slots:
			var cur_id: StringName = profile.get_equipped_item(sk)
			if not cur_id.is_empty() and cur_id != &"none":
				continue
			if sk == "BOTTOM":
				var cur_inner: StringName = profile.get_equipped_item("INNER_TOP")
				var cur_mid: StringName = profile.get_equipped_item("MID_TOP")
				if (not cur_inner.is_empty() and cur_inner != &"none") or (not cur_mid.is_empty() and cur_mid != &"none"):
					continue
			elif (sk == "INNER_TOP" or sk == "MID_TOP") and GarmentData.is_one_piece_id(profile.get_equipped_item("BOTTOM")):
				continue
			var prev_id: StringName = prev_profile.get_equipped_item(sk)
			if not prev_id.is_empty() and prev_id != &"none" and open_tiers.has(OutfitTiers.tier_of(String(prev_id))):
				profile.set_equipped_item(sk, prev_id)


func load_profile(path: String = "") -> PrincessProfile:
	var target_path: String = character_roster.get_read_profile_path() if path.is_empty() else path
	if not FileAccess.file_exists(target_path):
		current_profile = PrincessProfile.new()
		active_atmosphere_id = current_profile.preferred_atmosphere_id if not current_profile.preferred_atmosphere_id.is_empty() else "royal_rose_garden"
		profile_loaded.emit(current_profile)
		return current_profile

	var file: FileAccess = FileAccess.open(target_path, FileAccess.READ)
	if file == null:
		current_profile = PrincessProfile.new()
		active_atmosphere_id = current_profile.preferred_atmosphere_id if not current_profile.preferred_atmosphere_id.is_empty() else "royal_rose_garden"
		profile_loaded.emit(current_profile)
		return current_profile

	var text: String = file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		current_profile = PrincessProfile.from_dict(parsed as Dictionary)
	else:
		CharacterRoster.backup_corrupt_file(target_path)
		push_warning("SaveManager: Failed to parse %s; falling back to default PrincessProfile." % target_path)
		current_profile = PrincessProfile.new()

	var wdb: Node = get_node_or_null("/root/WardrobeDB") if is_inside_tree() else null
	if current_profile != null and wdb != null:
		current_profile.sanitize_unknown_wardrobe_items(wdb)

	if current_profile != null and not current_profile.preferred_atmosphere_id.is_empty():
		active_atmosphere_id = current_profile.preferred_atmosphere_id
	else:
		active_atmosphere_id = "royal_rose_garden"
	profile_loaded.emit(current_profile)
	return current_profile


func set_active_atmosphere_id(atmo_id: String) -> void:
	var clean: String = atmo_id.strip_edges()
	if clean.is_empty():
		return
	active_atmosphere_id = clean
	if current_profile != null:
		current_profile.preferred_atmosphere_id = clean


func reset_profile() -> PrincessProfile:
	current_profile = PrincessProfile.new()
	if current_profile != null and not current_profile.preferred_atmosphere_id.is_empty():
		active_atmosphere_id = current_profile.preferred_atmosphere_id
	profile_loaded.emit(current_profile)
	return current_profile


func has_saved_mounts_profile(path: String = "") -> bool:
	var target_path: String = character_roster.get_read_mounts_path() if path.is_empty() else path
	return FileAccess.file_exists(target_path)


func save_mounts_profile(profile: MountsProfile = current_mounts_profile, path: String = "") -> Error:
	if profile == null:
		return ERR_INVALID_PARAMETER
	last_unsaved_mount_ids.clear()
	var use_active: bool = path.is_empty()
	var target_path: String = character_roster.get_write_mounts_path() if use_active else path
	if use_active and is_standard_mode():
		_enforce_standard_mounts_on_save(profile, target_path)
	current_mounts_profile = profile
	var write_err: Error = CharacterRoster.write_json_atomic(target_path, profile.to_dict())
	if write_err != OK:
		return write_err
	if use_active:
		character_roster.mark_mounts_written_for_active()
	mounts_profile_saved.emit(current_mounts_profile)
	return OK


func _enforce_standard_mounts_on_save(profile: MountsProfile, target_path: String) -> void:
	var owned: Array[String] = get_owned_mounts()
	var prev_mounts: MountsProfile = null
	if FileAccess.file_exists(target_path):
		var f: FileAccess = FileAccess.open(target_path, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				prev_mounts = MountsProfile.from_dict(parsed as Dictionary)

	var g_str: String = String(profile.equipped_ground_mount_id)
	if not owned.has(g_str):
		last_unsaved_mount_ids.append(g_str)
		var keep_g: StringName = &""
		if prev_mounts != null and owned.has(String(prev_mounts.equipped_ground_mount_id)):
			keep_g = prev_mounts.equipped_ground_mount_id
		else:
			for om: String in owned:
				if GROUND_MOUNT_IDS_ALL.has(om):
					keep_g = StringName(om)
					break
		if not keep_g.is_empty():
			profile.equipped_ground_mount_id = keep_g
		elif prev_mounts != null:
			profile.equipped_ground_mount_id = prev_mounts.equipped_ground_mount_id

	var f_str: String = String(profile.equipped_flying_mount_id)
	if not owned.has(f_str):
		last_unsaved_mount_ids.append(f_str)
		var keep_f: StringName = &""
		if prev_mounts != null and owned.has(String(prev_mounts.equipped_flying_mount_id)):
			keep_f = prev_mounts.equipped_flying_mount_id
		else:
			for om: String in owned:
				if FLYING_MOUNT_IDS_ALL.has(om):
					keep_f = StringName(om)
					break
		if not keep_f.is_empty():
			profile.equipped_flying_mount_id = keep_f
		elif prev_mounts != null:
			profile.equipped_flying_mount_id = prev_mounts.equipped_flying_mount_id

	var allowed_fly: Array[StringName] = []
	for om: String in owned:
		if FLYING_MOUNT_IDS_ALL.has(om):
			allowed_fly.append(StringName(om))
	profile.unlocked_flying_mount_ids = allowed_fly


func load_mounts_profile(path: String = "") -> MountsProfile:
	var target_path: String = character_roster.get_read_mounts_path() if path.is_empty() else path
	if not FileAccess.file_exists(target_path):
		current_mounts_profile = MountsProfile.new()
		mounts_profile_loaded.emit(current_mounts_profile)
		return current_mounts_profile

	var file: FileAccess = FileAccess.open(target_path, FileAccess.READ)
	if file == null:
		current_mounts_profile = MountsProfile.new()
		mounts_profile_loaded.emit(current_mounts_profile)
		return current_mounts_profile

	var text: String = file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		current_mounts_profile = MountsProfile.from_dict(parsed as Dictionary)
	else:
		CharacterRoster.backup_corrupt_file(target_path)
		push_warning("SaveManager: Failed to parse %s; falling back to default MountsProfile." % target_path)
		current_mounts_profile = MountsProfile.new()

	mounts_profile_loaded.emit(current_mounts_profile)
	return current_mounts_profile


func reset_mounts_profile() -> MountsProfile:
	current_mounts_profile = MountsProfile.new()
	mounts_profile_loaded.emit(current_mounts_profile)
	return current_mounts_profile


func has_unlocked_flying_mount() -> bool:
	return current_mounts_profile != null and not current_mounts_profile.unlocked_flying_mount_ids.is_empty()


func save_gameplay_settings(path: String = GAMEPLAY_SETTINGS_PATH) -> Error:
	var data: Dictionary = {
		"flight_wind_assist": flight_wind_assist,
		"flight_steady_camera": flight_steady_camera,
		"flight_invert_pitch": flight_invert_pitch,
		"flight_control_mode": flight_control_mode,
		"bow_aim_mode": bow_aim_mode,
		"melee_lock_mode": melee_lock_mode,
		"auto_gallop_assist": auto_gallop_assist,
		"camera_shake_enabled": camera_shake_enabled,
		"mouse_steers_mount": mouse_steers_mount,
		"race_guide_enabled": race_guide_enabled,
		"race_rail_assist_enabled": race_rail_assist_enabled,
		"castle_lighting_preset": castle_lighting_preset,
	}
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	gameplay_settings_changed.emit()
	return OK


func load_gameplay_settings(path: String = GAMEPLAY_SETTINGS_PATH) -> Error:
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		var d: Dictionary = parsed as Dictionary
		flight_wind_assist = bool(d.get("flight_wind_assist", true))
		flight_steady_camera = bool(d.get("flight_steady_camera", false))
		flight_invert_pitch = bool(d.get("flight_invert_pitch", false))
		flight_control_mode = clampi(int(d.get("flight_control_mode", 0)), 0, 2)
		bow_aim_mode = clampi(int(d.get("bow_aim_mode", 0)), 0, 2)
		melee_lock_mode = clampi(int(d.get("melee_lock_mode", 0)), 0, 2)
		auto_gallop_assist = bool(d.get("auto_gallop_assist", false))
		camera_shake_enabled = bool(d.get("camera_shake_enabled", true))
		mouse_steers_mount = bool(d.get("mouse_steers_mount", false))
		race_guide_enabled = bool(d.get("race_guide_enabled", false))
		race_rail_assist_enabled = bool(d.get("race_rail_assist_enabled", false))
		castle_lighting_preset = str(d.get("castle_lighting_preset", "")).strip_edges()
		gameplay_settings_changed.emit()
		return OK
	return ERR_PARSE_ERROR


func reset_gameplay_settings(save_now: bool = true, path: String = GAMEPLAY_SETTINGS_PATH) -> void:
	flight_wind_assist = true
	flight_steady_camera = false
	flight_invert_pitch = false
	flight_control_mode = 0
	bow_aim_mode = 0
	melee_lock_mode = 0
	auto_gallop_assist = false
	camera_shake_enabled = true
	mouse_steers_mount = false
	race_guide_enabled = false
	race_rail_assist_enabled = false
	castle_lighting_preset = ""
	if save_now:
		save_gameplay_settings(path)
	else:
		gameplay_settings_changed.emit()
