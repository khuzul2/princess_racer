class_name WindBellRing3D
extends Area3D

# Sky S3 Reusable Sculpted 3D .glb Golden Astrolabe Aerial Ring with Hanging Bronze Bells & Silk Ribbons
# (kit_astrolabe_wind_bell_ring.glb — reusable across Sky-Wing Regatta Tracks S1-S3).

signal wind_bell_rung(racer: RacerEntity, ring_index: int)

@export var ring_radius_m: float = 4.6
@export var ring_index: int = 0
@export var boost_bonus_mps: float = 5.2
@export var model_yaw_deg: float = 90.0

var next_ring_world_pos: Vector3 = Vector3.ZERO
var has_next_ring: bool = false

var _ring_visual: Node3D = null
var _pulse_scale: float = 1.0
var _time_acc: float = 0.0


func _ready() -> void:
	_build_ring()
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_time_acc += delta
	_pulse_scale = lerpf(_pulse_scale, 1.0, minf(1.0, delta * 6.5))
	scale = Vector3.ONE * _pulse_scale

	if _ring_visual != null:
		var wind_sway_z: float = 0.0
		var wind_sway_x: float = 0.0
		var wm: Node = get_node_or_null("/root/WindManager")
		if wm != null and bool(wm.call("is_ambient_wind_active")):
			var w_ws: Vector3 = wm.call("sample_wind_velocity_mps", global_position) as Vector3
			var g_env: float = float(wm.call("sample_gust_envelope", global_position))
			var w_loc: Vector3 = global_transform.basis.inverse() * w_ws
			wind_sway_z = clampf(-w_loc.x * 0.0085, -0.14, 0.14) * (0.65 + 0.55 * g_env)
			wind_sway_x = clampf(w_loc.z * 0.0075, -0.12, 0.12) * (0.65 + 0.55 * g_env)
		_ring_visual.position.y = -ring_radius_m * 1.12 + sin(_time_acc * 1.8 + float(ring_index) * 0.9) * 0.18
		_ring_visual.rotation.z = sin(_time_acc * 1.35 + float(ring_index)) * 0.04 + wind_sway_z
		_ring_visual.rotation.x = wind_sway_x


func _build_ring() -> void:
	for ch: Node in get_children():
		remove_child(ch)
		ch.queue_free()

	# kit_astrolabe_wind_bell_ring.glb native godot_xyz = (2.38, 8.60, 7.29)m, fly-through opening faces +X -> yaw 90 deg faces -Z!
	var sc: float = (ring_radius_m * 2.22) / 7.29
	_ring_visual = TrackKitBuilder.instantiate_glb_prop(
		self,
		TrackKitBuilder.KIT_ASTROLABE_RING_GLB,
		Vector3(0.0, -ring_radius_m * 1.12, 0.0),
		Vector3(0.0, model_yaw_deg, 0.0),
		Vector3.ONE * sc,
		0.0,
		true,
		false,
		420.0
	)
	_enable_ribbon_wind_on_ring(_ring_visual)

	var cs: CollisionShape3D = CollisionShape3D.new()
	var cyl: CylinderShape3D = CylinderShape3D.new()
	cyl.radius = ring_radius_m + 0.85
	cyl.height = 2.6
	cs.shape = cyl
	cs.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	add_child(cs)

	# V12 Solid Gilded Bronze Ring Rim Colliders (12 perimeter capsules around outer hoop; leaves hollow inner fly-through wide open!)
	var rim_body: StaticBody3D = StaticBody3D.new()
	rim_body.name = "RingRimSolidBody"
	var rim_r: float = ring_radius_m + 0.62
	var seg_n: int = 12
	var seg_len: float = (TAU * rim_r / float(seg_n)) * 1.18
	var rim_cap: CapsuleShape3D = CapsuleShape3D.new()
	rim_cap.radius = 0.42
	rim_cap.height = maxf(1.1, seg_len)
	for si: int in range(seg_n):
		var ang_m: float = (float(si) + 0.5) * (TAU / float(seg_n))
		var rx: float = cos(ang_m) * rim_r
		var ry: float = sin(ang_m) * rim_r
		var cs_r: CollisionShape3D = CollisionShape3D.new()
		cs_r.name = "RimSeg_%02d" % si
		cs_r.shape = rim_cap
		# Capsule axis is local +Y; align along tangent (-sin, cos, 0) around XY ring hoop
		var tang_xy: Vector3 = Vector3(-sin(ang_m), cos(ang_m), 0.0).normalized()
		var rad_xy: Vector3 = Vector3(cos(ang_m), sin(ang_m), 0.0).normalized()
		cs_r.transform = Transform3D(Basis(rad_xy, tang_xy, Vector3.BACK), Vector3(rx, ry, 0.0))
		rim_body.add_child(cs_r)
	add_child(rim_body)


func _on_body_entered(body: Node3D) -> void:
	if body is RacerEntity:
		var r: RacerEntity = body as RacerEntity
		_pulse_scale = 1.16
		if r.locomotion != null:
			r.locomotion.apply_external_boost(boost_bonus_mps, 1.45)
			if has_next_ring:
				var tang: Vector3 = (next_ring_world_pos - global_position).normalized()
				r.locomotion.set_wind_road_corridor(true, tang, next_ring_world_pos)
		wind_bell_rung.emit(r, ring_index)


static func _enable_ribbon_wind_on_ring(root: Node) -> void:
	if root == null:
		return
	var st: Array[Node] = [root]
	while not st.is_empty():
		var cur: Node = st.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			var mat: Material = mi.material_override
			if mat is ShaderMaterial:
				var sm: ShaderMaterial = mat.duplicate() as ShaderMaterial
				sm.set_shader_parameter("enable_silk_ribbon_wind", true)
				sm.set_shader_parameter("ribbon_pin_y", 3.55)
				mi.material_override = sm
			elif mi.mesh != null:
				for si: int in range(mi.mesh.get_surface_count()):
					var smat: Material = mi.get_surface_override_material(si)
					if smat == null:
						smat = mi.mesh.surface_get_material(si)
					if smat is ShaderMaterial:
						var dup_m: ShaderMaterial = smat.duplicate() as ShaderMaterial
						dup_m.set_shader_parameter("enable_silk_ribbon_wind", true)
						dup_m.set_shader_parameter("ribbon_pin_y", 3.55)
						mi.set_surface_override_material(si, dup_m)
		for ch: Node in cur.get_children():
			st.append(ch)
