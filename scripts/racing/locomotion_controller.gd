class_name LocomotionController
extends Node

# Abstract polymorphic locomotion base for RacerEntity (architecture.md §6).
# Implemented by GroundLocomotionController (Terrestrial) & AerialLocomotionController (Sky-Wing).

signal drift_boost_released(tier: int, bonus_mps: float)
signal jump_or_wingbeat_triggered(is_air_jump: bool)
signal signature_burst_triggered(mount_id: StringName)
signal skim_rush_state_changed(active: bool)
signal flight_mode_changed(is_flying: bool)

var _racer: CharacterBody3D = null
var _profile: MountHandlingProfile = null
var is_in_water_ford: bool = false
var is_on_road_surface: bool = true


func setup_controller(racer: CharacterBody3D, profile: MountHandlingProfile) -> void:
	_racer = racer
	_profile = profile


func reset_state() -> void:
	pass


func physics_step(_delta: float, _input_state: Dictionary) -> void:
	pass


func apply_external_boost(_bonus_mps: float, _duration_sec: float) -> void:
	pass


func apply_jump_ramp_impulse(_up_mps: float, _forward_bonus_mps: float) -> void:
	pass


func apply_updraft_lift(_lift_mps2: float, _delta: float) -> void:
	pass


func set_surface_type(on_road: bool, in_shallow_water: bool) -> void:
	is_on_road_surface = on_road
	is_in_water_ford = in_shallow_water


func set_wind_road_corridor(_active: bool, _tangent_ws: Vector3, _target_pos_ws: Vector3) -> void:
	pass


func apply_boundary_wind_turnback(_inward_dir_ws: Vector3, _radial_strength: float, _ceiling_strength: float, _delta: float) -> void:
	pass


func sync_heading_from_racer() -> void:
	pass


func can_dismount_now() -> bool:
	return true


func request_safe_landing_for_dismount() -> void:
	pass


func cancel_safe_landing_for_dismount() -> void:
	pass


func get_forward_speed_mps() -> float:
	return 0.0


func get_max_reference_speed_mps() -> float:
	return _profile.top_speed_mps if _profile != null else 19.0


func is_flying_active() -> bool:
	return false


func get_telemetry() -> Dictionary:
	return {
		"speed_mps": 0.0,
		"speed_kmh": 0.0,
		"drift_tier": 0,
		"drift_charge": 0.0,
		"is_drifting": false,
		"is_airborne": false,
		"is_flying": false,
		"is_skim_rush": false,
		"is_signature_active": false,
		"gait_label": "IDLE",
		"visual_bank_rad": 0.0,
		"visual_pitch_rad": 0.0,
		"visual_drift_yaw_rad": 0.0,
		"landing_compression_m": 0.0,
	}
