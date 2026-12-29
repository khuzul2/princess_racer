class_name TrackJumpRamp3D
extends StaticBody3D

# Reusable Sculpted 3D .glb 15-Degree Royal Tournament Jump Ramp (kit_carved_jump_ramp.glb v2: 3.06 x 1.75 x 5.90m).
# Native GLB has flush entry at +Z and high chevron launch lip at -Z (already aligned with Godot -Z forward!).

@export var ramp_width_m: float = 6.2
@export var ramp_length_m: float = 7.2
@export var ramp_angle_deg: float = 14.5
@export var launch_up_mps: float = 8.4
@export var launch_boost_mps: float = 5.8
@export var model_yaw_deg: float = 0.0

var _trigger_area: Area3D = null


func _ready() -> void:
	_build_ramp()


func _build_ramp() -> void:
	for ch: Node in get_children():
		remove_child(ch)
		ch.queue_free()

	var rad: float = deg_to_rad(ramp_angle_deg)
	var deck_h: float = sin(rad) * ramp_length_m
	var mid_y: float = deck_h * 0.5 - 0.04

	TrackKitBuilder.instantiate_glb_prop(
		self,
		TrackKitBuilder.KIT_RAMP_GLB,
		Vector3(0.0, -0.05, 0.0),
		Vector3(0.0, model_yaw_deg, 0.0),
		Vector3(ramp_width_m / 3.06, (deck_h + 0.16) / 1.75, ramp_length_m / 5.90),
		0.0019
	)

	# Smooth Jolt sloped ramp collision deck (-Z is uphill launch direction!)
	var deck_col: CollisionShape3D = CollisionShape3D.new()
	var deck_box: BoxShape3D = BoxShape3D.new()
	deck_box.size = Vector3(ramp_width_m, 0.30, ramp_length_m)
	deck_col.shape = deck_box
	deck_col.position = Vector3(0.0, mid_y, 0.0)
	deck_col.rotation_degrees = Vector3(ramp_angle_deg, 0.0, 0.0)
	add_child(deck_col)

	var lip_z: float = -cos(rad) * ramp_length_m * 0.48
	_trigger_area = Area3D.new()
	_trigger_area.name = "LaunchLipArea"
	_trigger_area.position = Vector3(0.0, deck_h + 0.55, lip_z - 0.15)
	add_child(_trigger_area)
	var tcs: CollisionShape3D = CollisionShape3D.new()
	var tbs: BoxShape3D = BoxShape3D.new()
	tbs.size = Vector3(ramp_width_m, 1.5, 1.3)
	tcs.shape = tbs
	_trigger_area.add_child(tcs)
	_trigger_area.body_entered.connect(_on_lip_body_entered)


func _on_lip_body_entered(body: Node3D) -> void:
	if body is RacerEntity:
		var r: RacerEntity = body as RacerEntity
		if r.locomotion != null and r.locomotion.get_forward_speed_mps() >= 6.5:
			var ramp_fwd: Vector3 = -global_transform.basis.z.normalized()
			var r_fwd: Vector3 = -r.global_transform.basis.z.normalized()
			if ramp_fwd.dot(r_fwd) > 0.35:
				r.locomotion.apply_jump_ramp_impulse(launch_up_mps, launch_boost_mps)
