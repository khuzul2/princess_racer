class_name PaintedCourt
extends RefCounted

## What one rides past from near: balustrades in unbroken runs, planters full of flowers and the half-timbered houses.
## PaintedLandscape collects the places of the old kit models; build() sets the new ones there when all of them stand.

const KIT: String = "res://assets/tracks/kit/kit_%s.glb" # built by build_court.py and build_houses.py in tools/blender_mcp/painted_flora/
const SPANS: Dictionary[String, float] = {"court_span_6": 1.85, "court_span_8": 2.45} # a span and its length between two piers
const PIER_M: float = 0.43 # width of a pier
const PIER_TOP_M: float = 1.15
const LINK_M: float = 4.7 # places of one run lie no further apart
const HALVE_M: float = 3.3 # and two spans go between them from here on
const ALONE_M: float = 2.15 # from pier to pier of a balustrade without neighbours
const BOWL: float = 0.80 # size of a bowl on a pier
const COURT_M: float = 24.0 # houses nearer to its middle look at the court
const SEEN_M: float = 290.0
const HOUSE_SEEN_M: float = 350.0

var grounds: RoyalProvingGrounds
var _parapets: Array[Node3D] = []
var _planters: Array[Node3D] = []
var _houses: Dictionary[Node3D, String] = {} # with the kind of their roof
var _lamps: Array[Node3D] = []
var _meshes: Dictionary[String, Mesh] = {}
var _extras: Dictionary[String, Dictionary] = {} # what a model says about itself
var _flowers: int = 0


func _init(owner_of_track: RoyalProvingGrounds) -> void:
	grounds = owner_of_track


## An empty node in place of a balustrade, an urn, a cottage or a lamp of the kit; null for everything else.
func stand_in_for(glb_path: String) -> Node3D:
	var spot: Node3D = Node3D.new()
	match glb_path:
		TrackKitBuilder.KIT_BALUSTRADE_GLB:
			spot.name = "BalustradeSpot"
			_parapets.append(spot)
		TrackKitBuilder.KIT_FLOWER_URN_GLB:
			spot.name = "PlanterSpot"
			_planters.append(spot)
		TrackKitBuilder.KIT_COTTAGE_A_GLB:
			spot.name = "HouseSpot"
			_houses[spot] = "straw"
		TrackKitBuilder.KIT_COTTAGE_B_GLB:
			spot.name = "HouseSpot"
			_houses[spot] = "tile"
		TrackKitBuilder.KIT_STREETLAMP_GLB:
			spot.name = "LampSpot"
			_lamps.append(spot)
		_:
			spot.free()
			return null
	return spot


## height_at: gives the drawn ground at x and z.
func build(flora: PaintedFlora, height_at: Callable) -> void:
	var count: Dictionary[String, int] = {"straw": 0, "tile": 0}
	for spot: Node3D in _houses:
		var at_court: bool = _flat(spot.global_position).length() < COURT_M
		var roof: String = _houses[spot]
		if not at_court:
			count[roof] += 1
		_build_house(spot, roof, 1 if at_court else 2 - count[roof] % 2, at_court, flora, height_at)
	var left: Array[Node3D] = _planters.duplicate()
	for run: Array[Node3D] in _runs():
		_build_run(run, left, flora)
	for spot: Node3D in left:
		var size: float = spot.global_transform.basis.y.length()
		_place("court_planter", spot, spot.global_transform)
		_make_solid(spot, Vector3(0.86, 1.44, 0.86) * size, spot.global_transform.orthonormalized().translated_local(Vector3(0.0, 0.72 * size, 0.0)))
		_plant(flora, spot.global_transform * Vector3(0.0, 1.40, 0.0), size)
	for i: int in range(_lamps.size()):
		_build_model("court_lamp", _lamps[i], _lamps[i].global_transform, flora, height_at, 0.17 * i)
	_parapets.clear()
	_planters.clear()
	_houses.clear()
	_lamps.clear()


## Places that follow one another along their own direction, in order.
func _runs() -> Array[Array]:
	var left: Array[Node3D] = _parapets.duplicate()
	var runs: Array[Array] = []
	while not left.is_empty():
		var run: Array[Node3D] = [left.pop_front()]
		for ahead: bool in [true, false]:
			var next: Node3D = _next_of(run[-1] if ahead else run[0], run, left, ahead)
			while next != null:
				left.erase(next)
				if ahead:
					run.append(next)
				else:
					run.push_front(next)
				next = _next_of(run[-1] if ahead else run[0], run, left, ahead)
		runs.append(run)
	return runs


func _next_of(from: Node3D, run: Array[Node3D], left: Array[Node3D], ahead: bool) -> Node3D:
	var axis: Vector2 = _flat(from.global_transform.basis.z).normalized()
	if run.size() > 1: # on in the direction of the run
		axis = _flat(from.global_position - (run[-2] if ahead else run[1]).global_position).normalized()
	var best: Node3D = null
	var best_m: float = LINK_M
	for spot: Node3D in left:
		var way: Vector2 = _flat(spot.global_position - from.global_position)
		var along: float = way.normalized().dot(axis)
		if way.length() < best_m and (along > 0.85 or (run.size() == 1 and ahead and along < -0.85)):
			best = spot
			best_m = way.length()
	return best


## Piers at the places, spans between them, and a bowl of flowers on the pier that is nearest to a planter.
func _build_run(run: Array[Node3D], planters: Array[Node3D], flora: PaintedFlora) -> void:
	var joints: PackedVector3Array = []
	var homes: Array[Node3D] = [] # the place each of them belongs to
	for i: int in range(run.size()):
		var here: Vector3 = run[i].global_position
		if i > 0 and _flat(here - joints[-1]).length() > HALVE_M:
			var between: Vector3 = (here + joints[-1]) * 0.5
			between.y = RoyalProvingGrounds.sample_terrain_height(between.x, between.z) - 0.06
			joints.append(between)
			homes.append(run[i])
		joints.append(here)
		homes.append(run[i])
	if joints.size() == 1: # one that stands alone
		var half: Vector3 = run[0].global_transform.basis.z * ALONE_M * 0.5
		joints = [joints[0] - half, joints[0] + half]
		homes.append(run[0])
	var tops: Dictionary[int, bool] = {} # piers that carry a bowl
	for spot: Node3D in planters.duplicate():
		for i: int in range(joints.size()):
			var near_m: float = _flat(joints[i] - spot.global_position).length()
			if near_m < 1.3 and absf(joints[i].y - spot.global_position.y) < 1.5 and not tops.has(i):
				tops[i] = true
				planters.erase(spot)
				break
	var last: int = joints.size() - 1
	for i: int in range(joints.size()):
		var way: Vector3 = (joints[mini(i + 1, last)] - joints[maxi(i - 1, 0)])
		var turned: Basis = Basis.looking_at(Vector3(way.x, 0.0, way.z), Vector3.UP)
		_place("court_pier", homes[i], Transform3D(turned, joints[i]))
		var top: Vector3 = joints[i] + Vector3(0.0, PIER_TOP_M, 0.0)
		if tops.has(i):
			_place("court_bowl", homes[i], Transform3D(turned.scaled(Vector3.ONE * BOWL), top))
			_make_solid(homes[i], Vector3(0.66, 0.9, 0.66), Transform3D(turned, top + Vector3(0.0, 0.45, 0.0)))
			_plant(flora, top + Vector3(0.0, 0.60 * BOWL, 0.0), BOWL)
		elif i == 0 or i == last:
			_place("court_ball", homes[i], Transform3D(turned, top))
		if i < last:
			_build_span(joints[i], joints[i + 1], homes[i + 1])


func _build_span(from: Vector3, to: Vector3, home: Node3D) -> void:
	var way: Vector3 = to - from
	var flat: Vector3 = Vector3(way.x, 0.0, way.z)
	var clear: float = flat.length() - PIER_M
	var piece: String = "court_span_6" if clear < 2.15 else "court_span_8"
	var across: Vector3 = Vector3.UP.cross(flat).normalized()
	# its balusters stand upright and its rails follow the slope
	var tilted: Basis = Basis(across, Vector3.UP, way / flat.length() * clear / SPANS[piece])
	_place(piece, home, Transform3D(tilted, (from + to) * 0.5))
	var along: Vector3 = way.normalized()
	var up: Vector3 = along.cross(across)
	var tall: float = 1.35 * up.y
	_make_solid(home, Vector3(0.56, tall, way.length()), Transform3D(Basis(across, up, along), (from + to) * 0.5 + Vector3(0.0, 0.43, 0.0)))


## A house on the place of an old cottage, its door where that one had it. At the court the tall one looks at the court, and
## the cottage, which has a stall close to both sides, turns its gable there.
func _build_house(spot: Node3D, roof: String, number: int, at_court: bool, flora: PaintedFlora, height_at: Callable) -> void:
	var piece: String = "house_%s_%d" % [roof, number]
	var size: float = spot.global_transform.basis.y.length()
	var here: Vector3 = spot.global_position
	var ahead: Vector3 = spot.global_transform.basis.x if roof == "straw" else -spot.global_transform.basis.z
	if at_court:
		ahead = -here if roof == "tile" else here.cross(Vector3.UP)
	ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
	here.y = height_at.call(here.x + ahead.x * 3.3 * size, here.z + ahead.z * 3.3 * size) # level with the ground before the door
	var place: Transform3D = Transform3D(Basis.looking_at(-ahead).scaled(Vector3.ONE * size), here)
	_build_model(piece, spot, place, flora, height_at, 0.0, HOUSE_SEEN_M)
	# a planter that would stand in its walls moves out in front of it, towards the court
	var hull: AABB = _meshes[piece].get_aabb().grow(0.35)
	for other: Node3D in _planters:
		var way: Vector3 = Vector3(here.x, 0.0, here.z).normalized() * -0.25
		while absf(other.global_position.y - here.y) < 2.0 and hull.has_point(place.affine_inverse() * (other.global_position + Vector3.UP)):
			other.global_position += way


## A model with the plants and the solid boxes that it brings. petal: shifts the colours of its flowers.
func _build_model(
	piece: String, spot: Node3D, place: Transform3D, flora: PaintedFlora, height_at: Callable, petal: float = 0.0, seen_m: float = SEEN_M
) -> void:
	_place(piece, spot, place, seen_m)
	var size: float = place.basis.y.length()
	for row: Array in _extras[piece].get("solid", []):
		var box: Transform3D = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(row[6])), Vector3(row[0], row[1], row[2]) * size)
		_make_solid(spot, Vector3(row[3], row[4], row[5]) * size, place.orthonormalized() * box)
	for row: Array in _extras[piece].get("plants", []):
		var foot: Vector3 = place * Vector3(row[1], row[2], row[3])
		if float(row[2]) < 0.1: # at the foot of a wall
			foot.y = height_at.call(foot.x, foot.z) - 0.05
		flora.add(row[0], foot, float(row[4]) * size, fposmod(float(row[5]) + petal, 1.0))


func _place(piece: String, home: Node3D, place: Transform3D, seen_m: float = SEEN_M) -> void:
	if not _meshes.has(piece):
		var scene: Node = (load(KIT % piece) as PackedScene).instantiate()
		var model: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		_meshes[piece] = model.mesh
		_extras[piece] = model.get_meta(&"extras", {})
		scene.free()
	var part: MeshInstance3D = MeshInstance3D.new()
	part.name = piece.to_pascal_case()
	part.mesh = _meshes[piece]
	part.material_override = PaintedLook.stone_of("kit_" + piece.get_slice("_", 0), null)
	part.visibility_range_end = seen_m
	home.add_child(part, true)
	part.global_transform = place


func _make_solid(home: Node3D, size: Vector3, place: Transform3D) -> void:
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = box
	var body: StaticBody3D = home.get_node_or_null("PropJoltStaticBody3D") as StaticBody3D
	if body == null:
		body = StaticBody3D.new()
		body.name = "PropJoltStaticBody3D"
		home.add_child(body)
		body.global_transform = Transform3D(Basis.IDENTITY, home.global_position)
	shape.transform = body.global_transform.affine_inverse() * place
	body.add_child(shape)


func _plant(flora: PaintedFlora, foot: Vector3, size: float) -> void:
	_flowers += 1
	match _flowers % 3:
		0: # blue and violet
			flora.add("hydrangea", foot - Vector3(0.0, 0.06, 0.0), 0.62 * size, fmod(_flowers * 0.37, 1.0))
		1: # red
			flora.add("rose_low", foot, 0.98 * size, 0.10 + 0.05 * fmod(_flowers * 0.61, 1.0), 1.15)
		2: # white and pink
			flora.add("rose_low", foot, 0.98 * size, 0.60 + 0.30 * fmod(_flowers * 0.61, 1.0), 1.15)


static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
