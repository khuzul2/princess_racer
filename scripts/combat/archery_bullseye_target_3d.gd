class_name ArcheryBullseyeTarget3D
extends StaticBody3D

## Reusable Royal Tournament Archery Bullseye Target Stand (`kit_royal_archery_bullseye.glb`).
## Provides Jolt collision, concentric ring scoring (GOLD BULLSEYE +50, CRIMSON RING +30, OUTER +15),
## underdamped spring shudder, and golden straw spark burst for both Dismounted & Mounted Parthian Archery!

const BULLSEYE_GLB_PATH: String = "res://assets/tracks/kit/kit_royal_archery_bullseye.glb"

signal bullseye_hit(target: ArcheryBullseyeTarget3D, points: int, ring_label: String, hit_pos_ws: Vector3)

@export var model_yaw_deg: float = 180.0

var _spring_pivot: Node3D = null
var _shudder_rad: float = 0.0
var _shudder_vel: float = 0.0
var _shudder_axis: Vector3 = Vector3.RIGHT
var _sparks: CPUParticles3D = null


func _ready() -> void:
	add_to_group(&"combat_targets")
	_build_target()


func _process(delta: float) -> void:
	if absf(_shudder_rad) > 0.0005 or absf(_shudder_vel) > 0.0005:
		var acc: float = -125.0 * _shudder_rad - 10.5 * _shudder_vel
		_shudder_vel += acc * delta
		_shudder_rad = clampf(_shudder_rad + _shudder_vel * delta, -0.32, 0.32)
		if _spring_pivot != null:
			_spring_pivot.basis = Basis(_shudder_axis, _shudder_rad)


func get_target_attach_pivot() -> Node3D:
	return _spring_pivot if _spring_pivot != null else self


func get_bullseye_center_world() -> Vector3:
	var rot_b: Basis = Basis(Vector3.UP, deg_to_rad(model_yaw_deg))
	return global_transform * (rot_b * Vector3(0.0, 1.22, -0.15))


func register_arrow_hit(hit_pos_ws: Vector3, push_dir_ws: Vector3, _damage: float) -> int:
	var center_ws: Vector3 = get_bullseye_center_world()
	# Measure radial bullseye accuracy strictly in the target face plane (ignoring front/back straw-bale thickness!)
	var face_nrm: Vector3 = (global_transform.basis * (Basis(Vector3.UP, deg_to_rad(model_yaw_deg)) * Vector3(0.0, 0.0, -1.0))).normalized()
	var rel_v: Vector3 = hit_pos_ws - center_ws
	var planar_v: Vector3 = rel_v - face_nrm * rel_v.dot(face_nrm)
	var radial_m: float = planar_v.length()
	var pts: int = 15
	var lbl: String = "OUTER RING +15"
	if radial_m <= 0.16:
		pts = 50
		lbl = "ROYAL BULLSEYE! +50"
	elif radial_m <= 0.32:
		pts = 30
		lbl = "CRIMSON RING +30"

	var local_dir: Vector3 = (global_transform.basis.inverse() * Vector3(push_dir_ws.x, 0.0, push_dir_ws.z)).normalized()
	if local_dir.length_squared() < 0.001:
		local_dir = Vector3.BACK
	_shudder_axis = Vector3.UP.cross(local_dir).normalized()
	if _shudder_axis.length_squared() < 0.001:
		_shudder_axis = Vector3.RIGHT
	_shudder_vel = 4.6 if pts == 50 else 3.2

	if _sparks != null:
		_sparks.global_position = hit_pos_ws
		_sparks.restart()
		_sparks.emitting = true

	bullseye_hit.emit(self, pts, lbl, hit_pos_ws)
	return pts


func _build_target() -> void:
	for ch: Node in get_children():
		remove_child(ch)
		ch.queue_free()

	_spring_pivot = Node3D.new()
	_spring_pivot.name = "BullseyeSpringPivot"
	add_child(_spring_pivot)

	if ResourceLoader.exists(BULLSEYE_GLB_PATH):
		var pk: PackedScene = ResourceLoader.load(BULLSEYE_GLB_PATH) as PackedScene
		if pk != null:
			var inst: Node3D = pk.instantiate() as Node3D
			inst.rotation_degrees = Vector3(0.0, model_yaw_deg, 0.0)
			_apply_anime_bullseye_palette(inst)
			_spring_pivot.add_child(inst)

	var col_roundel: CollisionShape3D = CollisionShape3D.new()
	col_roundel.name = "TargetRoundelCollider"
	var cyl: CylinderShape3D = CylinderShape3D.new()
	cyl.radius = 0.54
	cyl.height = 0.22
	col_roundel.shape = cyl
	col_roundel.position = Vector3(0.0, 1.22, 0.0)
	col_roundel.rotation_degrees = Vector3(83.0, model_yaw_deg, 0.0)
	add_child(col_roundel)

	var col_stand: CollisionShape3D = CollisionShape3D.new()
	col_stand.name = "TargetTripodCollider"
	var box_s: BoxShape3D = BoxShape3D.new()
	box_s.size = Vector3(0.96, 1.72, 0.72)
	col_stand.shape = box_s
	col_stand.position = Vector3(0.0, 0.86, 0.0)
	col_stand.rotation_degrees = Vector3(0.0, model_yaw_deg, 0.0)
	add_child(col_stand)

	_sparks = CPUParticles3D.new()
	_sparks.name = "BullseyeGoldBurst"
	_sparks.position = Vector3(0.0, 1.22, 0.0)
	_sparks.emitting = false
	_sparks.one_shot = true
	_sparks.explosiveness = 0.95
	_sparks.amount = 16
	_sparks.lifetime = 0.55
	_sparks.spread = 140.0
	_sparks.gravity = Vector3(0.0, -6.5, 0.0)
	_sparks.initial_velocity_min = 2.2
	_sparks.initial_velocity_max = 4.8
	var qm: QuadMesh = QuadMesh.new()
	qm.size = Vector2(0.11, 0.065)
	qm.material = TrackKitBuilder.make_soft_glow_particle_material(Color(1.0, 0.88, 0.44, 0.95), true, true)
	_sparks.mesh = qm
	add_child(_sparks)


static func _apply_anime_bullseye_palette(root_n: Node3D) -> void:
	var pal: PackedColorArray = PackedColorArray([
		Color(0.878, 0.745, 0.514, 1.0), # Primary: Warm braided straw & oak
		Color(0.718, 0.122, 0.235, 1.0), # Secondary: Royal Tournament Crimson rings
		Color(0.953, 0.804, 0.365, 1.0), # Trim: Gleaming Gold Bullseye & brass caps
	])
	var dummy_g: GarmentData = GarmentData.new()
	dummy_g.id = &"royal_archery_bullseye"
	dummy_g.slot = GarmentData.GarmentSlot.HAT
	dummy_g.fabric_class = GarmentData.FabricMaterialClass.SUPPLE_LEATHER
	dummy_g.default_palette = pal
	var st: Array[Node] = [root_n]
	while not st.is_empty():
		var cur: Node = st.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null:
				for si: int in range(mi.mesh.get_surface_count()):
					var om: Material = mi.get_active_material(si)
					var mn: String = om.resource_name.to_lower() if om != null else ""
					var smat: ShaderMaterial = PrincessCharacter.build_couture_garment_material(
						dummy_g, pal, mn.contains("metal"), false,
						0.28, Color(1.0, 0.94, 0.84, 1.0),
						0.84, Color(0.84, 0.70, 0.68, 1.0),
						0.0, 0.0, false,
						Color(0.86, 0.91, 1.0, 1.0), Color(0.46, 0.40, 0.56, 1.0), true
					)
					mi.set_surface_override_material(si, smat)
		for ch: Node in cur.get_children():
			st.append(ch)
