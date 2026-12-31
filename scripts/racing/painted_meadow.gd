class_name PaintedMeadow
extends Node3D

## Strokes that a painter would set on a distant meadow: rows of grass and lines of small flowers, on cards that turn to
## the camera (painted_marks.gdshader). Around every row the ground gets a soft patch of its tone; these patches lie in
## the tuft map, which the ground, the road and the grass read as well.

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
		var cards: MultiMesh = MultiMesh.new()
		cards.transform_format = MultiMesh.TRANSFORM_3D
		cards.use_custom_data = true
		cards.mesh = card
		cards.instance_count = _fields[field].size() / PaintedFlora.FLOATS
		cards.buffer = _fields[field]
		var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
		node.multimesh = cards
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
