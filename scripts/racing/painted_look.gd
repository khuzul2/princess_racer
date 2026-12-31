class_name PaintedLook
extends RefCounted

## What all painted surfaces of a landscape share: their pictures, the colours of the light mood, the way of the sun and
## the maps of the meadow. Materials that are made or dressed here follow every later change until forget_all().

const TEXTURES: String = "res://assets/tracks/textures/"
const FLORA: String = "res://assets/tracks/flora/"
const VINE_ATLAS: String = TEXTURES + "tex_canopy_foliage_atlas_rgba.png"

static var _followers: Array[ShaderMaterial] = []
static var _shared: Dictionary[StringName, Variant] = {}
static var _vines: ShaderMaterial = null


static func make(shader_file: String, values: Dictionary = {}) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://shaders/" + shader_file) as Shader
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
	return mat


## Ivy and wisteria on walls, cliffs and pergolas.
static func vines() -> ShaderMaterial:
	if _vines == null:
		_vines = make("painted_hanging.gdshader", {"atlas": load(VINE_ATLAS)})
	return _vines


## Sets a value in every painted material, also in those that are made later.
static func share(key: StringName, value: Variant) -> void:
	_shared[key] = value
	for mat: ShaderMaterial in _followers:
		mat.set_shader_parameter(key, value)


static func forget_all() -> void:
	_followers.clear()
	_shared.clear()
	_vines = null
