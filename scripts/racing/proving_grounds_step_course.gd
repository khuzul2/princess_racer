extends RefCounted

## Builds the Proving Grounds movement test course (off the race line, reachable on foot and mounted):
## - A 5-step dressed-stone stairway (0.22 m risers, 0.85 m treads) built from un-squashed kit_stone_retaining_wall.glb
##   sunk into the terrace so each step presents its crisp dressed-limestone coping at exact height.
## - Three low step-over obstacles (0.18 m, 0.22 m, 0.27 m; all < 0.30 m) built from un-squashed
##   kit_stone_retaining_wall.glb, kit_ph_moss_limestone_boulder_a.glb, and kit_ph_moss_limestone_boulder_b.glb.

const COURSE_ORIGIN_XZ: Vector2 = Vector2(2.0, 13.6)
const STAIR_STEP_COUNT: int = 5
const STAIR_STEP_RISE_M: float = 0.22
const STAIR_TREAD_DEPTH_M: float = 0.85
const STAIR_WIDTH_M: float = 3.60
const STAIR_TOP_LANDING_DEPTH_M: float = 1.80

const LOW_OBSTACLE_SPECS: Array[Dictionary] = [
	{
		"name": "LowStoneKerb_18cm",
		"glb": TrackKitBuilder.KIT_RETAINING_WALL_GLB,
		"offset_xz": Vector2(-4.6, 0.0),
		"size": Vector3(3.2, 0.18, 0.72),
		"visual_scale": Vector3(0.76, 1.0, 0.90),
	},
	{
		"name": "LowMossySlab_22cm",
		"glb": TrackKitBuilder.KIT_PH_MOSS_BOULDER_A_GLB,
		"offset_xz": Vector2(-4.6, 2.2),
		"size": Vector3(2.4, 0.22, 0.95),
		"visual_scale": Vector3(1.15, 0.85, 0.85),
	},
	{
		"name": "LowLimestoneStep_27cm",
		"glb": TrackKitBuilder.KIT_PH_MOSS_BOULDER_B_GLB,
		"offset_xz": Vector2(-4.6, 4.4),
		"size": Vector3(2.6, 0.27, 0.95),
		"visual_scale": Vector3(1.18, 0.88, 0.88),
	},
]


static func build(parent: Node3D, height_sampler: Callable) -> Node3D:
	var course_root: Node3D = Node3D.new()
	course_root.name = "MovementTestCourse"
	var base_y: float = float(height_sampler.call(COURSE_ORIGIN_XZ.x, COURSE_ORIGIN_XZ.y))
	course_root.position = Vector3(COURSE_ORIGIN_XZ.x, base_y, COURSE_ORIGIN_XZ.y)
	parent.add_child(course_root)

	# 1. Dressed-stone test stairway (+Z climbs up 5 steps of 0.22 m each = 1.10 m top platform).
	var stair_root: Node3D = Node3D.new()
	stair_root.name = "TestStoneStairway"
	course_root.add_child(stair_root)

	var wall_aabb: AABB = _measure_glb_aabb(TrackKitBuilder.KIT_RETAINING_WALL_GLB)
	var wall_sx: float = STAIR_WIDTH_M / maxf(0.1, wall_aabb.size.x)
	var wall_sz: float = (STAIR_TREAD_DEPTH_M + 0.16) / maxf(0.1, wall_aabb.size.z)
	for i: int in range(STAIR_STEP_COUNT):
		var step_h: float = float(i + 1) * STAIR_STEP_RISE_M
		var depth: float = STAIR_TOP_LANDING_DEPTH_M if i == STAIR_STEP_COUNT - 1 else STAIR_TREAD_DEPTH_M
		var z_center: float = float(i) * STAIR_TREAD_DEPTH_M + depth * 0.5
		var target_size: Vector3 = Vector3(STAIR_WIDTH_M, step_h, depth)
		var vis_sz: float = (depth + 0.12) / maxf(0.1, wall_aabb.size.z) if i == STAIR_STEP_COUNT - 1 else wall_sz
		var step_node: Node3D = _spawn_sunk_kit_block(
			stair_root,
			"StairStep_%02d" % (i + 1),
			TrackKitBuilder.KIT_RETAINING_WALL_GLB,
			wall_aabb,
			Vector3(0.0, 0.0, z_center),
			target_size,
			Vector3(wall_sx, 1.0, vis_sz)
		)
		if step_node != null:
			step_node.set_meta("step_top_y_local", step_h)

	# 2. Three low step-over obstacles (< 0.30 m) laid out in a straight lane beside the stairway.
	var low_root: Node3D = Node3D.new()
	low_root.name = "TestLowObstacles"
	course_root.add_child(low_root)

	for spec: Dictionary in LOW_OBSTACLE_SPECS:
		var glb_path: String = String(spec["glb"])
		var aabb: AABB = _measure_glb_aabb(glb_path)
		var off_xz: Vector2 = spec["offset_xz"] as Vector2
		var sz: Vector3 = spec["size"] as Vector3
		var v_sc: Vector3 = spec["visual_scale"] as Vector3
		var obs_node: Node3D = _spawn_sunk_kit_block(
			low_root,
			String(spec["name"]),
			glb_path,
			aabb,
			Vector3(off_xz.x, 0.0, off_xz.y),
			sz,
			v_sc
		)
		if obs_node != null:
			obs_node.set_meta("obstacle_height_m", sz.y)

	return course_root


static func _spawn_sunk_kit_block(
	parent: Node3D,
	node_name: String,
	glb_path: String,
	raw_aabb: AABB,
	local_base_center: Vector3,
	target_size: Vector3,
	visual_scale: Vector3
) -> Node3D:
	var holder: StaticBody3D = StaticBody3D.new()
	holder.name = node_name
	holder.position = local_base_center
	parent.add_child(holder)

	# Exact box collider matching the target riser/obstacle height so step-up is crisp and deterministic.
	var col_shape: CollisionShape3D = CollisionShape3D.new()
	col_shape.name = "StepCourseCollider"
	var box: BoxShape3D = BoxShape3D.new()
	box.size = target_size
	col_shape.shape = box
	col_shape.position = Vector3(0.0, target_size.y * 0.5, 0.0)
	holder.add_child(col_shape)

	# Sink the full-proportion sculpted .glb so its top surface aligns cleanly with target_size.y (zero vertical squashing).
	var raw_center: Vector3 = raw_aabb.position + raw_aabb.size * 0.5
	var raw_top_y: float = raw_aabb.position.y + raw_aabb.size.y
	var vis_pos: Vector3 = Vector3(
		-raw_center.x * visual_scale.x,
		target_size.y - raw_top_y * visual_scale.y,
		-raw_center.z * visual_scale.z
	)
	var inst: Node3D = TrackKitBuilder.instantiate_glb_prop(
		holder,
		glb_path,
		vis_pos,
		Vector3.ZERO,
		visual_scale,
		0.0,
		false,
		true,
		220.0,
		false
	)
	if inst != null:
		inst.name = "KitVisual"
	return holder


static func _measure_glb_aabb(glb_path: String) -> AABB:
	var ps: PackedScene = TrackKitBuilder.load_cached_glb(glb_path)
	if ps == null:
		return AABB(Vector3(-0.5, 0.0, -0.5), Vector3.ONE)
	var inst: Node3D = ps.instantiate() as Node3D
	if inst == null:
		return AABB(Vector3(-0.5, 0.0, -0.5), Vector3.ONE)
	var merged: AABB = AABB()
	var has_any: bool = false
	var stack: Array[Array] = [[inst, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back() as Array
		var node: Node = item[0] as Node
		var xf: Transform3D = item[1] as Transform3D
		if node is Node3D and node != inst:
			xf = xf * (node as Node3D).transform
		if node is MeshInstance3D:
			var mi: MeshInstance3D = node as MeshInstance3D
			if mi.mesh != null:
				var b: AABB = xf * mi.mesh.get_aabb()
				if not has_any:
					merged = b
					has_any = true
				else:
					merged = merged.merge(b)
		for ch: Node in node.get_children():
			stack.append([ch, xf])
	inst.free()
	if not has_any:
		return AABB(Vector3(-0.5, 0.0, -0.5), Vector3.ONE)
	return merged
