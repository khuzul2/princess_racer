class_name PaintedMeadow
extends Node3D

## Grass blades near the camera and, farther away, strokes that a painter would set on a meadow: rows of grass and lines
## of small flowers, on cards that turn to the camera (painted_marks.gdshader). Around every row the ground gets a soft
## patch of its tone; these patches lie in the tuft map, which the ground, the road and the grass read as well.

const GRASS_COUNT: int = 24000
const GRASS_FIELD_M: float = 20.0
const GRASS_TO_M: float = 64.0 # here the last blades have sunk into the ground, see painted_grass.gdshader
const CELL_M: float = 9.0
const HALF_M: float = 205.0
const FIELD_M: float = 55.0
const MAP_SIDE: int = 256
const GRASS_SHARE: float = 0.60 # of all cells
const FLOWER_SHARE: float = 0.17
const PETAL_PAIRS: Array[Vector2i] = [ # rows of the palette
	Vector2i(15, 14), Vector2i(15, 13), Vector2i(15, 13), Vector2i(14, 15), Vector2i(15, 9), Vector2i(13, 15), Vector2i(12, 15),
]

var _landscape: PaintedLandscape = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _fields: Dictionary[Vector2i, PackedFloat32Array] = {}
var _tuft_map: PackedByteArray = PackedByteArray() # r where dark, g where light rows stand


func _init(landscape: PaintedLandscape) -> void:
	name = "PaintedMeadow"
	_landscape = landscape
	_rng.seed = 77
	_tuft_map.resize(MAP_SIDE * MAP_SIDE * 2)


func build(loader: RoyalLoadingScreen = null) -> void:
	await _set_strokes(loader)
	await _plant_grass(loader)


## Most blades stand beside the road, some in the beds of the courtyard.
func _plant_grass(loader: RoyalLoadingScreen) -> void:
	var track: TrackSplineRibbon3D = _landscape.grounds.spline_track
	var fields: Dictionary[Vector2i, PackedFloat32Array] = {}
	var planted: int = 0
	var tries: int = 0
	while planted < GRASS_COUNT and tries < GRASS_COUNT * 3:
		tries += 1
		if loader != null and (tries & 255) == 0 and loader.should_yield():
			await loader.yield_frame()
		var p: Vector2 = Vector2(_rng.randf_range(-112.0, 112.0), _rng.randf_range(-112.0, 112.0))
		var roll: float = _rng.randf()
		if roll < 0.72:
			var i: int = _rng.randi_range(0, track._sampled_points.size() - 2)
			var away: float = 4.92 + pow(_rng.randf(), 1.3) * 2.15 if roll < 0.32 else 6.5 + pow(_rng.randf(), 1.4) * 16.5
			away *= -1.0 if _rng.randf() < 0.5 else 1.0
			var on_track: Vector3 = track._sampled_points[i] + track._sampled_rights[i] * away
			on_track = track.to_global(on_track + track._sampled_tangents[i] * _rng.randf_range(-1.2, 1.2))
			p = Vector2(on_track.x, on_track.z)
		var ground: Vector3 = _grass_ground(p, track)
		if ground == Vector3.INF:
			continue
		var size: float = _rng.randf_range(0.95, 1.48)
		var turn: float = _rng.randf() * TAU
		var c: float = cos(turn) * size
		var s: float = sin(turn) * size
		var field: Vector2i = Vector2i(floori(p.x / GRASS_FIELD_M), floori(p.y / GRASS_FIELD_M))
		if not fields.has(field):
			fields[field] = PackedFloat32Array()
		fields[field].append_array(PackedFloat32Array([
			c, 0.0, s, p.x,
			c * ground.y - s * ground.z, size * _rng.randf_range(0.85, 1.12), s * ground.y + c * ground.z, ground.x,
			-s, 0.0, c, p.y,
			0.0, 0.0, 0.0, _rng.randf(),
		]))
		planted += 1
	var holder: Node3D = Node3D.new()
	holder.name = "MeadowGhibliGrassChunkGrid"
	add_child(holder)
	var blades: Mesh = PaintedLook.mesh_of(TrackKitBuilder.KIT_PH_CLOVER_PATCH_GLB)
	var mat: ShaderMaterial = PaintedLook.make_ground("painted_grass.gdshader", {"blades": load(TrackKitBuilder.TEX_PH_FOLIAGE_ATLAS)})
	for field: Vector2i in fields:
		var node: MultiMeshInstance3D = PaintedLook.many(blades, fields[field], mat)
		node.visibility_range_end = GRASS_TO_M + node.get_aabb().size.length() * 0.5 # measured from the middle of the field
		holder.add_child(node)


## Height of the ground at a place where grass grows and how much it rises per metre along X and Z, or INF where none grows.
func _grass_ground(p: Vector2, track: TrackSplineRibbon3D) -> Vector3:
	var from_middle: float = p.length()
	if from_middle < 26.0:
		var deg: float = rad_to_deg(p.angle())
		var in_bed: bool = (deg > -74.5 and deg < -51.5) or (deg > -24.5 and deg < 14.5) or (deg > 45.5 and deg < 96.5)
		if not in_bed or from_middle < 22.3 or from_middle > 23.8:
			return Vector3.INF
	var road_min_m: float = 4.45 if p.distance_to(track.bridge_center_xz) < 18.0 else 5.05
	if _landscape.on_eyrie(p, 40.0, 6.4) or _landscape.road_at(p.x, p.y) < road_min_m:
		return Vector3.INF
	var y: float = _landscape.height_at(p.x, p.y)
	if _landscape.in_brook(p.x, p.y, y + 0.1, 9.4) or _landscape.in_prop(Vector3(p.x, y + 0.3, p.y)):
		return Vector3.INF
	var ground: Vector3 = Vector3(y, (_landscape.height_at(p.x + 0.5, p.y) - y) * 2.0, (_landscape.height_at(p.x, p.y + 0.5) - y) * 2.0)
	return ground if absf(ground.y) + absf(ground.z) <= 1.56 else Vector3.INF


func _set_strokes(loader: RoyalLoadingScreen) -> void:
	var cells: int = int(HALF_M * 2.0 / CELL_M)
	for gx: int in range(cells):
		if loader != null and loader.should_yield():
			await loader.yield_frame()
		for gz: int in range(cells):
			_mark_cell(Vector2(gx + _rng.randf(), gz + _rng.randf()) * CELL_M - Vector2.ONE * HALF_M)
	var image: Image = Image.create_from_data(MAP_SIDE, MAP_SIDE, false, Image.FORMAT_RG8, _tuft_map)
	PaintedLook.share(&"tuft_map", ImageTexture.create_from_image(image))
	var mat: ShaderMaterial = PaintedLook.make_ground("painted_marks.gdshader", {
		"marks": load(PaintedLook.FLORA + "meadow_marks.png"),
		"flora_palette": load(PaintedLook.FLORA + "flora_palette.png"),
	})
	var card: ArrayMesh = _card()
	for field: Vector2i in _fields:
		var node: MultiMeshInstance3D = PaintedLook.many(card, _fields[field], mat)
		node.extra_cull_margin = 5.0
		add_child(node)
	_fields.clear()
	_tuft_map.clear()


func _mark_cell(p: Vector2) -> void:
	var kind: float = _rng.randf()
	var is_light: bool = _rng.randf() < 0.45
	if kind < GRASS_SHARE:
		for i: int in range(_rng.randi_range(1, 3)):
			var q: Vector2 = p + Vector2(_rng.randfn(0.0, 1.5), _rng.randfn(0.0, 1.5))
			var wide: float = _rng.randf_range(2.6, 5.0)
			var tone: float = (0.80 if is_light else 0.30) + _rng.randfn(0.0, 0.06)
			if _put(q, wide, _rng.randi_range(0, 7), Vector2i.ZERO, tone):
				_shade_ground(q, wide * 0.62, 1 if is_light else 0, 0.75)
	if kind > GRASS_SHARE - 0.18 and kind < GRASS_SHARE + FLOWER_SHARE:
		var petals: Vector2i = PETAL_PAIRS[_rng.randi_range(0, PETAL_PAIRS.size() - 1)]
		for i: int in range(_rng.randi_range(1, 4)):
			var q: Vector2 = p + Vector2(_rng.randfn(0.0, 2.2), _rng.randfn(0.0, 2.2))
			if _put(q, _rng.randf_range(3.2, 4.8), 8 + _rng.randi_range(0, 7), petals, 0.35):
				_shade_ground(q, 1.9, 0, 0.45)


## One row on open ground; false where the road, water, a steep slope or the courtyard is. picture: 0 to 7 grass, 8 to 15
## flowers.
func _put(q: Vector2, wide: float, picture: int, petals: Vector2i, tone: float) -> bool:
	if q.length() < 29.0 or absf(q.x) > 215.0 or absf(q.y) > 215.0 or _landscape.on_eyrie(q, 36.0, 9.0):
		return false
	var y: float = _landscape.height_at(q.x, q.y)
	if _landscape.in_brook(q.x, q.y, y - 1.0, 11.0) or _landscape.road_at(q.x, q.y) < 4.9 + wide * 0.5:
		return false
	var up: Vector3 = Vector3(
		_landscape.height_at(q.x - 1.5, q.y) - _landscape.height_at(q.x + 1.5, q.y),
		3.0,
		_landscape.height_at(q.x, q.y - 1.5) - _landscape.height_at(q.x, q.y + 1.5)
	).normalized()
	if up.y < 0.80:
		return false
	var side: Vector3 = up.cross(Vector3.FORWARD).normalized()
	var ahead: Vector3 = side.cross(up)
	side *= wide
	var field: Vector2i = Vector2i(floori(q.x / FIELD_M), floori(q.y / FIELD_M))
	if not _fields.has(field):
		_fields[field] = PackedFloat32Array()
	_fields[field].append_array(PackedFloat32Array([
		side.x, up.x, ahead.x, q.x,
		side.y, up.y, ahead.y, y - 0.02,
		side.z, up.z, ahead.z, q.y,
		(float(picture) + 0.2) / 16.0, (float(petals.x) + 0.2) / 32.0, (float(petals.y) + 0.2) / 32.0, clampf(tone, 0.0, 1.0),
	]))
	return true


func _shade_ground(q: Vector2, radius_m: float, channel: int, strength: float) -> void:
	var per_m: float = float(MAP_SIDE) / (PaintedLandscape.VALLEY_HALF_M * 2.0)
	var middle: Vector2 = (q + Vector2.ONE * PaintedLandscape.VALLEY_HALF_M) * per_m - Vector2.ONE * 0.5
	var radius: float = radius_m * per_m + 0.6
	for y: int in range(maxi(0, ceili(middle.y - radius)), mini(MAP_SIDE - 1, floori(middle.y + radius)) + 1):
		for x: int in range(maxi(0, ceili(middle.x - radius)), mini(MAP_SIDE - 1, floori(middle.x + radius)) + 1):
			var amount: float = 1.0 - Vector2(x, y).distance_to(middle) / radius
			if amount > 0.0:
				var at: int = (y * MAP_SIDE + x) * 2 + channel
				_tuft_map[at] = mini(255, _tuft_map[at] + int(amount * strength * 255.0))


func _card() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for uv: Vector2 in [Vector2(0, 1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(0, 0), Vector2(1, 0)]:
		st.set_uv(uv)
		st.add_vertex(Vector3(uv.x - 0.5, 1.0 - uv.y, 0.0))
	return st.commit()
