extends Node

const PROFILE_PATH: String = "user://princess_profile.json"
const MOUNTS_PROFILE_PATH: String = "user://mounts_profile.json"
const GAMEPLAY_SETTINGS_PATH: String = "user://gameplay_settings.json"

signal profile_saved(profile: PrincessProfile)
signal profile_loaded(profile: PrincessProfile)
signal mounts_profile_saved(profile: MountsProfile)
signal mounts_profile_loaded(profile: MountsProfile)
signal gameplay_settings_changed()
signal active_character_changed(character_id: String)

var character_roster: CharacterRoster = CharacterRoster.new()
var current_profile: PrincessProfile = PrincessProfile.new()
var current_mounts_profile: MountsProfile = MountsProfile.new()
var active_atmosphere_id: String = "royal_rose_garden"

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


func _reload_active_character(emit_character_signal: bool = true) -> void:
	load_profile()
	load_mounts_profile()
	if emit_character_signal:
		active_character_changed.emit(character_roster.active_id)


func has_saved_profile(path: String = "") -> bool:
	var target_path: String = character_roster.get_read_profile_path() if path.is_empty() else path
	return FileAccess.file_exists(target_path)


func save_profile(profile: PrincessProfile = current_profile, path: String = "") -> Error:
	if profile == null:
		return ERR_INVALID_PARAMETER
	if profile == current_profile and not active_atmosphere_id.is_empty():
		profile.preferred_atmosphere_id = active_atmosphere_id
	current_profile = profile
	var use_active: bool = path.is_empty()
	var target_path: String = character_roster.get_write_profile_path() if use_active else path
	var write_err: Error = CharacterRoster.write_json_atomic(target_path, profile.to_dict())
	if write_err != OK:
		return write_err
	if use_active:
		character_roster.mark_profile_written_for_active()
	profile_saved.emit(current_profile)
	return OK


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
	current_mounts_profile = profile
	var use_active: bool = path.is_empty()
	var target_path: String = character_roster.get_write_mounts_path() if use_active else path
	var write_err: Error = CharacterRoster.write_json_atomic(target_path, profile.to_dict())
	if write_err != OK:
		return write_err
	if use_active:
		character_roster.mark_mounts_written_for_active()
	mounts_profile_saved.emit(current_mounts_profile)
	return OK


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
	if save_now:
		save_gameplay_settings(path)
	else:
		gameplay_settings_changed.emit()
