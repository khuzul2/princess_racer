class_name ThermalUpdraftColumn3D
extends Area3D

# Sky S3 Reusable Swirling Azure Wind-Current Updraft Column (Tracks S1-S3 & Proving Grounds Gorge).

@export var column_radius_m: float = 5.4
@export var column_height_m: float = 28.0
@export var lift_accel_mps2: float = 16.5
@export var is_golden_courtyard_lift: bool = false
@export var target_lift_top_y: float = 24.5
@export var lift_landing_target_ws: Vector3 = Vector3.ZERO
@export var lift_enabled: bool = true

var _vortex_root: Node3D = null
var _active_racers: Array[RacerEntity] = []
var _active_explorers: Array[OnFootExplorerController] = []


func _ready() -> void:
	_build_column()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _physics_process(delta: float) -> void:
	if _vortex_root != null:
		_vortex_root.rotation.y += delta * (2.10 if is_golden_courtyard_lift else 1.65)
	if not lift_enabled:
		return
	for i: int in range(_active_racers.size() - 1, -1, -1):
		var r: RacerEntity = _active_racers[i]
		if r == null or not is_instance_valid(r):
			_active_racers.remove_at(i)
			continue
		if r.locomotion != null:
			if r.locomotion is AerialLocomotionController:
				r.locomotion.apply_updraft_lift(lift_accel_mps2, delta)
			elif is_golden_courtyard_lift:
				_lift_body_toward_eyrie(r, delta)
	for j: int in range(_active_explorers.size() - 1, -1, -1):
		var ex: OnFootExplorerController = _active_explorers[j]
		if ex == null or not is_instance_valid(ex) or not ex.is_active_explorer:
			_active_explorers.remove_at(j)
			continue
		if is_golden_courtyard_lift:
			_lift_body_toward_eyrie(ex, delta)


func _lift_body_toward_eyrie(body: CharacterBody3D, delta: float) -> void:
	var target_vy: float = 10.8 if body.global_position.y < (target_lift_top_y - 1.2) else 1.5
	body.velocity.y = move_toward(body.velocity.y, target_vy, 34.0 * delta)
	if lift_landing_target_ws != Vector3.ZERO and body.global_position.y >= (target_lift_top_y - 4.5):
		var to_land: Vector3 = lift_landing_target_ws - body.global_position
		var flat_d: Vector3 = Vector3(to_land.x, 0.0, to_land.z)
		if flat_d.length() > 1.2:
			var glide_v: Vector3 = flat_d.normalized() * 11.5
			body.velocity.x = lerpf(body.velocity.x, glide_v.x, minf(1.0, delta * 6.0))
			body.velocity.z = lerpf(body.velocity.z, glide_v.z, minf(1.0, delta * 6.0))


func _build_column() -> void:
	for ch: Node in get_children():
		remove_child(ch)
		ch.queue_free()

	_vortex_root = Node3D.new()
	_vortex_root.name = "VortexRibbons"
	add_child(_vortex_root)

	# Delicate Ethereal Anime Wind-Calligraphy Wisps (2 gentle 0.85-turn rising ribbons — zero dense crisscrossing lattice!)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ribbon_count: int = 2
	var steps: int = 32
	for rb: int in range(ribbon_count):
		var phase0: float = float(rb) * (TAU / float(ribbon_count))
		for si: int in range(steps):
			var t0: float = float(si) / float(steps)
			var t1: float = float(si + 1) / float(steps)
			var r0: float = lerpf(column_radius_m * 0.62, column_radius_m * 0.88, t0)
			var r1: float = lerpf(column_radius_m * 0.62, column_radius_m * 0.88, t1)
			var a0: float = phase0 + t0 * TAU * 0.85
			var a1: float = phase0 + t1 * TAU * 0.85
			var w0: float = pow(sin(t0 * PI), 1.35) * (0.14 if is_golden_courtyard_lift else 0.11)
			var w1: float = pow(sin(t1 * PI), 1.35) * (0.14 if is_golden_courtyard_lift else 0.11)
			var alpha0: float = pow(sin(t0 * PI), 1.85) * (0.28 if is_golden_courtyard_lift else 0.16)
			var alpha1: float = pow(sin(t1 * PI), 1.85) * (0.28 if is_golden_courtyard_lift else 0.16)
			var base_rgb: Color = Color(1.0, 0.90, 0.52, 1.0) if is_golden_courtyard_lift else Color(0.90, 0.98, 1.0, 1.0)
			var c0: Color = Color(base_rgb.r, base_rgb.g, base_rgb.b, alpha0)
			var c1: Color = Color(base_rgb.r, base_rgb.g, base_rgb.b, alpha1)
			var p0: Vector3 = Vector3(cos(a0) * r0, t0 * column_height_m, sin(a0) * r0)
			var p1: Vector3 = Vector3(cos(a1) * r1, t1 * column_height_m, sin(a1) * r1)
			var up_off0: Vector3 = Vector3(0.0, w0, 0.0)
			var up_off1: Vector3 = Vector3(0.0, w1, 0.0)
			var va: Vector3 = p0 - up_off0
			var vb: Vector3 = p0 + up_off0
			var vc: Vector3 = p1 + up_off1
			var vd: Vector3 = p1 - up_off1
			st.set_color(c0); st.add_vertex(va)
			st.set_color(c1); st.add_vertex(vc)
			st.set_color(c0); st.add_vertex(vb)
			st.set_color(c0); st.add_vertex(va)
			st.set_color(c1); st.add_vertex(vd)
			st.set_color(c1); st.add_vertex(vc)

	var wind_mat: StandardMaterial3D = StandardMaterial3D.new()
	wind_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wind_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wind_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	wind_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	wind_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	wind_mat.vertex_color_use_as_albedo = true
	wind_mat.proximity_fade_enabled = true
	wind_mat.proximity_fade_distance = 1.6
	wind_mat.disable_fog = true

	var ribbon_mi: MeshInstance3D = MeshInstance3D.new()
	ribbon_mi.name = "HelicalWindCalligraphy"
	ribbon_mi.mesh = st.commit()
	ribbon_mi.material_override = wind_mat
	ribbon_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ribbon_mi.visibility_range_end = 110.0 if is_golden_courtyard_lift else 76.0
	ribbon_mi.visibility_range_end_margin = 0.0
	ribbon_mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	_vortex_root.add_child(ribbon_mi)

	# Rising luminescent radial-glow wind-mote orbs inside the thermal column (0 sharp quad corners!)
	var motes: CPUParticles3D = CPUParticles3D.new()
	motes.name = "UpdraftWindMotes"
	motes.position = Vector3(0.0, 1.5, 0.0)
	motes.amount = 22 if is_golden_courtyard_lift else 16
	motes.lifetime = 3.2
	motes.preprocess = 1.6
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	motes.emission_sphere_radius = column_radius_m * 0.62
	motes.direction = Vector3.UP
	motes.spread = 10.0
	motes.gravity = Vector3(0.0, 1.8, 0.0)
	motes.initial_velocity_min = 5.5
	motes.initial_velocity_max = 8.5
	motes.visibility_range_end = 120.0 if is_golden_courtyard_lift else 76.0
	var mq: QuadMesh = QuadMesh.new()
	mq.size = Vector2(0.24, 0.24) if is_golden_courtyard_lift else Vector2(0.18, 0.18)
	var mote_col: Color = Color(1.0, 0.90, 0.52, 0.72) if is_golden_courtyard_lift else Color(0.84, 0.97, 1.0, 0.42)
	mq.material = TrackKitBuilder.make_soft_glow_particle_material(mote_col, true, false)
	motes.mesh = mq
	add_child(motes)

	if is_golden_courtyard_lift:
		var lift_ring_mat: StandardMaterial3D = TrackKitBuilder.get_emissive_gold_material("golden_sky_lift_pad", Color(1.0, 0.86, 0.42, 1.0), 1.85)
		TrackKitBuilder.add_torus(self, column_radius_m * 0.72, column_radius_m * 0.78, Vector3(0.0, 0.08, 0.0), Vector3.ZERO, lift_ring_mat, 36)

	var cs: CollisionShape3D = CollisionShape3D.new()
	var cyl: CylinderShape3D = CylinderShape3D.new()
	cyl.radius = column_radius_m
	cyl.height = column_height_m
	cs.shape = cyl
	cs.position = Vector3(0.0, column_height_m * 0.5, 0.0)
	add_child(cs)


func _on_body_entered(body: Node3D) -> void:
	if body is RacerEntity and not _active_racers.has(body as RacerEntity):
		_active_racers.append(body as RacerEntity)
	elif body is OnFootExplorerController and not _active_explorers.has(body as OnFootExplorerController):
		_active_explorers.append(body as OnFootExplorerController)


func _on_body_exited(body: Node3D) -> void:
	if body is RacerEntity:
		_active_racers.erase(body as RacerEntity)
	elif body is OnFootExplorerController:
		_active_explorers.erase(body as OnFootExplorerController)
