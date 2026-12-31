class_name CliffPillars
extends Node3D

## Pillars of rock on the steep sides of a hill. The top of each lies at the height of the slope behind it and its foot
## stands deep in the ground, so that only the front is free and the pillars climb the hill in steps.

const MODELS: Array[String] = [ # tools/blender_mcp/painted_flora/build_rocks.py
	"res://assets/tracks/kit/kit_cliff_pillar_a.glb",
	"res://assets/tracks/kit/kit_cliff_pillar_b.glb",
	"res://assets/tracks/kit/kit_cliff_pillar_c.glb",
]
const MODEL_RADIUS_M: float = 1.5
const MODEL_DEPTH_M: float = 9.0
const STEP_M: float = 1.7 # distance of the places that are tried
const STEEP: float = 0.85 # rise per metre from which on a slope is a cliff
const FRONT_M: Vector2 = Vector2(2.2, 7.0) # a pillar shows at least and at most so much of its front

var count: int = 0


## height_at(x, z) gives the drawn ground, is_free(x, z, radius) says whether a pillar may stand there.
func build(area: Rect2, height_at: Callable, is_free: Callable) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4711
	var groups: FastNoiseLite = FastNoiseLite.new()
	groups.seed = 11
	groups.frequency = 0.07
	var spots: Array[Vector3] = [] # x, z, radius
	for iz: int in range(int(area.size.y / STEP_M)):
		for ix: int in range(int(area.size.x / STEP_M)):
			var at: Vector2 = area.position + Vector2(ix + rng.randf(), iz + rng.randf()) * STEP_M
			var radius: float = rng.randf_range(1.0, 2.2)
			if groups.get_noise_2dv(at) > -0.18:
				spots.append(Vector3(at.x, at.y, radius))
	spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z > b.z)
	var taken: Array[Vector3] = []
	var rows: Array[Array] = [[], [], []]
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "CliffPillarsBody"
	for spot: Vector3 in spots:
		var slope: Vector2 = Vector2(
			float(height_at.call(spot.x + 1.5, spot.y)) - float(height_at.call(spot.x - 1.5, spot.y)),
			float(height_at.call(spot.x, spot.y + 1.5)) - float(height_at.call(spot.x, spot.y - 1.5))
		) / 3.0
		if slope.length() < STEEP or not bool(is_free.call(spot.x, spot.y, spot.z)):
			continue
		if taken.any(func(o: Vector3) -> bool: return Vector2(o.x - spot.x, o.y - spot.y).length() < (o.z + spot.z) * 0.60):
			continue
		var up: Vector2 = slope.normalized() * spot.z
		var top: float = float(height_at.call(spot.x + up.x * 0.85, spot.y + up.y * 0.85)) + rng.randf_range(-0.2, 0.7)
		var front: float = top - float(height_at.call(spot.x - up.x * 1.05, spot.y - up.y * 1.05))
		if front < FRONT_M.x:
			continue
		top -= maxf(front - FRONT_M.y, 0.0)
		taken.append(spot)
		# their broad side looks down the hill
		var wide: float = spot.z / MODEL_RADIUS_M
		var turn: float = atan2(up.x, up.y) + rng.randf_range(-0.3, 0.3) + (PI if rng.randf() < 0.5 else 0.0)
		var shape: Basis = Basis(Vector3.UP, turn) * Basis.from_scale(Vector3(wide * rng.randf_range(1.15, 1.7), 1.0, wide))
		rows[taken.size() % rows.size()].append(Transform3D(shape, Vector3(spot.x, top, spot.y)))
		var solid: CollisionShape3D = CollisionShape3D.new()
		var tube: CylinderShape3D = CylinderShape3D.new()
		tube.radius = spot.z * 0.93
		tube.height = MODEL_DEPTH_M
		solid.shape = tube
		solid.position = Vector3(spot.x, top - MODEL_DEPTH_M * 0.5 + 0.15, spot.y)
		body.add_child(solid)
	count = taken.size()
	for k: int in range(rows.size()):
		_draw(MODELS[k], rows[k])
	add_child(body) # with all its shapes, because adding them one by one to a body in the world is slow


func _draw(model: String, places: Array) -> void:
	var copies: MultiMesh = MultiMesh.new()
	copies.transform_format = MultiMesh.TRANSFORM_3D
	copies.mesh = PaintedLook.mesh_of(model)
	copies.instance_count = places.size()
	for i: int in range(places.size()):
		copies.set_instance_transform(i, places[i] as Transform3D)
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = model.get_file().get_basename()
	node.multimesh = copies
	node.material_override = PaintedLook.stone_of("cliff_pillar", null)
	node.visibility_range_end = 480.0
	add_child(node)
