class_name PaintedFlora
extends Node3D

## Painted trees, bushes and flowers. add() collects them, build() draws them: every kind of plant becomes one MultiMesh
## in every field, so the engine skips whole fields that are not in the picture. Big plants have a light model for the
## distance; small ones sink into the ground before they are gone.

## Layers in which a sort of plants is drawn: ending of the model's name, first and last distance in metres (0 = no
## end), width of a field in metres, distance up to which the plants cast shadows, share of the plants in this layer.
const LAYERS: Dictionary = {
	"tree": [["", 0.0, 58.0, 40.0, 66.0, 1.0], ["_far", 58.0, 0.0, 130.0, 0.0, 1.0]],
	"bush": [["", 0.0, 45.0, 40.0, 45.0, 1.0], ["_far", 45.0, 300.0, 100.0, 0.0, 1.0]],
	"flowers": [["", 0.0, 28.0, 30.0, 26.0, 1.0], ["_far", 28.0, 125.0, 60.0, 0.0, 1.0]],
	"small": [["", 0.0, 46.0, 30.0, 22.0, 0.66], ["", 0.0, 74.0, 30.0, 22.0, 0.34]],
}
const CHANGE_M: float = 7.0
const FLOATS: int = 16 # one plant in the buffer of a MultiMesh: twelve for the place, four for its own look

## Rows of the palette for leaves, leaves towards the top, petals and bark; petal_rows: how many petal rows follow each
## other; tone_shift: darker or lighter. wide: half the width in metres. crown: height of its middle and radius in
## metres, for collisions.
const KINDS: Dictionary = {
	"tree_linden": {"sort": "tree", "leaf_row": 1, "leaf_row_b": 0, "wide": 4.1, "crown": [5.6, 2.9]},
	"tree_sakura": {"sort": "tree", "leaf_row": 1, "leaf_row_b": 0, "petal_row": 6, "wide": 4.7, "crown": [6.3, 2.9]},
	"tree_sakura_young": {"sort": "tree", "leaf_row": 1, "leaf_row_b": 0, "petal_row": 6, "wide": 3.3, "crown": [5.6, 2.5]},
	"tree_birch": {"sort": "tree", "leaf_row": 2, "leaf_row_b": 2, "bark_row": 17, "wide": 2.6, "crown": [6.9, 2.2]},
	"tree_poplar": {"sort": "tree", "leaf_row": 1, "leaf_row_b": 2, "wide": 1.4, "crown": [7.5, 1.2]},
	"tree_willow": {"sort": "tree", "leaf_row": 3, "leaf_row_b": 3, "wide": 4.2, "crown": [6.0, 2.8]},
	"tree_fir": {"sort": "tree", "leaf_row": 4, "leaf_row_b": 4, "wide": 3.2, "crown": [5.5, 2.3]},
	"tree_apple": {"sort": "tree", "leaf_row": 0, "leaf_row_b": 0, "petal_row": 7, "wide": 2.6, "crown": [3.7, 1.7]},
	"bush_round": {"sort": "bush", "leaf_row": 1, "leaf_row_b": 0, "tone_shift": -0.10, "wide": 1.0},
	"rose_low": {"sort": "flowers", "leaf_row": 1, "leaf_row_b": 0, "petal_row": 8, "petal_rows": 4, "tone_shift": -0.09, "wide": 0.62},
	"rose_bush": {"sort": "flowers", "leaf_row": 1, "leaf_row_b": 0, "petal_row": 8, "petal_rows": 4, "tone_shift": -0.09, "wide": 0.80},
	"rose_wide": {"sort": "flowers", "leaf_row": 1, "leaf_row_b": 0, "petal_row": 8, "petal_rows": 4, "tone_shift": -0.09, "wide": 1.12},
	"hydrangea": {"sort": "flowers", "leaf_row": 1, "leaf_row_b": 0, "petal_row": 12, "petal_rows": 2, "tone_shift": -0.08, "wide": 0.92},
	"daisy": {"sort": "small", "leaf_row": 18, "leaf_row_b": 18, "petal_row": 15, "wide": 0.16},
	"cosmos": {"sort": "small", "leaf_row": 18, "leaf_row_b": 18, "petal_row": 9, "petal_rows": 3, "wide": 0.16},
	"lupine": {"sort": "small", "leaf_row": 18, "leaf_row_b": 18, "petal_row": 12, "petal_rows": 2, "wide": 0.16},
	"fern": {"sort": "small", "leaf_row": 1, "leaf_row_b": 0, "tone_shift": -0.03, "wide": 0.16},
	"grass_tuft": {"sort": "small", "leaf_row": 18, "leaf_row_b": 18, "wide": 0.16},
}


class Layer:
	var from_m: float = 0.0
	var to_m: float = 0.0
	var field_m: float = 40.0
	var fields: Dictionary[Vector2i, PackedFloat32Array] = {}
	var material: ShaderMaterial = null
	var nodes: Array[MultiMeshInstance3D] = []


var count: int = 0
var _layers: Dictionary[String, Array] = {} # kind -> its layers
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(rng_seed: int = 41) -> void:
	_rng.seed = rng_seed


## petal: 0 to 1, chooses among the petal colours of the kind. squash: height compared with the width.
func add(kind: String, place: Vector3, size: float, petal: float = 0.5, squash: float = 1.0) -> void:
	var layers: Array = _layers_of(kind)
	var yaw: float = _rng.randf() * TAU
	var c: float = cos(yaw) * size
	var s: float = sin(yaw) * size
	var row: PackedFloat32Array = PackedFloat32Array([
		c, 0.0, s, place.x,
		0.0, size * squash, 0.0, place.y,
		-s, 0.0, c, place.z,
		clampf(petal, 0.0, 0.999), _rng.randf(), _rng.randf(), 1.0,
	])
	var specs: Array = LAYERS[String(KINDS[kind]["sort"])]
	var roll: float = _rng.randf()
	for i: int in range(layers.size()):
		var share: float = float(specs[i][5])
		if share < 1.0:
			roll -= share
			if roll > 0.0 and i < layers.size() - 1:
				continue
		var layer: Layer = layers[i] as Layer
		var field: Vector2i = Vector2i(floori(place.x / layer.field_m), floori(place.z / layer.field_m))
		if not layer.fields.has(field):
			layer.fields[field] = PackedFloat32Array()
		layer.fields[field].append_array(row)
		if share < 1.0:
			break
	count += 1


## Makes the MultiMeshes of all collected plants.
func build(loader: RoyalLoadingScreen = null) -> void:
	for kind: String in _layers:
		var spec: Dictionary = KINDS[kind]
		var layers: Array = _layers[kind]
		for i: int in range(layers.size()):
			var layer: Layer = layers[i] as Layer
			var how: Array = LAYERS[String(spec["sort"])][i]
			var mesh: Mesh = _mesh_of(kind + String(how[0]))
			layer.material = _material_of(spec, layer, float(how[4]))
			for field: Vector2i in layer.fields:
				var buffer: PackedFloat32Array = layer.fields[field]
				var plants: MultiMesh = MultiMesh.new()
				plants.transform_format = MultiMesh.TRANSFORM_3D
				plants.use_custom_data = true
				plants.mesh = mesh
				plants.instance_count = buffer.size() / FLOATS
				plants.buffer = buffer
				var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
				node.name = "%s_%d_%d_%d" % [kind, i, field.x, field.y]
				node.multimesh = plants
				node.material_override = layer.material
				node.extra_cull_margin = 2.0 # leaves turn to the camera and reach out of the box
				if float(how[4]) <= 0.0:
					node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(node)
				layer.nodes.append(node)
				if loader != null and loader.should_yield():
					await loader.yield_frame()
			layer.fields.clear()
	set_reach(1.0)


## Stretches all distances at which plants change to their light model or end. trees_m: an own distance for the full
## models of trees.
func set_reach(reach: float, trees_m: float = 58.0) -> void:
	for kind: String in _layers:
		var is_tree: bool = String(KINDS[kind]["sort"]) == "tree"
		for layer: Layer in _layers[kind]:
			var from_m: float = (trees_m * reach) if is_tree and layer.from_m > 0.0 else layer.from_m * reach
			var to_m: float = (trees_m * reach) if is_tree and layer.to_m > 0.0 else layer.to_m * reach
			if from_m > 0.0:
				layer.material.set_shader_parameter("show_from", from_m)
			if to_m > 0.0:
				layer.material.set_shader_parameter("show_to", to_m)
			for node: MultiMeshInstance3D in layer.nodes:
				var radius: float = node.get_aabb().size.length() * 0.5
				node.visibility_range_begin = maxf(0.0, from_m - CHANGE_M * 0.5 - radius)
				node.visibility_range_end = (to_m + CHANGE_M * 0.5 + radius) if to_m > 0.0 else 0.0


func _layers_of(kind: String) -> Array:
	if not _layers.has(kind):
		var made: Array = []
		for how: Array in LAYERS[String(KINDS[kind]["sort"])]:
			var layer: Layer = Layer.new()
			layer.from_m = float(how[1])
			layer.to_m = float(how[2])
			layer.field_m = float(how[3])
			made.append(layer)
		_layers[kind] = made
	return _layers[kind]


func _mesh_of(model: String) -> Mesh:
	var scene: Node = (load(PaintedLook.FLORA + model + ".glb") as PackedScene).instantiate()
	var found: Array[Node] = scene.find_children("*", "MeshInstance3D", true, false)
	var mesh: Mesh = (found[0] as MeshInstance3D).mesh
	scene.free()
	return mesh


func _material_of(spec: Dictionary, layer: Layer, cast_to: float) -> ShaderMaterial:
	var is_tree: bool = String(spec["sort"]) == "tree"
	var is_far: bool = layer.from_m > 0.0
	var mat: ShaderMaterial = PaintedLook.make("painted_flora_far.gdshader" if is_far else "painted_flora.gdshader", {
		"flora_atlas": load(PaintedLook.FLORA + "flora_atlas.png"),
		"flora_palette": load(PaintedLook.FLORA + "flora_palette.png"),
		"bark_tone": load(PaintedLook.FLORA + "flora_bark.png"),
		"vary": 1.0 if is_tree else 0.0,
		"shadow_take": 0.35 if is_tree else 0.92,
		"shrink_away": String(spec["sort"]) == "small",
		"change_m": CHANGE_M,
		"cast_to": cast_to,
	})
	for key: String in ["leaf_row", "leaf_row_b", "petal_row", "petal_rows", "bark_row", "tone_shift"]:
		if spec.has(key):
			mat.set_shader_parameter(key, float(spec[key]))
	if is_tree and not is_far:
		TrackKitBuilder._sightline_mats.append(mat)
	return mat
