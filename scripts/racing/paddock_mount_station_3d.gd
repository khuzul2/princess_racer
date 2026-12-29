class_name PaddockMountStation3D
extends Node3D

# Reusable Sculpted 3D .glb Walk-Up Mount Station (Royal Equestrian Pavilion Stall & Celestial Eyrie Colonnade Perch).
# Directly reusable in Milestone 8's 3D Royal Hub Stables and High Eyrie Sky-Dock.

enum StationStyle {
	GROUND_ESTATE_STALL = 0,
	SKY_EYRIE_PERCH = 1,
}

@export var mount_id: StringName = &"mount_horse"
@export var station_style: StationStyle = StationStyle.GROUND_ESTATE_STALL
@export var model_yaw_deg: float = 90.0

var stationed_racer: RacerEntity = null
var _magic_ring: MeshInstance3D = null
var _ring_base_mat: StandardMaterial3D = null
var _ring_hi_mat: StandardMaterial3D = null
var _mount_spawn_marker: Marker3D = null
var _time_acc: float = 0.0


func _ready() -> void:
	_build_station_architecture()


func _process(delta: float) -> void:
	_time_acc += delta
	if _magic_ring != null and is_instance_valid(_magic_ring):
		_magic_ring.rotation.y = _time_acc * 0.35


func spawn_assigned_racer(racer_parent: Node3D) -> RacerEntity:
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	if wdb == null:
		return null
	var md: MountData = wdb.call("get_mount", mount_id) as MountData
	if md == null:
		return null

	var packed: PackedScene = ResourceLoader.load("res://scenes/entities/racer_entity.tscn") as PackedScene
	if packed == null:
		return null
	stationed_racer = packed.instantiate() as RacerEntity
	stationed_racer.name = "Racer_%s" % String(mount_id)
	racer_parent.add_child(stationed_racer)

	var spawn_xf: Transform3D = _mount_spawn_marker.global_transform if (_mount_spawn_marker != null and _mount_spawn_marker.is_inside_tree()) else global_transform
	stationed_racer.global_transform = spawn_xf
	stationed_racer.configure_mount(md, {}, spawn_xf)
	return stationed_racer


func set_highlighted(highlighted: bool) -> void:
	if _magic_ring != null:
		_magic_ring.visible = highlighted
		if highlighted and _ring_hi_mat != null:
			_magic_ring.material_override = _ring_hi_mat


func _build_station_architecture() -> void:
	for ch: Node in get_children():
		remove_child(ch)
		ch.queue_free()

	_mount_spawn_marker = Marker3D.new()
	_mount_spawn_marker.name = "MountSpawnMarker"
	add_child(_mount_spawn_marker)

	if station_style == StationStyle.GROUND_ESTATE_STALL:
		# kit_equestrian_pavilion_stall.glb native +X is striped red-and-cream awning front (4.21 x 4.65 x 6.28m).
		# Exact cached Jolt trimesh colliders on the pavilion stall & both flanking pedestal flower urns are attached by TrackKitBuilder!
		TrackKitBuilder.instantiate_glb_prop(
			self,
			TrackKitBuilder.KIT_STALL_GLB,
			Vector3(0.0, 0.0, 3.85),
			Vector3(0.0, model_yaw_deg, 0.0),
			Vector3(1.02, 1.02, 1.02),
			0.0019
		)
		TrackKitBuilder.instantiate_glb_prop(
			self,
			TrackKitBuilder.KIT_FLOWER_URN_GLB,
			Vector3(-3.45, -0.02, 2.25),
			Vector3(0.0, 25.0, 0.0),
			Vector3.ONE * 0.88
		)
		TrackKitBuilder.instantiate_glb_prop(
			self,
			TrackKitBuilder.KIT_FLOWER_URN_GLB,
			Vector3(3.45, -0.02, 2.25),
			Vector3(0.0, -25.0, 0.0),
			Vector3.ONE * 0.88
		)

		_mount_spawn_marker.position = Vector3(0.0, 0.06, -0.35)
		_ring_base_mat = TrackKitBuilder.get_emissive_gold_material("ring_ground_idle", Color(0.98, 0.82, 0.40, 1.0), 1.15)
		_ring_hi_mat = TrackKitBuilder.get_emissive_gold_material("ring_ground_hi", Color(1.0, 0.86, 0.42, 1.0), 1.75)
		_magic_ring = TrackKitBuilder.add_torus(self, 1.18, 1.22, Vector3(0.0, 0.04, -0.35), Vector3.ZERO, _ring_hi_mat)
		_magic_ring.visible = false
	else:
		# Flush royal champagne-gold compass perch inlay on the ashlar Eyrie terrace (0 isolated floor balustrade stubs!)
		var inlay_mat: StandardMaterial3D = TrackKitBuilder.get_emissive_gold_material("ring_sky_perch_inlay", Color(0.92, 0.82, 0.54, 1.0), 0.35)
		TrackKitBuilder.add_torus(self, 1.32, 1.38, Vector3(0.0, 0.015, 0.0), Vector3.ZERO, inlay_mat, 32)

		_mount_spawn_marker.position = Vector3(0.0, 0.06, 0.0)
		_ring_base_mat = TrackKitBuilder.get_emissive_gold_material("ring_sky_idle", Color(0.46, 0.84, 1.0, 1.0), 1.25)
		_ring_hi_mat = TrackKitBuilder.get_emissive_gold_material("ring_sky_hi", Color(1.0, 0.88, 0.38, 1.0), 1.85)
		_magic_ring = TrackKitBuilder.add_torus(self, 1.48, 1.53, Vector3(0.0, 0.05, 0.0), Vector3.ZERO, _ring_hi_mat)
		_magic_ring.visible = false
