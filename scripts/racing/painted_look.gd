class_name PaintedLook
extends RefCounted

## What all painted surfaces of a landscape share: their pictures, the colours of the light mood, the way of the sun and
## the maps of the meadow. Materials that are made or dressed here follow every later change until forget_all().

const TEXTURES: String = "res://assets/tracks/textures/"
const FLORA: String = "res://assets/tracks/flora/"
const VINE_ATLAS: String = TEXTURES + "tex_canopy_foliage_atlas_rgba.png"
const CLIFF: String = TEXTURES + "tex_chalk_limestone_cliff_albedo.png"
const ROAD_TINT: Vector3 = Vector3(1.03, 0.985, 0.92) # roads and bridge decks are a little warmer than the courtyard
const VIADUCT_TINT: Color = Color(0.91, 0.88, 0.84) # greyer stone than the ivory of the castles
const BRIDGE_TINT: Color = Color(0.970, 0.941, 0.916) # brings the walls of the bridge to the colour of its painted floor
const FLOATS: int = 16 # one copy of a mesh in many(): twelve for its place, row by row, and four for its own look

static var _followers: Array[ShaderMaterial] = []
static var _shared: Dictionary[StringName, Variant] = {}
static var _vines: ShaderMaterial = null
static var _stones: Dictionary[String, ShaderMaterial] = {}


static func make(shader_file: String, values: Dictionary = {}) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://shaders/" + shader_file) as Shader
	mat.render_priority = -1 # plants with soft edges come before dust, stars and trails, or they would cover them
	mat.set_shader_parameter("paint_grid", load(FLORA + "paint_grid.png"))
	for key: String in values:
		mat.set_shader_parameter(key, values[key])
	_followers.append(mat)
	for key: StringName in _shared:
		mat.set_shader_parameter(key, _shared[key])
	return mat


## A material whose shader includes painted_ground.gdshaderinc: terrain, road, kerbs, bridge deck and grass.
static func make_ground(shader_file: String, values: Dictionary = {}) -> ShaderMaterial:
	var mat: ShaderMaterial = make(shader_file, values)
	mat.set_shader_parameter("painted_stone", load(TEXTURES + "tex_painted_stone_slabs.jpg"))
	mat.set_shader_parameter("painted_meadow", load(TEXTURES + "tex_painted_meadow.jpg"))
	mat.set_shader_parameter("meadow_brush", load(FLORA + "meadow_brush.png"))
	mat.set_shader_parameter("dirt_albedo_tex", load(TEXTURES + "tex_golden_dirt_track_albedo.png"))
	mat.set_shader_parameter("road_tint", ROAD_TINT)
	return mat


static func owns(material: ShaderMaterial) -> bool:
	return _followers.has(material)


## Ivy and wisteria on walls, cliffs and pergolas.
static func vines() -> ShaderMaterial:
	if _vines == null:
		_vines = make("painted_hanging.gdshader", {"atlas": load(VINE_ATLAS)})
	return _vines


## Stone of a model from the kit, in the same light as the painted ground: crags, boulders, the bridge, castles and the
## aqueduct. Null for all other models.
static func stone_of(model: String, own_picture: Texture2D) -> ShaderMaterial:
	var shader_file: String = "painted_stone.gdshader"
	var values: Dictionary = {}
	if model.contains("royal_castle"): # these buildings bring their paint in the model
		shader_file = "painted_building.gdshader"
	elif model.contains("royal_viaduct"):
		shader_file = "painted_building.gdshader"
		values = {"tint": VIADUCT_TINT, "far_air": 0.22, "ivy": 0.35}
	elif model.contains("eyrie_terrace"):
		shader_file = "painted_building.gdshader"
		values = {"tint": VIADUCT_TINT, "ivy": 0.0, "moss": 0.08}
	elif model == "kit_court":
		shader_file = "painted_building.gdshader"
		values = {"tint": VIADUCT_TINT, "ivy": 0.0, "moss": 0.06, "brush": 1.0}
	elif model == "kit_house":
		shader_file = "painted_building.gdshader"
		values = {"far_air": 0.3, "ivy": 0.0, "moss": 0.30, "brush": 1.0}
	elif model.contains("stone_arch_bridge"):
		values = {"stone_tex": own_picture, "from_all_sides": false, "tint": BRIDGE_TINT, "moss": 0.0}
	elif model.contains("cliff_rock_buttress"): # in the colour of the cliffs
		values = {"stone_tex": load(CLIFF), "tint": Color(1.0, 0.98, 0.95), "own_shade": true}
	elif model.contains("eyrie_cliff"): # grass on all its ledges
		values = {"stone_tex": load(CLIFF), "tint": Color(1.0, 0.98, 0.95), "own_shade": true, "moss": 1.0, "moss_from": 0.56, "moss_soft": 0.05, "side_edge": 12.0}
	elif model.contains("river_boulders_"):
		values = {"stone_tex": load(CLIFF), "grey": 0.45, "tile_m": 5.0, "own_shade": true}
	elif model.contains("boulder"):
		values = {"stone_tex": load(CLIFF), "grey": 0.45, "tile_m": 5.0}
	else:
		return null
	if not _stones.has(model):
		_stones[model] = make_ground(shader_file, values)
	return _stones[model]


## Sets a value in every painted material, also in those that are made later.
static func share(key: StringName, value: Variant) -> void:
	_shared[key] = value
	for mat: ShaderMaterial in _followers:
		mat.set_shader_parameter(key, value)


## Draws one mesh many times without shadows. rows: FLOATS numbers for each copy.
static func many(mesh: Mesh, rows: PackedFloat32Array, material: Material) -> MultiMeshInstance3D:
	var copies: MultiMesh = MultiMesh.new()
	copies.transform_format = MultiMesh.TRANSFORM_3D
	copies.use_custom_data = true
	copies.mesh = mesh
	@warning_ignore("integer_division")
	copies.instance_count = rows.size() / FLOATS
	copies.buffer = rows
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = copies
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## The first mesh in a model file.
static func mesh_of(scene_path: String) -> Mesh:
	var scene: Node = (load(scene_path) as PackedScene).instantiate()
	var found: Array[Node] = scene.find_children("*", "MeshInstance3D", true, false)
	var mesh: Mesh = (found[0] as MeshInstance3D).mesh
	scene.free()
	return mesh


static func forget_all() -> void:
	_followers.clear()
	_shared.clear()
	_vines = null
	_stones.clear()
