class_name WeaponTrail3D
extends MeshInstance3D

## Light arc behind a swung weapon, built from where the blade really was.
## Samples are kept in the space of the wielder, so that a lunge or a galloping mount does not smear the arc.
## `MeleeFeedback3D` adds one sample per frame and stops the clock while a hit is frozen.

const TRAIL_SHADER: Shader = preload("res://shaders/anime_weapon_trail.gdshader")
## The curve between two samples gets one ring for every four degrees that the blade turned.
const TURN_PER_RING_RAD: float = 0.07
const MAX_RINGS_PER_SAMPLE: int = 12
## Part of its life in which the light spreads from the end of the blade to its full length.
const SPREAD_AGE: float = 0.30
const MAX_SAMPLES: int = 96
## Time after which an arc has chosen the side to which it opens towards the camera.
const CHOOSE_SIDE_SEC: float = 0.04

## An arc that the camera sees from its edge opens to one side until it looks this wide.
var narrowest_m: float = 0.0
## Part of its life in which an arc fades in, for one that has no blade at its head.
var nose: float = 0.0
## Way of the tip over which an arc begins, for a swing that is fast from the start.
var tail_m: float = 0.0

var _mat: ShaderMaterial = null
var _array_mesh: ArrayMesh = null
var _open_side: float = 0.0
var _clock_sec: float = 0.0
var _life_sec: float = 0.18
var _inner_m: float = 0.10
var _outer_m: float = 0.80
var _blade_end: float = 1.0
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
## part of that length is the real blade. The light starts there and spreads outwards behind the blade.
func begin_stroke(inner_m: float, outer_m: float, life_sec: float, body: Color, body_energy: float, core_energy: float, inner_reach: float, rim_start: float = 0.84, blade_end: float = 1.0) -> void:
	_sample_time.clear()
	_sample_hub.clear()
	_sample_dir.clear()
	_sample_travel.clear()
	_sample_strength.clear()
	_array_mesh.clear_surfaces()
	_clock_sec = 0.0
	_open_side = 0.0
	_inner_m = inner_m
	_outer_m = outer_m
	_blade_end = blade_end
	_life_sec = maxf(0.02, life_sec)
	_mat.set_shader_parameter("body_color", body)
	_mat.set_shader_parameter("body_energy", body_energy)
	_mat.set_shader_parameter("core_energy", core_energy)
	_mat.set_shader_parameter("inner_reach", inner_reach)
	_mat.set_shader_parameter("rim_start", rim_start)
	_mat.set_shader_parameter("seed", randf() * 40.0)


## `hub` is the grip and `dir` the direction of the blade, both in the space of the wielder.
## `back_sec` places a sample between two frames.
func add_sample(hub: Vector3, dir: Vector3, strength: float, back_sec: float = 0.0) -> void:
	if dir.length_squared() < 1e-6:
		return
	# At a high frame rate the samples come so fast that the oldest have to make room.
	while _sample_time.size() > 2 and (_sample_time.size() >= MAX_SAMPLES or _clock_sec - _sample_time[1] >= _life_sec):
		_drop_oldest_sample()
	var n: int = _sample_time.size()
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


func _drop_oldest_sample() -> void:
	_sample_time.remove_at(0)
	_sample_hub.remove_at(0)
	_sample_dir.remove_at(0)
	_sample_travel.remove_at(0)
	_sample_strength.remove_at(0)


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


func rebuild(wielder_xf: Transform3D, cam: Camera3D = null) -> void:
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
	var turns: PackedFloat32Array = PackedFloat32Array([0.0])
	for i: int in range(first, n - 1):
		turns.append(_sample_dir[i].angle_to(_sample_dir[i + 1]))
	turns.append(0.0)
	var steps: PackedInt32Array = PackedInt32Array()
	var rings: int = 1
	for i: int in range(first, n - 1):
		# Next to a fast turn a slow one needs as many rings, or a corner stays between them.
		var s: int = i - first + 1
		var turn: float = maxf(turns[s], maxf(turns[s - 1], turns[s + 1]))
		steps.append(clampi(ceili(turn / TURN_PER_RING_RAD), 1, MAX_RINGS_PER_SAMPLE))
		rings += steps[s - 1]
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var uv2s: PackedVector2Array = PackedVector2Array()
	verts.resize(rings * 2)
	uvs.resize(rings * 2)
	uv2s.resize(rings * 2)
	var i1: int = first
	var step: int = 0
	for r: int in range(rings):
		if step > steps[i1 - first] or (step == steps[i1 - first] and i1 < n - 2):
			i1 += 1
			step = 0
		var u: float = float(step) / float(steps[i1 - first])
		step += 1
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
		if nose > 0.0:
			info.y *= smoothstep(0.0, nose, age)
		if tail_m > 0.0:
			info.y *= smoothstep(0.0, tail_m, info.x)
		verts[r * 2] = hub + dir * _inner_m
		verts[r * 2 + 1] = hub + dir * lerpf(_inner_m, _outer_m, lerpf(_blade_end, 1.0, smoothstep(0.0, SPREAD_AGE, age)))
		uvs[r * 2] = Vector2(age, 0.0)
		uvs[r * 2 + 1] = Vector2(age, 1.0)
		uv2s[r * 2] = info
		uv2s[r * 2 + 1] = info
	if narrowest_m > 0.0 and cam != null:
		_open_towards(wielder_xf.affine_inverse() * cam.global_position, verts, uvs)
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


## Moves the inner edge sideways where the arc is too narrow for the camera. The whole stroke opens in one direction,
## across the line from its first to its last point.
func _open_towards(eye: Vector3, verts: PackedVector3Array, uvs: PackedVector2Array) -> void:
	var rings: int = verts.size() / 2
	var along: Vector3 = verts[rings * 2 - 1] - verts[1]
	var across: Vector3 = along.cross((verts[rings * 2 - 1] + verts[1]) * 0.5 - eye).normalized()
	var sum: float = 0.0
	for r: int in range(rings):
		sum += (verts[r * 2] - verts[r * 2 + 1]).dot(across)
	if _open_side == 0.0 or _clock_sec <= CHOOSE_SIDE_SEC:
		_open_side = 1.0 if sum >= 0.0 else -1.0
	across *= _open_side
	for r: int in range(rings):
		var missing: float = narrowest_m - (verts[r * 2] - verts[r * 2 + 1]).dot(across)
		verts[r * 2] += across * maxf(0.0, missing) * smoothstep(0.0, 0.25, uvs[r * 2].x)
