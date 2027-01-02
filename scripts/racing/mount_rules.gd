class_name MountRules
extends RefCounted

## Static pure rules for ground-mount obstacle clearance and mount-to-mount bump outcomes.
## All numbers come from res://data/mounts/mount_stats.json via MountStats.

const LEVEL_NONE: String = "none"
const LEVEL_STUMBLE: String = "stumble"
const LEVEL_FALL: String = "fall"

const DEFAULT_SPEED_LOSS_BASE: float = 0.35
const DEFAULT_MAX_SPEED_LOSS_FRACTION: float = 0.35
const DEFAULT_LATERAL_PUSH_BASE_MPS: float = 7.0
const DEFAULT_STUMBLE_WEIGHT_RATIO: float = 1.3
const DEFAULT_STUMBLE_CLOSING_MPS: float = 4.0
const DEFAULT_FALL_WEIGHT_RATIO: float = 2.0
const DEFAULT_FALL_CLOSING_MPS: float = 9.0
const CLEAR_EPSILON_M: float = 1e-6


static func max_clear_height_m(mount_id: StringName, use_double_jump: bool = true) -> float:
	if not MountStats.has_mount(mount_id) or MountStats.is_flying(mount_id):
		return 0.0
	var single_m: float = maxf(0.0, MountStats.get_float(mount_id, "jump_m", 0.0))
	if use_double_jump:
		var double_m: float = MountStats.get_float(mount_id, "double_jump_m", 0.0)
		if double_m > single_m:
			return double_m
	return single_m


static func can_clear(mount_id: StringName, height_m: float) -> bool:
	if not MountStats.has_mount(mount_id) or MountStats.is_flying(mount_id):
		return false
	if height_m <= 0.0:
		return true
	return height_m <= max_clear_height_m(mount_id, true) + CLEAR_EPSILON_M


static func needs_double_jump(mount_id: StringName, height_m: float) -> bool:
	if not MountStats.has_mount(mount_id) or MountStats.is_flying(mount_id):
		return false
	if height_m <= 0.0:
		return false
	var single_m: float = max_clear_height_m(mount_id, false)
	var double_m: float = max_clear_height_m(mount_id, true)
	return height_m > single_m + CLEAR_EPSILON_M and height_m <= double_m + CLEAR_EPSILON_M


static func bump_outcome(
	weight_self_kg: float,
	weight_other_kg: float,
	closing_speed_mps: float
) -> Dictionary:
	var rules: Dictionary = MountStats.get_bump_rules()
	var loss_base: float = float(rules.get("speed_loss_base", DEFAULT_SPEED_LOSS_BASE))
	var max_loss: float = float(rules.get("max_speed_loss_fraction", DEFAULT_MAX_SPEED_LOSS_FRACTION))
	var push_base: float = float(rules.get("lateral_push_base_mps", DEFAULT_LATERAL_PUSH_BASE_MPS))
	var stumble_ratio: float = float(rules.get("stumble_weight_ratio", DEFAULT_STUMBLE_WEIGHT_RATIO))
	var stumble_closing: float = float(rules.get("stumble_closing_mps", DEFAULT_STUMBLE_CLOSING_MPS))
	var fall_ratio: float = float(rules.get("fall_weight_ratio", DEFAULT_FALL_WEIGHT_RATIO))
	var fall_closing: float = float(rules.get("fall_closing_mps", DEFAULT_FALL_CLOSING_MPS))

	var w_self: float = maxf(1.0, weight_self_kg)
	var w_other: float = maxf(1.0, weight_other_kg)
	var share: float = w_other / (w_self + w_other)
	var speed_loss: float = clampf(loss_base * share, 0.0, max_loss)
	var push_mps: float = push_base * share

	var ratio: float = w_other / w_self
	var closing: float = maxf(0.0, closing_speed_mps)
	var level: String = LEVEL_NONE
	if ratio >= fall_ratio and closing >= fall_closing:
		level = LEVEL_FALL
	elif ratio >= stumble_ratio and closing >= stumble_closing:
		level = LEVEL_STUMBLE

	return {
		"push_mps": push_mps,
		"speed_loss": speed_loss,
		"level": level,
	}
