class_name WeaponTrail3D
extends MeshInstance3D

## Light arc behind a swung weapon, built from where the blade really was.
## Samples are kept in the space of the wielder, so that a lunge or a galloping mount does not smear the arc.
## `MeleeFeedback3D` adds one sample per frame and stops the clock while a hit is frozen.

const TRAIL_SHADER: Shader = preload("res://shaders/anime_weapon_trail.gdshader")
const STEPS_PER_SAMPLE: int = 6
const MAX_SAMPLES: int = 48

var _mat: ShaderMaterial = null
var _array_mesh: ArrayMesh = null
var _clock_sec: float = 0.0
var _life_sec: float = 0.18
var _inner_m: float = 0.10
var _outer_m: float = 0.80
var _sample_time: PackedFloat32Array = PackedFloat32Array()
var _sample_hub: PackedVector3Array = PackedVector3Array()
var _sample_dir: PackedVector3Array = PackedVector3Array()
var _sample_travel: PackedFloat32Array = PackedFloat32Array()
var _sample_strength: PackedFloat32Array = PackedFloat32Array()


func _init() -> void:
	top_level = true
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_mat = ShaderMaterial.new()
	_mat.shader = TRAIL_SHADER
	_array_mesh = ArrayMesh.new()
	mesh = _array_mesh


## Starts a new arc. `inner_m` and `outer_m` are distances from the grip along the blade. `blade_end` tells which
## part of that length is the real blade, the rest is light only.
func begin_stroke(inner_m: float, outer_m: float, life_sec: float, body: Color, body_energy: float, core_energy: float, inner_reach: float, rim_start: float = 0.84, blade_end: float = 1.0) -> void:
	_sample_time.clear()
	_sample_hub.clear()
	_sample_dir.clear()
	_sample_travel.clear()
	_sample_strength.clear()
	_array_mesh.clear_surfaces()
	_clock_sec = 0.0
	_inner_m = inner_m
	_outer_m = outer_m
	_life_sec = maxf(0.02, life_sec)
	_mat.set_shader_parameter("body_color", body)
	_mat.set_shader_parameter("body_energy", body_energy)
	_mat.set_shader_parameter("core_energy", core_energy)
	_mat.set_shader_parameter("inner_reach", inner_reach)
	_mat.set_shader_parameter("rim_start", rim_start)
	_mat.set_shader_parameter("blade_end", blade_end)
	_mat.set_shader_parameter("seed", randf() * 40.0)


## `hub` is the grip and `dir` the direction of the blade, both in the space of the wielder.
## `back_sec` places a sample between two frames.
func add_sample(hub: Vector3, dir: Vector3, strength: float, back_sec: float = 0.0) -> void:
	if dir.length_squared() < 1e-6:
		return
	var n: int = _sample_time.size()
	if n >= MAX_SAMPLES:
		return
	var d: Vector3 = dir.normalized()
	var travel: float = 0.0
	if n > 0:
		var last_tip: Vector3 = _sample_hub[n - 1] + _sample_dir[n - 1] * _outer_m
		travel = _sample_travel[n - 1] + last_tip.distance_to(hub + d * _outer_m)
	_sample_time.append(_clock_sec - back_sec)
	_sample_hub.append(hub)
	_sample_dir.append(d)
	_sample_travel.append(travel)
	_sample_strength.append(clampf(strength, 0.0, 1.0))


func advance(delta: float) -> void:
	_clock_sec += delta


func is_alive() -> bool:
	return not _sample_time.is_empty() and _clock_sec - _sample_time[_sample_time.size() - 1] < _life_sec


func get_sample_count() -> int:
	return _sample_time.size()


func clear_stroke() -> void:
	_sample_time.clear()
	_sample_hub.clear()
	_sample_dir.clear()
	_sample_travel.clear()
	_sample_strength.clear()
	_array_mesh.clear_surfaces()
	visible = false


func rebuild(wielder_xf: Transform3D) -> void:
	var n: int = _sample_time.size()
	if n < 2 or not is_alive():
		if visible:
			_array_mesh.clear_surfaces()
			visible = false
		return
	# Skip the part of the arc that has faded already.
	var first: int = 0
	while first < n - 2 and _clock_sec - _sample_time[first + 1] >= _life_sec:
		first += 1
	var rings: int = (n - 1 - first) * STEPS_PER_SAMPLE + 1
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var uv2s: PackedVector2Array = PackedVector2Array()
	verts.resize(rings * 2)
	uvs.resize(rings * 2)
	uv2s.resize(rings * 2)
	for r: int in range(rings):
		var i1: int = mini(first + int(float(r) / float(STEPS_PER_SAMPLE)), n - 2)
		var u: float = float(r - (i1 - first) * STEPS_PER_SAMPLE) / float(STEPS_PER_SAMPLE)
		var i2: int = i1 + 1
		var i0: int = maxi(i1 - 1, 0)
		var i3: int = mini(i2 + 1, n - 1)
		var hub: Vector3 = _sample_hub[i1].cubic_interpolate(_sample_hub[i2], _sample_hub[i0], _sample_hub[i3], u)
		var dir: Vector3 = _sample_dir[i1].cubic_interpolate(_sample_dir[i2], _sample_dir[i0], _sample_dir[i3], u).normalized()
		var age: float = clampf((_clock_sec - lerpf(_sample_time[i1], _sample_time[i2], u)) / _life_sec, 0.0, 1.0)
		var info: Vector2 = Vector2(
			lerpf(_sample_travel[i1], _sample_travel[i2], u),
			lerpf(_sample_strength[i1], _sample_strength[i2], u)
		)
		verts[r * 2] = hub + dir * _inner_m
		verts[r * 2 + 1] = hub + dir * _outer_m
		uvs[r * 2] = Vector2(age, 0.0)
		uvs[r * 2 + 1] = Vector2(age, 1.0)
		uv2s[r * 2] = info
		uv2s[r * 2 + 1] = info
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	_array_mesh.clear_surfaces()
	_array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	_array_mesh.surface_set_material(0, _mat)
	global_transform = wielder_xf
	visible = true
