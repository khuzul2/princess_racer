class_name PaintedLandscape
extends Node3D

## The painted landscape of the Royal Proving Grounds: forest, single trees, hedges, flower beds, strokes on the meadow
## and mountains. The builders of the track set the trees and hedges of the kit as always. This class takes their places
## (stand_in_for) and, once everything else stands, plants painted ones there (plant).

const VALLEY_HALF_M: float = 220.0 # the maps of the valley cover 440 x 440 m
const ROAD_FAR_M: float = 14.0 # greater distances to the road are not measured
const ROAD_CELL_M: float = 2.0
const BUSH_CELL_M: float = 3.0
const PROP_CELL_M: float = 8.0
const SOLID_WITHIN_M: float = 258.0 # nobody flies farther out, see WorldBoundaryWindGuard3D
const CROWN_CLEAR_M: float = 3.0 # above the highest ground below a crown: riders pass below every crown
const TREE_OFF_ROAD_M: float = 9.6 # the least distance of a forest tree to the middle of the road
const REACH: Array[float] = [0.65, 0.82, 1.0, 1.3] # how far plants keep their full models, by GraphicsManager.ClothLodTier
const DAY_AIR: Vector3 = Vector3(0.319, 0.571, 0.888) # air in front of the mountains by day, a linear colour of the picture

const OLD_OAK_TALL_M: float = 7.758
const OLD_SAKURA_TALL_M: float = 10.519
const OLD_HEDGE: AABB = AABB(Vector3(-0.886, 0.0, -1.148), Vector3(1.773, 1.361, 2.297))
const TREE_TALL_M: Dictionary[String, float] = {
	"tree_linden": 9.05, "tree_sakura": 9.37, "tree_sakura_young": 8.74, "tree_birch": 10.27,
	"tree_poplar": 13.95, "tree_willow": 8.60, "tree_fir": 11.94, "tree_apple": 5.53,
}
const GROUND_LAYER: int = 2 # solid bodies that are the ground itself, hills and cliff, lie on this physics layer, too
const SKY_VALUES: Array[StringName] = [ # of shaders/painted_sky.gdshaderinc
	&"painted_sky", &"use_vista_panorama", &"is_twilight_sky", &"vista_panorama_tex", &"vista_yaw_offset", &"vista_repeat_count", &"sky_zenith",
	&"sky_mid", &"sky_horizon", &"cloud_lit", &"cloud_shadow", &"mood_grade_strength", &"sky_cloud_recede", &"sun_direction"
]
## How the light moods colour paint in the sun and in the shade; the mood Meadowbrook shows it as it was painted.
const MOOD_TINTS: Dictionary[String, Array] = {
	"meadowbrook_pavilion": [Vector3(1.0, 1.0, 1.0), Vector3(1.0, 1.0, 1.0)],
	"celestial_eyrie": [Vector3(0.97, 1.00, 1.06), Vector3(0.92, 0.98, 1.12)],
	"royal_rose_garden": [Vector3(1.06, 0.97, 0.94), Vector3(1.08, 0.92, 1.04)],
	"sakura_komorebi": [Vector3(1.04, 0.96, 1.01), Vector3(1.02, 0.90, 1.12)],
	"royal_atelier": [Vector3(1.05, 0.94, 0.90), Vector3(0.98, 0.84, 0.94)],
	"golden_forest": [Vector3(1.12, 0.99, 0.70), Vector3(0.98, 0.86, 0.80)],
	"sunset_terrace": [Vector3(1.18, 0.80, 0.56), Vector3(0.74, 0.55, 0.84)],
	"twilight_cinema": [Vector3(0.98, 0.68, 0.64), Vector3(0.48, 0.44, 0.82)],
	"moonlit_pond": [Vector3(0.42, 0.58, 0.92), Vector3(0.21, 0.29, 0.58)],
}

const OAK_BECOMES: PackedStringArray = [
	"tree_linden", "tree_apple", "tree_birch", "tree_linden", "tree_poplar", "tree_linden", "tree_apple", "tree_birch",
]

var grounds: RoyalProvingGrounds = null

var _valley: PaintedFlora = PaintedFlora.new(41)
var _hills: PaintedFlora = PaintedFlora.new(43) # trees on the outer hills, which a setting can hide
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _tree_spots: Array[Node3D] = []
var _hedge_spots: Array[Node3D] = []
var _court: PaintedCourt # balustrades, planters and the like
var _valley_crowns: Array[Vector3] = [] # x, z and radius
var _hill_crowns: Array[Vector3] = []
var _crown_rows: Image = Image.create(220, 220, false, Image.FORMAT_RGBA8) # trees from above for the brook, a dot for 2 x 2 m
var _trunks: Image = Image.create(880, 880, false, Image.FORMAT_R8) # and their trunks, a dot for half a metre
var _trunk_tops: PackedVector3Array = PackedVector3Array() # where the lowest boughs of every tree begin
var _valley_domes: Array[Array] = [] # the crowns of the valley: middle, half their height, radius and palette row
var _forest_body: StaticBody3D = StaticBody3D.new()
var _hill_body: StaticBody3D = StaticBody3D.new()
var _trunk_shape: CylinderShape3D = CylinderShape3D.new()
var _crown_shape: SphereShape3D = SphereShape3D.new()

var _heights: PackedFloat32Array = PackedFloat32Array() # corners of the ground mesh, row by row
var _fine: FineGround
var _road: PackedFloat32Array = PackedFloat32Array() # distance to the middle of the road
var _road_side: int = int(VALLEY_HALF_M * 2.0 / ROAD_CELL_M) + 1
var _props: Dictionary[Vector2i, Array] = {} # cell -> boxes of houses, walls and fences: way into the box, the box
var _bushes: Dictionary[Vector2i, PackedVector3Array] = {} # cell -> x, z and radius
var _small_kinds: PackedStringArray = PackedStringArray()
var _small_places: PackedVector3Array = PackedVector3Array()
var _small_looks: PackedVector2Array = PackedVector2Array() # size and petal colour


func _init(owner_of_track: RoyalProvingGrounds) -> void:
	name = "PaintedLandscape"
	grounds = owner_of_track
	_court = PaintedCourt.new(owner_of_track)
	_rng.seed = 41
	_trunk_shape.radius = 0.5
	_trunk_shape.height = 1.0
	_crown_shape.radius = 1.0
	_crown_rows.fill(Color(0.0, 0.0, 1.0, 0.0)) # no crown: it begins above its end
	_forest_body.name = "ForestJoltCompoundBody"
	_hill_body.name = "HillJoltCompoundBody"
	_valley.name = "ValleyPlants"
	_hills.name = "HillPlants"
	for part: Node3D in [_valley, _hills]:
		add_child(part)


# --- places the builders of the track give


## An empty node for a tree, a hedge or a piece of the court; null for everything else. The builder moves and turns it as it
## likes.
func stand_in_for(glb_path: String) -> Node3D:
	var spot: Node3D = Node3D.new()
	match glb_path:
		TrackKitBuilder.KIT_OAK_TREE_GLB:
			spot.name = "TreeSpot"
			_tree_spots.append(spot)
		TrackKitBuilder.KIT_SAKURA_TREE_GLB:
			spot.name = "SakuraSpot"
			spot.set_meta(&"sakura", true)
			_tree_spots.append(spot)
		TrackKitBuilder.KIT_ROSE_HEDGEROW_GLB:
			spot.name = "HedgeSpot"
			_hedge_spots.append(spot)
		_:
			spot.free()
			return _court.stand_in_for(glb_path)
	return spot


## The corners of the ground mesh, so that plants stand exactly on it.
func take_ground(rows: Array[PackedVector3Array], fine: FineGround) -> void:
	_fine = fine
	_heights.clear()
	for row: PackedVector3Array in rows:
		for corner: Vector3 in row:
			_heights.append(corner.y)


## The height of the drawn ground; finer: with its small pieces, see FineGround.
func height_at(x: float, z: float, finer: bool = true) -> float:
	var side: int = RoyalProvingGrounds.TERRAIN_GRID_N
	var fx: float = clampf((x / RoyalProvingGrounds.TERRAIN_EXTENT_M + 0.5) * side, 0.0, side - 0.001)
	var fz: float = clampf((z / RoyalProvingGrounds.TERRAIN_EXTENT_M + 0.5) * side, 0.0, side - 0.001)
	var at: int = int(fz) * (side + 1) + int(fx)
	fx -= floorf(fx)
	fz -= floorf(fz)
	if finer and _fine.cells.has(at):
		return _fine.height(at, fx, fz)
	return FineGround.between(_heights[at], _heights[at + 1], _heights[at + side + 2], _heights[at + side + 1], fx, fz)


## Distance to the middle of the road in metres, at most ROAD_FAR_M.
func road_at(x: float, z: float) -> float:
	if _road.is_empty():
		_measure_road()
	var fx: float = (x + VALLEY_HALF_M) / ROAD_CELL_M
	var fz: float = (z + VALLEY_HALF_M) / ROAD_CELL_M
	if fx < 0.0 or fz < 0.0 or fx >= _road_side - 1 or fz >= _road_side - 1:
		return ROAD_FAR_M
	var at: int = int(fz) * _road_side + int(fx)
	fx -= floorf(fx)
	fz -= floorf(fz)
	return lerpf(lerpf(_road[at], _road[at + 1], fx), lerpf(_road[at + _road_side], _road[at + _road_side + 1], fx), fz)


func _measure_road() -> void:
	_road.resize(_road_side * _road_side)
	_road.fill(ROAD_FAR_M)
	var track: TrackSplineRibbon3D = grounds.spline_track
	for i: int in range(track._sampled_points.size() - 1):
		var a3: Vector3 = track.to_global(track._sampled_points[i])
		var b3: Vector3 = track.to_global(track._sampled_points[i + 1])
		var a: Vector2 = Vector2(a3.x, a3.z)
		var b: Vector2 = Vector2(b3.x, b3.z)
		var low: Vector2 = (a.min(b) + Vector2.ONE * (VALLEY_HALF_M - ROAD_FAR_M)) / ROAD_CELL_M
		var high: Vector2 = (a.max(b) + Vector2.ONE * (VALLEY_HALF_M + ROAD_FAR_M)) / ROAD_CELL_M
		for gz: int in range(maxi(0, ceili(low.y)), mini(_road_side - 1, floori(high.y)) + 1):
			for gx: int in range(maxi(0, ceili(low.x)), mini(_road_side - 1, floori(high.x)) + 1):
				var p: Vector2 = Vector2(gx, gz) * ROAD_CELL_M - Vector2.ONE * VALLEY_HALF_M
				var d: float = p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
				if d < _road[gz * _road_side + gx]:
					_road[gz * _road_side + gx] = d


# --- planting


## Forest places that were chosen for the oaks, cherry trees and shrubs of the kit. They become groves of eight kinds.
func plant_forest(oaks: Array[Transform3D], sakuras: Array[Transform3D], shrubs: Array[Transform3D], on_hills: bool) -> void:
	for place: Transform3D in oaks:
		_plant_forest_tree(place, false, on_hills)
	for place: Transform3D in sakuras:
		_plant_forest_tree(place, true, on_hills)
	for place: Transform3D in shrubs:
		var far_out: bool = Vector2(place.origin.x, place.origin.z).length() > 200.0
		if on_hills or far_out:
			var at: Vector3 = place.origin - Vector3(0.0, 0.1, 0.0)
			var size: float = place.basis.y.length() * _rng.randf_range(1.0, 1.7)
			var petal: float = _rng.randf()
			if road_at(at.x, at.z) >= 8.2:
				(_hills if on_hills else _valley).add("bush_round", at, size, petal)
		else:
			_plant_shrub(place.origin, 5.4 * place.basis.x.length())


## Call it when all houses, walls and other props stand.
func plant(loader: RoyalLoadingScreen = null) -> void:
	_build_cliff()
	_court.build(_valley, height_at)
	for body: StaticBody3D in [_forest_body, _hill_body]:
		add_child(body) # only now: inside the world every new shape would sort all of them again
	_find_props()
	_plant_single_trees()
	_plant_hedges()
	_plant_mill_hill()
	if loader != null and loader.should_yield():
		await loader.yield_frame()
	await _plant_beds(loader)
	for i: int in range(_small_kinds.size()):
		var place: Vector3 = _small_places[i]
		if not _in_bush(place.x, place.z, 0.84, 0.0):
			_valley.add(_small_kinds[i], place, _small_looks[i].x, _small_looks[i].y)
	_plant_shore()
	await _valley.build(loader)
	await _hills.build(loader)
	var meadow: PaintedMeadow = PaintedMeadow.new(self)
	add_child(meadow)
	await meadow.build(loader)
	for list: Variant in [_small_kinds, _small_places, _small_looks, _bushes, _props, _tree_spots, _hedge_spots]:
		list.clear()
	_map_crowns()
	_build_mountains()


func _plant_single_trees() -> void:
	var i: int = 0
	for spot: Node3D in _tree_spots:
		i += 1
		var was: Transform3D = spot.global_transform
		var x: float = was.origin.x
		var z: float = was.origin.z
		var stretch: float = was.basis.y.length()
		if stretch < 0.6:
			# small oaks on the rims of the waterfalls: only their crowns looked out of the rock
			var size: float = clampf(stretch * 4.0, 0.9, 1.7)
			_valley.add("bush_round", was.origin + Vector3(0.0, stretch * 2.9 - 0.15, 0.0), size, _rng.randf())
			continue
		var is_sakura: bool = spot.has_meta(&"sakura")
		var tall: float = stretch * (OLD_SAKURA_TALL_M if is_sakura else OLD_OAK_TALL_M)
		var kind: String = OAK_BECOMES[i % OAK_BECOMES.size()]
		if is_sakura:
			kind = "tree_sakura_young" if i % 5 == 2 else "tree_sakura"
		elif absf(z - RoyalProvingGrounds.sample_brook_center_z(x)) < 17.0:
			kind = "tree_willow"
		elif was.origin.y > 9.0:
			kind = "tree_fir"
		var size: float = clampf(tall / TREE_TALL_M[kind] * 1.02, 0.7, 2.2)
		if kind == "tree_apple":
			size = minf(size, 1.35)
		elif kind == "tree_poplar":
			size = clampf(tall * 1.35 / TREE_TALL_M[kind], 0.8, 1.7)
		var foot: Vector3 = Vector3(x, height_at(x, z) - 0.05, z)
		_valley.add(kind, foot, size)
		_note_crown(_valley_crowns, kind, foot, size)
		_note_bush(x, z, 0.6 * size)
		var body: StaticBody3D = spot.get_parent() as StaticBody3D
		if body != null: # a tree of add_countryside_tree brings a body with the shapes of the old model
			for shape: Node in body.get_children():
				if shape is CollisionShape3D:
					shape.free()
		else:
			body = StaticBody3D.new()
			body.name = "PropJoltStaticBody3D"
			spot.global_transform = Transform3D(Basis.IDENTITY, foot)
			spot.add_child(body)
		_make_solid(body, kind, foot - body.global_position, size)
		for k: int in range(16): # ferns and grass at its foot
			var turn: float = float(k) * 2.4 + _rng.randf() * 0.5
			var away: float = size * (0.62 + 1.9 * pow(_rng.randf(), 1.2))
			_plant_small("fern" if k % 5 < 2 else "grass_tuft", x + cos(turn) * away, z + sin(turn) * away, _rng.randf_range(0.75, 1.25), 0.0)


func _plant_forest_tree(was: Transform3D, is_sakura: bool, on_hills: bool) -> void:
	var p: Vector3 = was.origin
	var grove: float = 0.5 + 0.5 * sin(p.x * 0.031 + 1.3 * sin(p.z * 0.021 + 0.6)) * cos(p.z * 0.034 - 0.9)
	var orchard: float = 0.5 + 0.5 * sin(p.x * 0.052 - p.z * 0.043 + 2.2)
	var a: float = _rng.randf()
	var b: float = _rng.randf()
	var kind: String = "tree_linden"
	if is_sakura or (grove > 0.70 and b < 0.62):
		kind = "tree_sakura" if a < 0.62 else ("tree_sakura_young" if a < 0.88 else "tree_apple")
	elif b < smoothstep(16.0, 46.0, p.y) * 0.62:
		kind = "tree_fir"
	elif grove < 0.24:
		kind = "tree_birch" if a < 0.50 else ("tree_poplar" if a < 0.74 else "tree_linden")
	elif orchard > 0.90 and a < 0.40:
		kind = "tree_apple"
	elif a < 0.10:
		kind = "tree_birch"
	elif a < 0.18:
		kind = "tree_poplar"
	elif a < 0.23:
		kind = "tree_apple"
	var size: float = was.basis.y.length() * _rng.randf_range(0.82, 1.22)
	if kind == "tree_apple":
		size *= 1.35
	elif kind == "tree_poplar" or kind == "tree_sakura":
		size *= 0.92
	var foot: Vector3 = p - Vector3(0.0, 0.12, 0.0)
	var squash: float = _rng.randf_range(0.92, 1.12)
	if on_hills and road_at(p.x, p.z) < TREE_OFF_ROAD_M: # the valley was measured before
		return # after the last random number, so that all other trees stay as they are
	(_hills if on_hills else _valley).add(kind, foot, size, 0.5, squash)
	_note_crown(_hill_crowns if on_hills else _valley_crowns, kind, foot, size)
	if not on_hills:
		_note_bush(p.x, p.z, 0.6 * size)
	if Vector2(p.x, p.z).length() <= SOLID_WITHIN_M:
		_make_solid(_hill_body if on_hills else _forest_body, kind, foot, size, squash)


## A group of bushes. Which ones depends on the place, so roses, hydrangeas and green bushes each have their corners.
func _plant_shrub(middle: Vector3, wide: float) -> void:
	var petal: float = _rng.randf()
	var pick: float = 0.5 + 0.5 * sin(middle.x * 0.081 + 1.7 * sin(middle.z * 0.053)) * cos(middle.z * 0.067 + 0.9)
	var kinds: PackedStringArray = ["bush_round"]
	if pick > 0.66:
		kinds = ["rose_bush", "rose_wide", "bush_round", "rose_low", "rose_bush"]
	elif pick > 0.46:
		kinds = ["bush_round", "rose_low", "bush_round", "rose_wide", "bush_round"]
	elif pick > 0.26:
		kinds = ["hydrangea", "bush_round"]
	for k: int in range(clampi(roundi(pow(wide / 1.9, 1.25)), 1, 5)):
		var turn: float = float(k) * 2.4 + _rng.randf() * 0.7
		var away: float = 0.0 if k == 0 else wide * _rng.randf_range(0.24, 0.40)
		var x: float = middle.x + cos(turn) * away
		var z: float = middle.z + sin(turn) * away
		_plant_bush(kinds[k % kinds.size()], x, z, _rng.randf_range(1.05, 1.55) * (1.25 if k == 0 else 1.0), petal, 0.06)


## The rocks around the hill below the platform of the flying mounts. Their model says what grows on the ledges, see
## tools/blender_mcp/painted_flora/build_eyrie_cliff.py.
func _build_cliff() -> void:
	var middle: Vector2 = RoyalProvingGrounds.EYRIE_CENTER_XZ
	_shade_of_hill(middle)
	for model: String in [TrackKitBuilder.KIT_EYRIE_CLIFF_GLB, TrackKitBuilder.KIT_EYRIE_TERRACE_GLB]:
		var stone: Node3D = TrackKitBuilder.instantiate_glb_prop(
			self, model, Vector3(middle.x, 0.0, middle.y), Vector3.ZERO, Vector3.ONE, 0.0, false, true, 0.0, false
		)
		if stone == null:
			continue
		stone.name = "EyrieCliff" if model == TrackKitBuilder.KIT_EYRIE_CLIFF_GLB else "EyrieTerrace"
		for body: StaticBody3D in stone.find_children("*", "StaticBody3D", true, false):
			body.collision_layer |= GROUND_LAYER
		for part: Node in stone.find_children("*", "MeshInstance3D", true, false):
			for plant_row: Array in (part.get_meta(&"extras", {}) as Dictionary).get("plants", []):
				var kind: String = plant_row[0]
				var foot: Vector3 = Vector3(plant_row[1], plant_row[2], plant_row[3])
				var known: float = height_at(foot.x, foot.z, false) # the model was built on the ground without finer pieces
				var ground: float = height_at(foot.x, foot.z)
				if ground != known and absf(foot.y - known) < 0.4:
					if ground < RoyalProvingGrounds.WATER_SURFACE_Y + 0.08:
						continue
					foot.y += ground - known
				_valley.add(kind, foot, plant_row[4], plant_row[5], plant_row[6])
				if String(PaintedFlora.KINDS[kind]["sort"]) == "tree":
					_note_crown(_valley_crowns, kind, foot, plant_row[4])
					_make_solid(_forest_body, kind, foot, plant_row[4], plant_row[6])


## The ground casts no shadow, so the sun would shine through the hill onto the pool and the meadow behind it. A coarse copy
## of the hill, well below its surface, casts the shadow in its place.
func _shade_of_hill(middle: Vector2) -> void:
	const STEP_M: float = 3.0
	const HALF: int = 15
	var heights: PackedFloat32Array = PackedFloat32Array()
	for i: int in range(-HALF, HALF + 1):
		for j: int in range(-HALF, HALF + 1):
			var p: Vector2 = middle + Vector2(i, j) * STEP_M
			var low: float = height_at(p.x, p.y)
			for side: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
				low = minf(low, height_at(p.x + side.x * STEP_M * 0.5, p.y + side.y * STEP_M * 0.5))
			heights.append(low - 0.8)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(HALF * 2):
		for j: int in range(HALF * 2):
			var corners: PackedVector3Array = PackedVector3Array()
			for c: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]:
				corners.append(Vector3(middle.x + (c.x - HALF) * STEP_M, heights[c.x * (HALF * 2 + 1) + c.y], middle.y + (c.y - HALF) * STEP_M))
			if maxf(maxf(corners[0].y, corners[1].y), maxf(corners[2].y, corners[3].y)) > 1.0:
				for k: int in [0, 1, 2, 0, 2, 3]:
					st.add_vertex(corners[k])
	st.index()
	var shade: MeshInstance3D = MeshInstance3D.new()
	shade.name = "ShadeOfHill"
	shade.mesh = st.commit()
	var both_sides: StandardMaterial3D = StandardMaterial3D.new()
	both_sides.cull_mode = BaseMaterial3D.CULL_DISABLED
	shade.material_override = both_sides
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(shade)


func _plant_hedges() -> void:
	for spot: Node3D in _hedge_spots:
		var was: Transform3D = spot.global_transform
		var middle: Vector3 = was * OLD_HEDGE.get_center()
		var along: Vector3 = was.basis.z * OLD_HEDGE.size.z
		var tall: float = was.basis.y.length() * OLD_HEDGE.size.y
		var foot_y: float = was.origin.y - 0.02
		var petal: float = _rng.randf()
		var number: int = maxi(1, roundi(along.length() / 1.15))
		for k: int in range(number):
			var p: Vector3 = middle + along * ((float(k) + 0.5) / float(number) - 0.5)
			var kind: String = "rose_bush" if k % 2 == 0 else "rose_wide"
			var size: float = clampf(tall / 0.98, 0.75, 1.5) * _rng.randf_range(0.90, 1.10)
			_valley.add(kind, Vector3(p.x, foot_y, p.z), size, petal + _rng.randf_range(-0.05, 0.05))
			_note_bush(p.x, p.z, float(PaintedFlora.KINDS[kind]["wide"]) * size)
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(OLD_HEDGE.size.x * was.basis.x.length() * 0.8, tall * 0.85, along.length())
		var shape: CollisionShape3D = CollisionShape3D.new()
		shape.shape = box
		shape.position = Vector3(0.0, box.size.y * 0.5, 0.0)
		var body: StaticBody3D = StaticBody3D.new()
		body.name = "PropJoltStaticBody3D"
		body.add_child(shape)
		spot.global_transform = was.orthonormalized()
		spot.add_child(body)


## The steep hill beside the mill: young trees, bushes and flowers in groups. Its two boulders lie in bushes and ferns, or
## they would look like pebbles on a lawn.
func _plant_mill_hill() -> void:
	_rng.seed = 37
	for tree: Array in [["tree_birch", -35.4, -88.6, 0.62], ["tree_sakura_young", -24.6, -88.4, 0.66], ["tree_birch", -45.2, -92.0, 0.52]]:
		var foot: Vector3 = Vector3(tree[1], height_at(tree[1], tree[2]) - 0.25, tree[2])
		_valley.add(tree[0], foot, tree[3], _rng.randf())
		_note_crown(_valley_crowns, tree[0], foot, tree[3])
		_note_bush(foot.x, foot.z, 0.5)
		_make_solid(_forest_body, tree[0], foot, tree[3])
	for boulder: Vector2 in RoyalProvingGrounds.MILL_BOULDERS:
		for k: int in range(6):
			var at: Vector2 = boulder + Vector2.from_angle(k * 1.1 - 0.9) * _rng.randf_range(2.2, 3.0)
			_plant_bush("bush_round" if k != 3 else "rose_low", at.x, at.y, _rng.randf_range(0.65, 1.15), _rng.randf(), 0.20)
		for k: int in range(30):
			var at: Vector2 = boulder + Vector2.from_angle(k * 2.4) * _rng.randf_range(2.2, 4.4)
			_plant_small("fern" if k % 5 < 2 else "grass_tuft", at.x, at.y, _rng.randf_range(0.9, 1.4), 0.0)
	# x, z, the plants of the group, how many of them and how far they stand apart
	for group: Array in [
		[-46.0, -86.4, ["bush_round", "fern", "fern"], 6, 1.5], [-37.0, -84.8, ["bush_round", "fern", "lupine"], 9, 1.9],
		[-33.6, -86.4, ["rose_low", "daisy", "grass_tuft"], 11, 1.8], [-25.0, -84.6, ["bush_round", "fern", "grass_tuft"], 8, 1.7],
		[-38.0, -90.4, ["cosmos", "cosmos", "daisy"], 20, 2.4], [-31.0, -89.6, ["bush_round", "daisy", "fern"], 9, 1.8],
		[-43.0, -93.4, ["bush_round", "grass_tuft", "fern"], 7, 1.8], [-33.0, -93.0, ["lupine", "lupine", "fern"], 8, 1.5],
		[-27.0, -92.6, ["bush_round", "daisy", "grass_tuft"], 9, 1.9], [-22.4, -94.6, ["cosmos", "daisy", "grass_tuft"], 18, 2.3],
		[-21.6, -89.4, ["bush_round", "fern", "lupine"], 8, 1.7], [-23.6, -99.4, ["bush_round", "fern", "daisy"], 8, 1.9],
	]:
		var petal: float = _rng.randf()
		var turn: float = _rng.randf() * TAU
		for k: int in range(int(group[3])):
			_plant_in_bed(group[2][k % 3], group[0], group[1], k, group[4], turn, petal, _rng.randf_range(0.85, 1.15))


## Flower beds in natural groups with calm grass between them: one kind and one or two colours in every group. Bushes
## stand at walls, houses and trees and here and there along the road; open meadows have low flowers only.
func _plant_beds(loader: RoyalLoadingScreen) -> void:
	const STEP_M: float = 3.3
	const HALF: int = 41
	for gz: int in range(-HALF, HALF):
		if loader != null and loader.should_yield():
			await loader.yield_frame()
		for gx: int in range(-HALF, HALF):
			_rng.seed = hash(Vector2i(gx, gz)) # what changes at one place leaves all other beds as they are
			var x: float = (float(gx) + _rng.randf()) * STEP_M
			var z: float = (float(gz) + _rng.randf()) * STEP_M
			var field: float = 0.5 + 0.30 * sin(x * 0.115 + z * 0.075 + 0.7) * cos(x * 0.072 - z * 0.122 - 1.2) + 0.20 * sin(x * 0.21 - z * 0.17 + 2.1)
			var by_the_road: bool = road_at(x, z) <= 9.5
			if field >= (0.40 if by_the_road else 0.56) and is_free(x, z, 5.5):
				var bushy: bool = in_prop(Vector3(x, height_at(x, z) + 0.5, z), 3.0) or _in_bush(x, z, 1.0, 4.0)
				if by_the_road and sin(x * 0.061 + 1.9 * sin(z * 0.043)) * cos(z * 0.057 - 0.4) > 0.56:
					bushy = true
				_plant_bed(x, z, bushy)


func _plant_bed(x: float, z: float, bushy: bool) -> void:
	var petal: float = _rng.randf()
	var roll: float = _rng.randf() if bushy else 1.0
	var turn: float = _rng.randf() * TAU
	if roll < 0.10: # lupines with ferns at their feet
		for k: int in range(_rng.randi_range(3, 6)):
			_plant_in_bed("lupine" if k % 4 != 3 else "fern", x, z, k, 0.75, turn, petal, 0.95)
	elif roll < 0.42: # roses of different height with small flowers around them
		for k: int in range(_rng.randi_range(1, 3)):
			var rose: String = ["rose_bush", "rose_wide", "rose_low"][(k + int(petal * 3.0)) % 3]
			_plant_in_bed(rose, x, z, k, 0.95 * float(mini(k, 1)), turn, petal, 1.12)
		for k: int in range(_rng.randi_range(4, 7)):
			_plant_in_bed(["daisy", "cosmos", "grass_tuft", "daisy"][k % 4], x, z, k + 3, 1.5, turn, petal, 0.95)
	elif roll < 0.50:
		_plant_in_bed("hydrangea", x, z, 0, 0.0, turn, petal, 1.25)
		for k: int in range(4):
			_plant_in_bed("fern" if k % 2 == 0 else "daisy", x, z, k + 1, 1.1, turn, petal, 0.9)
	else: # an open flower meadow: two kinds, loose, with grass between them
		var kinds: PackedStringArray = ["daisy", "cosmos"]
		if 0.5 + 0.5 * sin(x * 0.066 - z * 0.051 + 1.8) >= 0.45:
			kinds.reverse()
		var wide: float = _rng.randf_range(1.6, 3.2)
		for k: int in range(int(wide * 6.0)):
			var kind: String = kinds[0] if k % 3 != 2 else (kinds[1] if k % 2 == 0 else "grass_tuft")
			_plant_in_bed(kind, x, z, k, wide, turn, petal, 0.88)


func _plant_in_bed(kind: String, x: float, z: float, k: int, wide: float, turn: float, petal: float, size: float) -> void:
	var spiral: float = float(k) * 2.4
	var away: float = wide * sqrt(fposmod(float(k) * 0.618 + 0.21, 1.0))
	var off: Vector2 = Vector2(cos(spiral) * away * 1.35, sin(spiral) * away * 0.85).rotated(turn)
	var px: float = x + off.x + _rng.randf_range(-0.12, 0.12)
	var pz: float = z + off.y + _rng.randf_range(-0.12, 0.12)
	if _in_bush(px, pz, 0.86, float(PaintedFlora.KINDS[kind]["wide"]) * size * 0.62):
		return
	var own_size: float = size * _rng.randf_range(0.80, 1.22)
	var own_petal: float = petal + _rng.randf_range(-0.12, 0.12)
	if String(PaintedFlora.KINDS[kind]["sort"]) == "small":
		_plant_small(kind, px, pz, own_size, own_petal)
	elif is_free(px, pz, 6.0):
		_plant_bush(kind, px, pz, own_size, own_petal, 0.03)


func _plant_bush(kind: String, x: float, z: float, size: float, petal: float, sunk: float) -> void:
	_valley.add(kind, Vector3(x, height_at(x, z) - sunk, z), size, petal + _rng.randf_range(-0.12, 0.12))
	_note_bush(x, z, float(PaintedFlora.KINDS[kind]["wide"]) * size)


## Small plants wait until all bushes stand, so that none ends up inside one.
func _plant_small(kind: String, x: float, z: float, size: float, petal: float) -> void:
	if is_free(x, z, 5.35):
		_small_kinds.append(kind)
		_small_places.append(Vector3(x, height_at(x, z) - 0.03, z))
		_small_looks.append(Vector2(size, petal))


## Long grass and ferns in groups at both shores of the brook, here and there with flowers. Between the groups the bank
## stays open. The cliff brings its own plants.
func _plant_shore() -> void:
	_rng.seed = 23
	for side: float in [-1.0, 1.0]:
		var x: float = -150.0
		while x < 34.0:
			x += _rng.randf_range(0.25, 0.75)
			var group: float = sin(x * 0.42 + side * 1.3) + 0.7 * sin(x * 1.13 + side * 2.9)
			if group < -0.15:
				continue
			var middle: float = RoyalProvingGrounds.sample_brook_center_z(x)
			var away: float = 2.0
			while away < 11.5 and height_at(x, middle + side * away) < RoyalProvingGrounds.WATER_SURFACE_Y - 0.03:
				away += 0.15
			if away >= 11.5:
				continue
			for k: int in range(_rng.randi_range(1, 2)):
				var z: float = middle + side * (away + _rng.randf_range(-0.15, 0.30) + k * _rng.randf_range(0.4, 1.0))
				var foot: Vector3 = Vector3(x + k * _rng.randf_range(-0.3, 0.3), 0.0, z)
				foot.y = height_at(foot.x, z) - 0.03
				if on_eyrie(Vector2(foot.x, z), 41.0, 6.4) or road_at(foot.x, z) < 5.6 or _in_bush(foot.x, z, 0.9, 0.1) or in_prop(foot + Vector3(0.0, 0.3, 0.0), 0.15):
					continue
				var roll: float = _rng.randf()
				var kind: String = "grass_tuft" if roll < 0.70 else ("fern" if roll < 0.88 else ("daisy" if roll < 0.95 else "lupine"))
				_valley.add(kind, foot, _rng.randf_range(0.85, 1.25) + 0.25 * clampf(group, 0.0, 1.0), _rng.randf())


# --- which places are free


## Whether a flower may grow here: not in the courtyard, on the eyrie or its ramp, in the brook, on the road or in a prop.
func is_free(x: float, z: float, road_min_m: float) -> bool:
	var p: Vector2 = Vector2(x, z)
	if p.length() < 26.4 or road_at(x, z) < road_min_m or on_eyrie(p, 40.5, 6.4):
		return false
	var y: float = height_at(x, z)
	return not in_brook(x, z, y, 9.6) and not in_prop(Vector3(x, y + 0.3, z))


func on_eyrie(p: Vector2, hill_m: float, ramp_m: float) -> bool:
	return (
		p.distance_to(RoyalProvingGrounds.EYRIE_CENTER_XZ) < hill_m
		or p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(17.0, -13.0), Vector2(47.0, -42.0))) < ramp_m
	)


func in_brook(x: float, z: float, y: float, half_wide_m: float) -> bool:
	return (
		x < 44.0
		and y < RoyalProvingGrounds.WATER_SURFACE_Y + 0.24
		and absf(z - RoyalProvingGrounds.sample_brook_center_z(x)) < half_wide_m
	)


func _find_props() -> void:
	for node: Node in grounds._kit_container.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		var box: AABB = part.global_transform * part.get_aabb()
		var middle: Vector3 = box.get_center()
		if box.size.y < 0.4 or absf(middle.x) > 150.0 or absf(middle.z) > 150.0:
			continue
		if _in_the_wind(part):
			continue
		if maxf(box.size.x, box.size.z) > 20.0: # road, kerbs and viaducts, whose boxes hold much open ground
			continue
		if box.position.y > height_at(middle.x, middle.z) + 3.0: # rings and drones in the sky
			continue
		var entry: Array = [part.global_transform.affine_inverse(), part.get_aabb().grow(0.1)]
		for cz: int in range(floori(box.position.z / PROP_CELL_M), floori(box.end.z / PROP_CELL_M) + 1):
			for cx: int in range(floori(box.position.x / PROP_CELL_M), floori(box.end.x / PROP_CELL_M) + 1):
				var cell: Vector2i = Vector2i(cx, cz)
				if not _props.has(cell):
					_props[cell] = []
				_props[cell].append(entry)


## Rings and wind columns already sway and turn while the track is built; as props they would move the beds at every start.
func _in_the_wind(part: Node) -> bool:
	var above: Node = part.get_parent()
	while above != grounds._kit_container:
		if above is WindBellRing3D or above is ThermalUpdraftColumn3D:
			return true
		above = above.get_parent()
	return false


## reach_m: also true when the prop is that near
func in_prop(p: Vector3, reach_m: float = 0.0) -> bool:
	for cz: int in range(floori((p.z - reach_m) / PROP_CELL_M), floori((p.z + reach_m) / PROP_CELL_M) + 1):
		for cx: int in range(floori((p.x - reach_m) / PROP_CELL_M), floori((p.x + reach_m) / PROP_CELL_M) + 1):
			for entry: Array in _props.get(Vector2i(cx, cz), []):
				if (entry[1] as AABB).grow(reach_m).has_point((entry[0] as Transform3D) * p):
					return true
	return false


func _note_bush(x: float, z: float, radius: float) -> void:
	var cell: Vector2i = Vector2i(floori(x / BUSH_CELL_M), floori(z / BUSH_CELL_M))
	if not _bushes.has(cell):
		_bushes[cell] = PackedVector3Array()
	_bushes[cell].append(Vector3(x, z, radius))


## part: which part of a bush's radius counts; own: radius of the new plant
func _in_bush(x: float, z: float, part: float, own: float) -> bool:
	var cell: Vector2i = Vector2i(floori(x / BUSH_CELL_M), floori(z / BUSH_CELL_M))
	var reach: int = maxi(1, ceili((own + 1.5) / BUSH_CELL_M))
	for dz: int in range(-reach, reach + 1):
		for dx: int in range(-reach, reach + 1):
			for bush: Vector3 in _bushes.get(cell + Vector2i(dx, dz), PackedVector3Array()):
				if Vector2(bush.x - x, bush.y - z).length() < bush.z * part + own:
					return true
	return false


func _note_crown(crowns: Array[Vector3], kind: String, foot: Vector3, size: float) -> void:
	if absf(foot.x) < VALLEY_HALF_M + 9.0 and absf(foot.z) < VALLEY_HALF_M + 9.0:
		var radius: float = clampf(float(PaintedFlora.KINDS[kind]["wide"]) * size * 1.15, 2.2, 8.6)
		crowns.append(Vector3(foot.x, foot.z, radius))
		var row: int = int(PaintedFlora.KINDS[kind]["petal_row" if kind.begins_with("tree_sakura") else "leaf_row"])
		var wide: Vector2 = Vector2.ONE * float(PaintedFlora.KINDS[kind]["wide"]) * size * 1.25
		var crown: Array = PaintedFlora.KINDS[kind]["crown"]
		var middle: float = foot.y + float(crown[0]) * size
		_trunk_tops.append(Vector3(foot.x, middle - float(crown[1]) * size, foot.z))
		_crown_rows.fill_rect(Rect2i(Rect2((Vector2(foot.x, foot.z) - wide) * 0.5 + Vector2.ONE * 110.0, wide)), Color((row + 0.5) / 255.0, 0.0, 1.0, 0.0))
		if is_same(crowns, _valley_crowns):
			_valley_domes.append([Vector3(foot.x, middle, foot.z), float(crown[1]) * size, wide.x * 0.85, row])


## Writes what the brook has to know of the trees that it mirrors: how high each crown begins and ends, rounder than a box, and
## how high each trunk is bare.
func _map_crowns() -> void:
	var nearest: PackedFloat32Array = PackedFloat32Array()
	nearest.resize(220 * 220)
	nearest.fill(INF)
	for dome: Array in _valley_domes:
		var middle: Vector3 = dome[0]
		var half_high: float = dome[1]
		var wide: float = dome[2]
		var first: Vector2i = Vector2i(((Vector2(middle.x, middle.z) - Vector2.ONE * wide) * 0.5).floor()) + Vector2i.ONE * 110
		var last: Vector2i = Vector2i(((Vector2(middle.x, middle.z) + Vector2.ONE * wide) * 0.5).floor()) + Vector2i.ONE * 110
		for y: int in range(maxi(first.y, 0), mini(last.y, 219) + 1):
			for x: int in range(maxi(first.x, 0), mini(last.x, 219) + 1):
				var out_m: float = Vector2((x - 109.5) * 2.0, (y - 109.5) * 2.0).distance_to(Vector2(middle.x, middle.z))
				if out_m < wide:
					var round_part: float = sqrt(1.0 - out_m * out_m / (wide * wide))
					var dot: Color = _crown_rows.get_pixel(x, y)
					dot.r += 0.5 / 255.0 # writing a colour rounds down
					if out_m < nearest[y * 220 + x]: # where two crowns meet, the nearer trunk decides
						nearest[y * 220 + x] = out_m
						dot.r = (float(dome[3]) + 0.5) / 255.0
					dot.b = minf(dot.b, _height_as_color(middle.y - half_high * (0.30 + 0.55 * round_part)))
					dot.a = maxf(dot.a, _height_as_color(middle.y + half_high * (0.25 + 0.85 * round_part)))
					_crown_rows.set_pixel(x, y, dot)
	for top: Vector3 in _trunk_tops:
		_trunks.fill_rect(Rect2i(roundi(top.x * 2.0) + 438, roundi(top.z * 2.0) + 438, 4, 4), Color(_height_as_color(top.y), 0.0, 0.0))
	_valley_domes.clear()
	_trunk_tops.clear()
	PaintedLook.share(&"crown_rows", ImageTexture.create_from_image(_crown_rows))
	PaintedLook.share(&"trunks", ImageTexture.create_from_image(_trunks))


## A height between -4 and 47 m as a part of a colour of _crown_rows.
func _height_as_color(y: float) -> float:
	return clampf((y + 4.0) / 51.0, 1.5 / 255.0, 1.0)


## x, z and radius of all crowns that stand in the valley now.
func tree_crowns() -> Array[Vector3]:
	return _valley_crowns + _hill_crowns if _hills.visible else _valley_crowns


## Trunk and crown for collisions. The crown is a ball, or a flatter drum where a ball would hang too low. squash: height
## compared with the width.
func _make_solid(body: StaticBody3D, kind: String, foot: Vector3, size: float, squash: float = 1.0) -> void:
	var crown: Array = PaintedFlora.KINDS[kind]["crown"]
	var middle: float = float(crown[0]) * size * squash
	var radius: float = float(crown[1]) * size
	_add_solid(body, _trunk_shape, foot + Vector3(0.0, middle * 0.5, 0.0), Vector3(size, middle, size))
	var low: float = highest_ground(foot, radius * 0.85) - foot.y + CROWN_CLEAR_M
	var ball: float = minf(radius, middle - low)
	var drum: float = middle + radius * 0.9 - low
	if ball > radius * 0.8:
		_add_solid(body, _crown_shape, foot + Vector3(0.0, middle, 0.0), Vector3.ONE * ball)
	elif drum > 0.8:
		var wide: float = radius * 1.7
		_add_solid(body, _trunk_shape, foot + Vector3(0.0, low + drum * 0.5, 0.0), Vector3(wide, drum, wide))


## The highest ground below a crown. On a slope that is under its upper edge.
func highest_ground(p: Vector3, radius: float) -> float:
	var y: float = height_at(p.x, p.z)
	for i: int in range(8):
		var way: Vector2 = Vector2.from_angle(TAU * i / 8.0) * radius
		y = maxf(y, height_at(p.x + way.x, p.z + way.y))
	return y


func _add_solid(body: StaticBody3D, shape: Shape3D, middle: Vector3, stretch: Vector3) -> void:
	var node: CollisionShape3D = CollisionShape3D.new()
	node.shape = shape
	node.transform = Transform3D(Basis.from_scale(stretch), middle)
	body.add_child(node)


# --- mountains


## Two painted ranges, one behind the other, on rings around the valley.
func _build_mountains() -> void:
	# radius, foot and top in metres, copies of the picture, turn, air over all of it, more air at the foot
	for ring: Array in [[660.0, -26.0, 186.0, 8.0, 0.05, 0.16, 0.18], [430.0, -40.0, 66.0, 10.0, 0.0, 0.06, 0.16]]:
		var node: MeshInstance3D = MeshInstance3D.new()
		node.name = "PaintedMountains%d" % int(ring[0])
		node.mesh = _ring_mesh(float(ring[0]), float(ring[1]), float(ring[2]))
		node.material_override = PaintedLook.make("painted_mountains.gdshader", {
			"range_tex": load(PaintedLook.TEXTURES + "tex_painted_mountains.png"),
			"copies": ring[3],
			"turn": ring[4],
			"air_amount": ring[5],
			"air_foot": ring[6],
		})
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


func _ring_mesh(radius: float, foot_y: float, top_y: float) -> ArrayMesh:
	const PIECES: int = 144
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i: int in range(PIECES + 1):
		var turn: float = TAU * float(i) / float(PIECES)
		for high: float in [0.0, 1.0]:
			st.set_uv(Vector2(float(i) / float(PIECES), 1.0 - high))
			st.add_vertex(Vector3(sin(turn) * radius, lerpf(foot_y, top_y, high), cos(turn) * radius))
	return st.commit()


# --- settings and light moods


## The painted look for a light mood. By day the paint keeps its own colours; the later the hour, the more the colours
## of the mood take over. Call it after the settings for haze and glow, which write the same values.
func apply_mood(mood: String, env: Environment, sky: ShaderMaterial, clouds: StylizedGaussianCloudField3D, sun_dir: Vector3) -> void:
	var by_day: float = 1.0 - float(sky.get_shader_parameter("mood_grade_strength"))
	env.glow_hdr_threshold = lerpf(env.glow_hdr_threshold, 6.0, by_day)
	env.fog_sky_affect = lerpf(env.fog_sky_affect, 0.0, by_day)
	env.fog_density *= lerpf(1.0, 0.76, by_day)
	env.fog_light_color = env.fog_light_color.lerp(Color(0.70, 0.86, 1.0), by_day)
	var tints: Array = MOOD_TINTS.get(mood, MOOD_TINTS["meadowbrook_pavilion"])
	if clouds != null and clouds._cloud_mat != null:
		clouds._cloud_mat.set_shader_parameter("painted", by_day)
		clouds._cloud_mat.set_shader_parameter("mood_sun", tints[0])
	PaintedLook.share(&"sun_dir_ws", sun_dir)
	PaintedLook.share(&"mood_sun", tints[0])
	PaintedLook.share(&"mood_shade", tints[1])
	var dusk: Color = (sky.get_shader_parameter("sky_horizon") as Color).lerp(sky.get_shader_parameter("sky_zenith") as Color, 0.5).srgb_to_linear()
	PaintedLook.share(&"air_color", Vector3(dusk.r, dusk.g, dusk.b).lerp(DAY_AIR * (tints[0] as Vector3), by_day))
	PaintedLook.share(&"evening", 1.0 - by_day)
	for key: StringName in SKY_VALUES: # for the water that mirrors it
		PaintedLook.share(key, sky.get_shader_parameter(key))


## mode: 0 full models far out, 1 no trees on the outer hills, 2 everything. detail: 0 low to 3 ultra
func apply_settings(mode: int, detail: int) -> void:
	_hills.visible = mode != 1
	_hill_body.collision_layer = 1 if _hills.visible else 0
	var reach: float = REACH[clampi(detail, 0, 3)]
	var trees_m: float = 170.0 if mode == 0 else 58.0
	_valley.set_reach(reach, trees_m)
	_hills.set_reach(reach, trees_m)
