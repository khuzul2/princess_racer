class_name RaceStamina
extends RefCounted

## Race-only sprint stamina meter, drafting check, and pure rival sprint judgement.

const CONFIG_PATH: String = "res://data/racing/sprint_stamina.json"

const BUILTIN_DEFAULTS: Dictionary = {
	"sprint_seconds": 4.0,
	"refill_seconds": 14.0,
	"draft_refill_mult": 1.8,
	"draft_range_m": 12.0,
	"unlock_fraction": 0.25,
	"sprint_speed": null,
	"rival_engage_fill": 0.55,
	"rival_reserve_fill": 0.28,
	"rival_full_dump_fill": 0.92,
	"rival_cruise_stop_fill": 0.60,
	"rival_ahead_range_m": 22.0,
	"rival_behind_range_m": 14.0,
	"rival_final_stretch_m": 120.0,
	"rival_final_engage_fill": 0.30,
}

var mount_id: StringName = &""
var sprint_seconds: float = 4.0
var refill_seconds: float = 14.0
var draft_refill_mult: float = 1.8
var draft_range_m: float = 12.0
var unlock_fraction: float = 0.25
var sprint_speed: Variant = null

var rival_engage_fill: float = 0.55
var rival_reserve_fill: float = 0.28
var rival_full_dump_fill: float = 0.92
var rival_cruise_stop_fill: float = 0.60
var rival_ahead_range_m: float = 22.0
var rival_behind_range_m: float = 14.0
var rival_final_stretch_m: float = 120.0
var rival_final_engage_fill: float = 0.30

var fill: float = 1.0
var locked: bool = false
var drafting: bool = false
var sprinting: bool = false


func _init(p_mount_id: StringName = &"", config_path: String = CONFIG_PATH) -> void:
	configure_for_mount(p_mount_id, config_path)
	reset()


func configure_for_mount(p_mount_id: StringName = &"", config_path: String = CONFIG_PATH) -> void:
	mount_id = p_mount_id
	apply_config(load_config(p_mount_id, config_path))


func apply_config(cfg: Dictionary) -> void:
	sprint_seconds = maxf(0.1, float(cfg.get("sprint_seconds", BUILTIN_DEFAULTS["sprint_seconds"])))
	refill_seconds = maxf(0.1, float(cfg.get("refill_seconds", BUILTIN_DEFAULTS["refill_seconds"])))
	draft_refill_mult = maxf(1.0, float(cfg.get("draft_refill_mult", BUILTIN_DEFAULTS["draft_refill_mult"])))
	draft_range_m = maxf(0.0, float(cfg.get("draft_range_m", BUILTIN_DEFAULTS["draft_range_m"])))
	unlock_fraction = clampf(float(cfg.get("unlock_fraction", BUILTIN_DEFAULTS["unlock_fraction"])), 0.0, 1.0)
	var raw_sprint_speed: Variant = cfg.get("sprint_speed", null)
	sprint_speed = maxf(0.0, float(raw_sprint_speed)) if (raw_sprint_speed is float or raw_sprint_speed is int) else null

	rival_engage_fill = clampf(float(cfg.get("rival_engage_fill", BUILTIN_DEFAULTS["rival_engage_fill"])), 0.0, 1.0)
	rival_reserve_fill = clampf(float(cfg.get("rival_reserve_fill", BUILTIN_DEFAULTS["rival_reserve_fill"])), 0.0, 1.0)
	rival_full_dump_fill = clampf(float(cfg.get("rival_full_dump_fill", BUILTIN_DEFAULTS["rival_full_dump_fill"])), 0.0, 1.0)
	rival_cruise_stop_fill = clampf(float(cfg.get("rival_cruise_stop_fill", BUILTIN_DEFAULTS["rival_cruise_stop_fill"])), 0.0, 1.0)
	rival_ahead_range_m = maxf(0.0, float(cfg.get("rival_ahead_range_m", BUILTIN_DEFAULTS["rival_ahead_range_m"])))
	rival_behind_range_m = maxf(0.0, float(cfg.get("rival_behind_range_m", BUILTIN_DEFAULTS["rival_behind_range_m"])))
	rival_final_stretch_m = maxf(0.0, float(cfg.get("rival_final_stretch_m", BUILTIN_DEFAULTS["rival_final_stretch_m"])))
	rival_final_engage_fill = clampf(float(cfg.get("rival_final_engage_fill", BUILTIN_DEFAULTS["rival_final_engage_fill"])), 0.0, 1.0)


func reset() -> void:
	fill = 1.0
	locked = false
	drafting = false
	sprinting = false


func get_sprint_bonus_mps(top_speed_mps: float, signature_burst_bonus_mps: float, tune_accel_surge: float = 1.0) -> float:
	var target_sprint_speed: float = (
		float(sprint_speed)
		if (sprint_speed is float or sprint_speed is int)
		else (top_speed_mps + signature_burst_bonus_mps * tune_accel_surge)
	)
	return maxf(0.0, target_sprint_speed - top_speed_mps)


func step(delta: float, wants_sprint: bool) -> bool:
	if delta <= 0.0:
		return sprinting

	if wants_sprint and not locked and fill > 0.0:
		fill = maxf(0.0, fill - delta / sprint_seconds)
		if fill <= 1e-6:
			fill = 0.0
			locked = true
			sprinting = false
			return false
		sprinting = true
		return true

	sprinting = false
	var mult: float = draft_refill_mult if drafting else 1.0
	fill = minf(1.0, fill + (delta / refill_seconds) * mult)
	if fill >= 1.0 - 1e-6:
		fill = 1.0
	if locked and fill + 1e-6 >= unlock_fraction:
		locked = false
	return false


static func load_config(p_mount_id: StringName = &"", config_path: String = CONFIG_PATH) -> Dictionary:
	var merged: Dictionary = BUILTIN_DEFAULTS.duplicate()
	var root: Dictionary = {}
	if not config_path.is_empty() and FileAccess.file_exists(config_path):
		var f: FileAccess = FileAccess.open(config_path, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				root = parsed as Dictionary

	var defs: Variant = root.get("defaults", null)
	if defs is Dictionary:
		for k: Variant in (defs as Dictionary).keys():
			merged[k] = (defs as Dictionary)[k]

	var mid_str: String = String(p_mount_id)
	if not mid_str.is_empty():
		var m_stats: Dictionary = MountStats.get_stats(p_mount_id)
		if not m_stats.is_empty():
			if m_stats.has("sprint_mps"):
				merged["sprint_speed"] = float(m_stats["sprint_mps"])
			if m_stats.has("sprint_s"):
				merged["sprint_seconds"] = float(m_stats["sprint_s"])
			if m_stats.has("refill_s"):
				merged["refill_seconds"] = float(m_stats["refill_s"])

	var mounts: Variant = root.get("mounts", null)
	if not mid_str.is_empty() and mounts is Dictionary:
		var m_ovr: Variant = (mounts as Dictionary).get(mid_str, null)
		if m_ovr is Dictionary:
			for k: Variant in (m_ovr as Dictionary).keys():
				merged[k] = (m_ovr as Dictionary)[k]

	return merged


static func is_drafting(own_progress_m: float, other_progresses: Array, range_m: float) -> bool:
	if range_m <= 0.0:
		return false
	for p: Variant in other_progresses:
		var ahead: float = float(p) - own_progress_m
		if ahead > 0.0 and ahead <= range_m:
			return true
	return false


## Pure rival sprint judgement with hysteresis.
## Pass gap_ahead_m <= 0.0 or INF when no racer is ahead; same for gap_behind_m.
static func decide_rival_sprint(
	meter: RaceStamina,
	currently_sprinting: bool,
	gap_ahead_m: float,
	gap_behind_m: float,
	dist_to_finish_m: float
) -> bool:
	if meter == null or meter.locked or meter.fill <= 0.0:
		return false

	var f: float = meter.fill
	var on_final_stretch: bool = dist_to_finish_m >= 0.0 and dist_to_finish_m <= meter.rival_final_stretch_m
	if on_final_stretch:
		if currently_sprinting:
			return true
		return f >= meter.rival_final_engage_fill

	var close_ahead: bool = gap_ahead_m > 0.0 and gap_ahead_m <= meter.rival_ahead_range_m
	var close_behind: bool = gap_behind_m > 0.0 and gap_behind_m <= meter.rival_behind_range_m
	if close_ahead or close_behind:
		if currently_sprinting:
			return f > meter.rival_reserve_fill
		return f >= meter.rival_engage_fill

	if currently_sprinting:
		return f > meter.rival_cruise_stop_fill
	return f >= meter.rival_full_dump_fill
