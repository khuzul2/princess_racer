extends RefCounted

## Builds the Proving Grounds movement test course (off the race line, reachable on foot and mounted):
## - A solid 5-step dressed-stone stairway (0.22 m closed risers down to the ground, 0.85 m treads,
##   solid stepped masonry side cheeks) textured with PaintedLook's painted_stone.gdshader & stone slab texture.
## - Three clearly visible dressed-stone low step-over blocks (0.18 m, 0.22 m, 0.27 m; all < 0.30 m)
##   whose visual footprints match their BoxShape3D colliders 1:1, placed clear of all mount stalls
##   with a >= 2.1 m aisle between the low-obstacle lane and the stairway.

const COURSE_ORIGIN_XZ: Vector2 = Vector2(5.2, 12.6)
const STAIR_STEP_COUNT: int = 5
const STAIR_STEP_RISE_M: float = 0.22
const STAIR_TREAD_DEPTH_M: float = 0.85
const STAIR_WIDTH_M: float = 3.60
const STAIR_TOP_LANDING_DEPTH_M: float = 1.80
const BASE_SINK_M: float = 0.16

const LOW_OBSTACLE_SPECS: Array[Dictionary] = [
	{
		"name": "LowStoneKerb_18cm",
		"offset_xz": Vector2(-5.2, 0.0),
		"size": Vector3(2.60, 0.18, 0.76),
		"tint": Color(0.95, 0.91, 0.85, 1.0),
		"moss": 0.05,
	},
	{
		"name": "LowMossySlab_22cm",
		"offset_xz": Vector2(-5.2, 2.2),
		"size": Vector3(2.60, 0.22, 0.86),
		"tint": Color(0.88, 0.90, 0.83, 1.0),
		"moss": 0.26,
	},
	{
		"name": "LowLimestoneStep_27cm",
		"offset_xz": Vector2(-5.2, 4.4),
		"size": Vector3(2.60, 0.27, 0.92),
		"tint": Color(0.86, 0.84, 0.79, 1.0),
		"moss": 0.14,
	},
]


static func build(parent: Node3D, height_sampler: Callable) -> Node3D:
	var course_root: Node3D = Node3D.new()
	course_root.name = "MovementTestCourse"
	var base_y: float = float(height_sampler.call(COURSE_ORIGIN_XZ.x, COURSE_ORIGIN_XZ.y))
	course_root.position = Vector3(COURSE_ORIGIN_XZ.x, base_y, COURSE_ORIGIN_XZ.y)
	parent.add_child(course_root)

	var stone_tex: Texture2D = load(PaintedLook.TEXTURES + "tex_painted_stone_slabs.jpg") as Texture2D

	# 1. Solid dressed-stone test stairway (+Z climbs up 5 closed steps of 0.22 m each = 1.10 m top platform).
	var stair_root: StaticBody3D = StaticBody3D.new()
	stair_root.name = "TestStoneStairway"
	course_root.add_child(stair_root)

	var stair_mat: ShaderMaterial = PaintedLook.make_ground("painted_stone.gdshader", {
		"stone_tex": stone_tex,
		"tint": PaintedLook.BRIDGE_TINT,
		"tile_m": 2.4,
		"moss": 0.08,
	})
	var stair_mi: MeshInstance3D = MeshInstance3D.new()
	stair_mi.name = "SolidStoneStairwayMesh"
	stair_mi.mesh = _build_solid_stairway_mesh()
	stair_mi.material_override = stair_mat
	stair_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	stair_root.add_child(stair_mi)

	# Deterministic box colliders matching each step's exact visual riser, tread, and closed base.
	for i: int in range(STAIR_STEP_COUNT):
		var step_h: float = float(i + 1) * STAIR_STEP_RISE_M
		var depth: float = STAIR_TOP_LANDING_DEPTH_M if i == STAIR_STEP_COUNT - 1 else STAIR_TREAD_DEPTH_M
		var z_center: float = float(i) * STAIR_TREAD_DEPTH_M + depth * 0.5
		var col_shape: CollisionShape3D = CollisionShape3D.new()
		col_shape.name = "StairStep_%02d_Col" % (i + 1)
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(STAIR_WIDTH_M, step_h + BASE_SINK_M, depth)
		col_shape.shape = box
		col_shape.position = Vector3(0.0, (step_h - BASE_SINK_M) * 0.5, z_center)
		col_shape.set_meta("step_top_y_local", step_h)
		stair_root.add_child(col_shape)

	# 2. Three clearly visible dressed-stone low obstacles (< 0.30 m) with 1:1 visual/collider match.
	var low_root: Node3D = Node3D.new()
	low_root.name = "TestLowObstacles"
	course_root.add_child(low_root)

	for spec: Dictionary in LOW_OBSTACLE_SPECS:
		var off_xz: Vector2 = spec["offset_xz"] as Vector2
		var sz: Vector3 = spec["size"] as Vector3
		var holder: StaticBody3D = StaticBody3D.new()
		holder.name = String(spec["name"])
		holder.position = Vector3(off_xz.x, 0.0, off_xz.y)
		holder.set_meta("obstacle_height_m", sz.y)
		low_root.add_child(holder)

		var col_shape: CollisionShape3D = CollisionShape3D.new()
		col_shape.name = "StepCourseCollider"
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(sz.x, sz.y + BASE_SINK_M, sz.z)
		col_shape.shape = box
		col_shape.position = Vector3(0.0, (sz.y - BASE_SINK_M) * 0.5, 0.0)
		holder.add_child(col_shape)

		var obs_mat: ShaderMaterial = PaintedLook.make_ground("painted_stone.gdshader", {
			"stone_tex": stone_tex,
			"tint": spec["tint"] as Color,
			"tile_m": 2.1,
			"moss": float(spec["moss"]),
		})
		var obs_mi: MeshInstance3D = MeshInstance3D.new()
		obs_mi.name = "DressedStoneBlockMesh"
		obs_mi.mesh = _build_chamfered_stone_block_mesh(sz)
		obs_mi.material_override = obs_mat
		obs_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		holder.add_child(obs_mi)

	return course_root


static func _build_solid_stairway_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half_w: float = STAIR_WIDTH_M * 0.5
	var y_bot: float = -BASE_SINK_M
	var uv_scale: float = 0.55
	var col_top: Color = Color(1.0, 1.0, 1.0, 1.0)
	var col_crease: Color = Color(0.84, 0.82, 0.80, 1.0)
	var col_riser_top: Color = Color(0.96, 0.94, 0.92, 1.0)
	var col_riser_bot: Color = Color(0.80, 0.78, 0.76, 1.0)
	var col_side_top: Color = Color(0.95, 0.93, 0.90, 1.0)
	var col_side_bot: Color = Color(0.76, 0.74, 0.72, 1.0)

	for i: int in range(STAIR_STEP_COUNT):
		var z0: float = float(i) * STAIR_TREAD_DEPTH_M
		var depth: float = STAIR_TOP_LANDING_DEPTH_M if i == STAIR_STEP_COUNT - 1 else STAIR_TREAD_DEPTH_M
		var z1: float = z0 + depth
		var y_top: float = float(i + 1) * STAIR_STEP_RISE_M
		var y_prev: float = float(i) * STAIR_STEP_RISE_M if i > 0 else y_bot
		var bev: float = 0.022

		# Front vertical riser (-Z face) from y_prev up to y_top - bev.
		_add_quad(
			st,
			Vector3(-half_w, y_prev, z0),
			Vector3(half_w, y_prev, z0),
			Vector3(half_w, y_top - bev, z0),
			Vector3(-half_w, y_top - bev, z0),
			Vector3(0.0, 0.0, -1.0),
			col_riser_bot, col_riser_bot, col_riser_top, col_riser_top,
			uv_scale
		)
		# Subtle chamfered front nosing bevel catching sunlit highlight.
		_add_quad(
			st,
			Vector3(-half_w, y_top - bev, z0),
			Vector3(half_w, y_top - bev, z0),
			Vector3(half_w, y_top, z0 + bev),
			Vector3(-half_w, y_top, z0 + bev),
			Vector3(0.0, 0.707, -0.707),
			col_top, col_top, col_top, col_top,
			uv_scale
		)
		# Flat walkable stone tread (+Y face).
		var tread_back_col: Color = col_crease if i < STAIR_STEP_COUNT - 1 else col_top
		_add_quad(
			st,
			Vector3(-half_w, y_top, z0 + bev),
			Vector3(half_w, y_top, z0 + bev),
			Vector3(half_w, y_top, z1),
			Vector3(-half_w, y_top, z1),
			Vector3(0.0, 1.0, 0.0),
			col_top, col_top, tread_back_col, tread_back_col,
			uv_scale
		)
		# Solid left side cheek (-X face) all the way from ground (y_bot) to y_top.
		_add_quad(
			st,
			Vector3(-half_w, y_bot, z1),
			Vector3(-half_w, y_bot, z0),
			Vector3(-half_w, y_top, z0),
			Vector3(-half_w, y_top, z1),
			Vector3(-1.0, 0.0, 0.0),
			col_side_bot, col_side_bot, col_side_top, col_side_top,
			uv_scale
		)
		# Solid right side cheek (+X face) all the way from ground (y_bot) to y_top.
		_add_quad(
			st,
			Vector3(half_w, y_bot, z0),
			Vector3(half_w, y_bot, z1),
			Vector3(half_w, y_top, z1),
			Vector3(half_w, y_top, z0),
			Vector3(1.0, 0.0, 0.0),
			col_side_bot, col_side_bot, col_side_top, col_side_top,
			uv_scale
		)
		# Solid back wall (+Z face) on the top landing down to ground (y_bot).
		if i == STAIR_STEP_COUNT - 1:
			_add_quad(
				st,
				Vector3(half_w, y_bot, z1),
				Vector3(-half_w, y_bot, z1),
				Vector3(-half_w, y_top, z1),
				Vector3(half_w, y_top, z1),
				Vector3(0.0, 0.0, 1.0),
				col_side_bot, col_side_bot, col_side_top, col_side_top,
				uv_scale
			)

	st.generate_tangents()
	return st.commit()


static func _build_chamfered_stone_block_mesh(sz: Vector3) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var hx: float = sz.x * 0.5
	var hz: float = sz.z * 0.5
	var y_top: float = sz.y
	var y_bot: float = -BASE_SINK_M
	var bev: float = 0.024
	var uv_scale: float = 0.65

	var c_top: Color = Color(1.0, 1.0, 1.0, 1.0)
	var c_side_top: Color = Color(0.95, 0.93, 0.90, 1.0)
	var c_side_bot: Color = Color(0.75, 0.73, 0.70, 1.0)

	# Flat top face inset by bev.
	_add_quad(
		st,
		Vector3(-hx + bev, y_top, -hz + bev),
		Vector3(hx - bev, y_top, -hz + bev),
		Vector3(hx - bev, y_top, hz - bev),
		Vector3(-hx + bev, y_top, hz - bev),
		Vector3(0.0, 1.0, 0.0),
		c_top, c_top, c_top, c_top,
		uv_scale
	)
	# 4 top perimeter bevel strips so the slab edges catch the sun cleanly.
	_add_quad(
		st,
		Vector3(-hx, y_top - bev, -hz), Vector3(hx, y_top - bev, -hz),
		Vector3(hx - bev, y_top, -hz + bev), Vector3(-hx + bev, y_top, -hz + bev),
		Vector3(0.0, 0.707, -0.707), c_top, c_top, c_top, c_top, uv_scale
	)
	_add_quad(
		st,
		Vector3(hx, y_top - bev, hz), Vector3(-hx, y_top - bev, hz),
		Vector3(-hx + bev, y_top, hz - bev), Vector3(hx - bev, y_top, hz - bev),
		Vector3(0.0, 0.707, 0.707), c_top, c_top, c_top, c_top, uv_scale
	)
	_add_quad(
		st,
		Vector3(-hx, y_top - bev, hz), Vector3(-hx, y_top - bev, -hz),
		Vector3(-hx + bev, y_top, -hz + bev), Vector3(-hx + bev, y_top, hz - bev),
		Vector3(-0.707, 0.707, 0.0), c_top, c_top, c_top, c_top, uv_scale
	)
	_add_quad(
		st,
		Vector3(hx, y_top - bev, -hz), Vector3(hx, y_top - bev, hz),
		Vector3(hx - bev, y_top, hz - bev), Vector3(hx - bev, y_top, -hz + bev),
		Vector3(0.707, 0.707, 0.0), c_top, c_top, c_top, c_top, uv_scale
	)
	# 4 closed vertical masonry sides down to y_bot.
	_add_quad(
		st,
		Vector3(-hx, y_bot, -hz), Vector3(hx, y_bot, -hz),
		Vector3(hx, y_top - bev, -hz), Vector3(-hx, y_top - bev, -hz),
		Vector3(0.0, 0.0, -1.0), c_side_bot, c_side_bot, c_side_top, c_side_top, uv_scale
	)
	_add_quad(
		st,
		Vector3(hx, y_bot, hz), Vector3(-hx, y_bot, hz),
		Vector3(-hx, y_top - bev, hz), Vector3(hx, y_top - bev, hz),
		Vector3(0.0, 0.0, 1.0), c_side_bot, c_side_bot, c_side_top, c_side_top, uv_scale
	)
	_add_quad(
		st,
		Vector3(-hx, y_bot, hz), Vector3(-hx, y_bot, -hz),
		Vector3(-hx, y_top - bev, -hz), Vector3(-hx, y_top - bev, hz),
		Vector3(-1.0, 0.0, 0.0), c_side_bot, c_side_bot, c_side_top, c_side_top, uv_scale
	)
	_add_quad(
		st,
		Vector3(hx, y_bot, -hz), Vector3(hx, y_bot, hz),
		Vector3(hx, y_top - bev, hz), Vector3(hx, y_top - bev, -hz),
		Vector3(1.0, 0.0, 0.0), c_side_bot, c_side_bot, c_side_top, c_side_top, uv_scale
	)

	st.generate_tangents()
	return st.commit()


static func _add_quad(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	n: Vector3,
	c0: Color,
	c1: Color,
	c2: Color,
	c3: Color,
	uv_scale: float
) -> void:
	var uv0: Vector2 = _project_uv(p0, n, uv_scale)
	var uv1: Vector2 = _project_uv(p1, n, uv_scale)
	var uv2: Vector2 = _project_uv(p2, n, uv_scale)
	var uv3: Vector2 = _project_uv(p3, n, uv_scale)
	# Godot front-face winding: (C - A).cross(B - A) aligns with outward normal n.
	st.set_normal(n)
	st.set_color(c0)
	st.set_uv(uv0)
	st.add_vertex(p0)
	st.set_normal(n)
	st.set_color(c1)
	st.set_uv(uv1)
	st.add_vertex(p1)
	st.set_normal(n)
	st.set_color(c2)
	st.set_uv(uv2)
	st.add_vertex(p2)

	st.set_normal(n)
	st.set_color(c0)
	st.set_uv(uv0)
	st.add_vertex(p0)
	st.set_normal(n)
	st.set_color(c2)
	st.set_uv(uv2)
	st.add_vertex(p2)
	st.set_normal(n)
	st.set_color(c3)
	st.set_uv(uv3)
	st.add_vertex(p3)


static func _project_uv(p: Vector3, n: Vector3, uv_scale: float) -> Vector2:
	if absf(n.y) > 0.5:
		return Vector2(p.x, p.z) * uv_scale
	if absf(n.x) > 0.5:
		return Vector2(p.z, p.y) * uv_scale
	return Vector2(p.x, p.y) * uv_scale
