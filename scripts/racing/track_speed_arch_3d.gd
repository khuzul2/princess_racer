class_name TrackSpeedArch3D
extends Node3D

# Reusable Sculpted 3D .glb Climbing-Rose Ivory-Marble Triumphal Checkpoint & Speed Arch (kit_rose_triumphal_arch.glb).

signal racer_crossed_arch(racer: RacerEntity, checkpoint_index: int)

@export var arch_span_m: float = 9.8
@export var arch_height_m: float = 7.8
@export var checkpoint_index: int = 0
@export var has_boost_pad: bool = false
@export var boost_bonus_mps: float = 5.4
@export var model_yaw_deg: float = 90.0

var _gate_area: Area3D = null


func _ready() -> void:
	_build_arch()


func _build_arch() -> void:
	for ch: Node in get_children():
		remove_child(ch)
		ch.queue_free()

	# kit_rose_triumphal_arch.glb native godot_xyz = (2.32, 7.60, 8.38)m -> yaw 90 deg puts 8.38m span across X!
	# TrackKitBuilder.instantiate_glb_prop attaches exact cached trimesh Jolt collision to the sculpted marble pillars while leaving the center portal open.
	var span_scale: float = (arch_span_m + 1.8) / 8.38
	var h_scale: float = arch_height_m / 7.60
	TrackKitBuilder.instantiate_glb_prop(
		self,
		TrackKitBuilder.KIT_ROSE_ARCH_GLB,
		Vector3.ZERO,
		Vector3(0.0, model_yaw_deg, 0.0),
		Vector3(1.05, h_scale, span_scale),
		0.0020
	)

	var half_span: float = arch_span_m * 0.5
	# Attach sculpted royal silk tournament banners & spire pennants with gilded-brass finial masts anchored squarely into the marble cornice!
	var banner_col: Color = Color(0.76, 0.13, 0.24, 1.0) if (checkpoint_index % 2 == 0) else Color(0.16, 0.34, 0.72, 1.0)
	for sx_b: float in [-half_span * 0.88, half_span * 0.88]:
		RoyalPennantFlag3D.create_pennant(
			self,
			Vector3(sx_b, arch_height_m * 0.72, 0.56),
			banner_col,
			Color(0.95, 0.78, 0.34, 1.0),
			Color(0.98, 0.94, 0.86, 1.0),
			2.45,
			0.70,
			true,
			0.22,
			float(checkpoint_index) * 0.37 + (0.45 if sx_b > 0.0 else 0.0)
		)
		RoyalPennantFlag3D.create_pennant(
			self,
			Vector3(sx_b, arch_height_m * 0.89, 0.0),
			banner_col,
			Color(0.95, 0.78, 0.34, 1.0),
			Color(0.98, 0.94, 0.86, 1.0),
			2.30,
			0.70,
			false,
			0.26,
			float(checkpoint_index) * 0.53 + (0.28 if sx_b > 0.0 else 0.0)
		)

	_gate_area = Area3D.new()
	_gate_area.name = "CheckpointGateArea"
	_gate_area.position = Vector3(0.0, arch_height_m * 0.45, 0.0)
	add_child(_gate_area)
	var gcs: CollisionShape3D = CollisionShape3D.new()
	var gbs: BoxShape3D = BoxShape3D.new()
	gbs.size = Vector3(arch_span_m - 0.8, arch_height_m * 0.85, 2.0)
	gcs.shape = gbs
	_gate_area.add_child(gcs)
	_gate_area.body_entered.connect(_on_gate_body_entered)


func _on_gate_body_entered(body: Node3D) -> void:
	if body is RacerEntity:
		var r: RacerEntity = body as RacerEntity
		if r.physics_frozen:
			return
		if has_boost_pad and r.locomotion != null:
			r.locomotion.apply_external_boost(boost_bonus_mps, 1.30)
		racer_crossed_arch.emit(r, checkpoint_index)
