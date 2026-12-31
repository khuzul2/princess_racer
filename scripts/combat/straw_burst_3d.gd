class_name StrawBurst3D
extends MultiMeshInstance3D

## The straw of a training dummy: it bursts out, falls to the ground, lies there and flies back together.
## The shader moves the stalks, this node only counts the time.

const STRAW_SHADER: Shader = preload("res://shaders/anime_straw_burst.gdshader")
const STALKS: int = 320
const FEWEST_STALKS: int = 90

static var _shared_mesh: ArrayMesh = null

var _mat: ShaderMaterial = null
var _age_sec: float = 0.0


func _init() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	custom_aabb = AABB(Vector3(-9.0, -3.0, -9.0), Vector3(18.0, 9.0, 18.0))
	_mat = ShaderMaterial.new()
	_mat.shader = STRAW_SHADER
	material_override = _mat
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4711
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _get_stalk_mesh()
	multimesh.instance_count = STALKS
	for i: int in range(STALKS):
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
		multimesh.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	visible = false


## Two crossed blades that end in a point.
static func _get_stalk_mesh() -> ArrayMesh:
	if _shared_mesh != null:
		return _shared_mesh
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var normals: PackedVector3Array = PackedVector3Array()
	for side: Vector3 in [Vector3(0.0, 0.0, 0.011), Vector3(0.0, 0.009, 0.0)]:
		var a: Vector3 = Vector3(-0.115, 0.0, 0.0)
		var b: Vector3 = Vector3(0.125, 0.0, 0.0)
		for p: Vector3 in [a - side, a + side, b + side * 0.25, a - side, b + side * 0.25, b - side * 0.25]:
			verts.append(p)
			uvs.append(Vector2((p.x + 0.115) / 0.24, 0.5))
			normals.append(Vector3.UP)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	_shared_mesh = ArrayMesh.new()
	_shared_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _shared_mesh


## `power` from 0 to 1. The slope is the rise of the ground along x and z.
func burst(foot_ws: Vector3, push_ws: Vector3, power: float, slope: Vector2) -> void:
	global_transform = Transform3D(Basis.IDENTITY, foot_ws)
	_age_sec = 0.0
	multimesh.visible_instance_count = int(lerpf(float(FEWEST_STALKS), float(STALKS), clampf(power, 0.0, 1.0)))
	_mat.set_shader_parameter("push", push_ws)
	_mat.set_shader_parameter("power", power)
	_mat.set_shader_parameter("ground_slope", slope)
	_mat.set_shader_parameter("gather", 0.0)
	_mat.set_shader_parameter("age_sec", 0.0)
	visible = true


func advance(delta: float) -> void:
	_age_sec += delta
	_mat.set_shader_parameter("age_sec", _age_sec)


## 0 = lies on the ground, 1 = back in the dummy
func set_gather(amount: float) -> void:
	_mat.set_shader_parameter("gather", clampf(amount, 0.0, 1.0))
