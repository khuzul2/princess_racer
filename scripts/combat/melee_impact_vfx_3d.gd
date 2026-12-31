class_name MeleeImpactVfx3D
extends Node3D

## Impact of a melee blow at the point where the weapon meets the target: a drawn star along the cut, sparks,
## bits of what the target is made of, a ring for charged blows and a short flash of light.
## All of it is simulated here, so that it can stand still together with the frozen hit.

enum TargetKind {
	STRAW = 0,
	WOOD = 1,
	METAL = 2,
}

const STAR_SHADER: Shader = preload("res://shaders/anime_impact_star.gdshader")
const NEEDLE_SHADER: Shader = preload("res://shaders/anime_light_needle.gdshader")

## While the blow is frozen, sparks and bits hang in the air, but the star already tears open and shows the target again.
const FROZEN_TIME_SCALE: float = 0.08
const FROZEN_STAR_TIME_SCALE: float = 0.8

const CAMERA_OFFSET_M: float = 0.34
## Largest half size of a star for each metre between it and the camera, so that it never covers the whole picture.
const LARGEST_PER_METRE: float = 0.5
const TINTS: Array[Color] = [
	Color(1.0, 0.70, 0.26),
	Color(1.0, 0.58, 0.12),
	Color(1.0, 0.28, 0.50),
]
const PALE_SPARK: Color = Color(1.0, 0.93, 0.76)


class Flare:
	extends RefCounted
	var pos: Vector3 = Vector3.ZERO
	var axis: Vector3 = Vector3.RIGHT
	var normal: Vector3 = Vector3.ZERO  # zero = turns to the camera
	var half_size: Vector2 = Vector2.ONE
	var age: float = 0.0
	var life: float = 0.15
	var pattern: float = 0.0  # random seed of a star, below 0 for a ring
	var tint: Color = Color.WHITE  # linear, like the tint of the streaks


class Streak:
	extends RefCounted
	var pos: Vector3 = Vector3.ZERO
	var vel: Vector3 = Vector3.ZERO
	var width: float = 0.02
	var stretch_sec: float = 0.03
	var drag: float = 5.0
	var age: float = 0.0
	var life: float = 0.25
	var tint: Color = Color.WHITE


class Chip:
	extends RefCounted
	var pos: Vector3 = Vector3.ZERO
	var vel: Vector3 = Vector3.ZERO
	var long_axis: Vector3 = Vector3.RIGHT
	var flat_axis: Vector3 = Vector3.UP
	var spin_axis: Vector3 = Vector3.FORWARD
	var spin_rate: float = 10.0
	var half_size: Vector2 = Vector2(0.05, 0.005)
	var age: float = 0.0
	var life: float = 0.7
	var tint: Color = Color.WHITE


var _flares: Array[Flare] = []
var _streaks: Array[Streak] = []
var _chips: Array[Chip] = []
var _mesh_node: MeshInstance3D = null
var _array_mesh: ArrayMesh = null
var _star_mat: ShaderMaterial = null
var _needle_mat: ShaderMaterial = null
var _chip_mat: StandardMaterial3D = null
var _flash_light: OmniLight3D = null
var _flash_age: float = 1.0
var _flash_life: float = 0.12
var _flash_energy: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	top_level = true
	_star_mat = ShaderMaterial.new()
	_star_mat.shader = STAR_SHADER
	_needle_mat = ShaderMaterial.new()
	_needle_mat.shader = NEEDLE_SHADER
	_chip_mat = StandardMaterial3D.new()
	_chip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_chip_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_chip_mat.vertex_color_use_as_albedo = true
	_chip_mat.vertex_color_is_srgb = true
	_array_mesh = ArrayMesh.new()
	_mesh_node = MeshInstance3D.new()
	_mesh_node.name = "ImpactMesh"
	_mesh_node.mesh = _array_mesh
	_mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_mesh_node.visible = false
	add_child(_mesh_node)
	_flash_light = OmniLight3D.new()
	_flash_light.name = "ImpactLight"
	_flash_light.shadow_enabled = false
	_flash_light.light_specular = 0.2
	_flash_light.visible = false
	add_child(_flash_light)


## `out_dir` points from the target to the attacker, `cut_dir` is the direction in which the weapon moves. `amount`
## below 1 makes fewer sparks and bits, for a blow that lands on several targets at once.
func spawn_impact(contact: Vector3, out_dir: Vector3, cut_dir: Vector3, tier: int, is_heavy: bool, is_thrust: bool, kind: int, amount: float = 1.0) -> void:
	var t: int = clampi(tier, 0, 2)
	var tint: Color = TINTS[t]
	var power: float = 1.0 if t >= 2 else (0.60 if t == 1 else (0.42 if is_heavy else 0.25))
	var n: Vector3 = out_dir.normalized() if out_dir.length_squared() > 1e-6 else Vector3.BACK
	var cut: Vector3 = cut_dir.normalized() if cut_dir.length_squared() > 1e-6 else Vector3.RIGHT

	var star: Flare = Flare.new()
	star.pos = contact
	star.axis = Vector3.UP.cross(cut).normalized() if (is_thrust and absf(cut.y) < 0.95) else cut
	var star_size: float = lerpf(0.60, 1.45, power)
	star.half_size = Vector2(star_size, star_size * (0.90 if is_thrust else 0.78))
	star.life = lerpf(0.13, 0.19, power)
	star.age = star.life * 0.10
	star.pattern = _rng.randf()
	star.tint = tint.srgb_to_linear()
	_flares.append(star)

	if t >= 1 or is_heavy:
		var ring: Flare = Flare.new()
		ring.pos = contact
		ring.axis = star.axis
		ring.normal = cut if is_thrust else Vector3.ZERO
		var ring_size: float = lerpf(0.62, 1.45, power)
		ring.half_size = Vector2(ring_size, ring_size * (1.0 if is_thrust else 0.62))
		ring.life = lerpf(0.17, 0.26, power)
		ring.age = ring.life * 0.12
		ring.pattern = -1.0 - _rng.randf()
		ring.tint = star.tint
		_flares.append(ring)

	var streak_count: int = int(roundf(lerpf(9.0, 26.0, power) * (1.35 if kind == TargetKind.METAL else 1.0) * amount))
	for i: int in range(streak_count):
		var s: Streak = Streak.new()
		# Two of three follow the weapon, the others burst back towards the attacker.
		var lead: Vector3 = (cut * 0.92 + n * 0.30) if i % 3 != 0 else (n * 0.85 + cut * 0.25 + Vector3.UP * 0.35)
		var dir: Vector3 = (lead.normalized() + _random_in_sphere() * (0.55 if i % 3 != 0 else 0.80)).normalized()
		var speed: float = lerpf(5.0, 9.5, power) * _rng.randf_range(0.55, 1.45)
		s.vel = dir * speed
		s.pos = contact + dir * _rng.randf_range(0.02, 0.10)
		s.width = lerpf(0.016, 0.030, power) * _rng.randf_range(0.7, 1.25)
		s.stretch_sec = _rng.randf_range(0.028, 0.048)
		s.life = lerpf(0.17, 0.32, power) * _rng.randf_range(0.6, 1.2)
		s.tint = tint.lerp(PALE_SPARK, _rng.randf_range(0.0, 0.6)).srgb_to_linear()
		_streaks.append(s)
		_step_streak(s, 0.020)

	if kind != TargetKind.METAL:
		var chip_count: int = int(roundf(lerpf(8.0, 30.0, power) * amount))
		for i: int in range(chip_count):
			var c: Chip = Chip.new()
			var c_dir: Vector3 = (cut * 0.55 + n * 0.45 + Vector3.UP * 0.35 + _random_in_sphere() * 0.95).normalized()
			c.vel = c_dir * lerpf(2.2, 4.6, power) * _rng.randf_range(0.5, 1.4)
			c.pos = contact + _random_in_sphere() * 0.07
			c.long_axis = _random_in_sphere().normalized()
			c.flat_axis = c.long_axis.cross(_random_in_sphere()).normalized()
			c.spin_axis = _random_in_sphere().normalized()
			c.spin_rate = _rng.randf_range(6.0, 22.0)
			c.life = _rng.randf_range(0.45, 0.85)
			if kind == TargetKind.STRAW:
				c.half_size = Vector2(_rng.randf_range(0.045, 0.105), _rng.randf_range(0.005, 0.009))
				c.tint = Color(0.93, 0.78, 0.42).lerp(Color(0.72, 0.53, 0.24), _rng.randf())
			else:
				c.half_size = Vector2(_rng.randf_range(0.022, 0.055), _rng.randf_range(0.006, 0.012))
				c.tint = Color(0.86, 0.66, 0.44).lerp(Color(0.52, 0.33, 0.20), _rng.randf())
			_chips.append(c)

	_flash_age = 0.0
	_flash_life = lerpf(0.10, 0.20, power)
	_flash_energy = lerpf(0.22, 0.90, power)
	_flash_light.light_color = tint.lerp(Color.WHITE, 0.35)
	_flash_light.omni_range = lerpf(2.4, 5.0, power)
	_flash_light.global_position = contact + n * 0.45 + Vector3(0.0, 0.25, 0.0)


func is_alive() -> bool:
	return not (_flares.is_empty() and _streaks.is_empty() and _chips.is_empty()) or _flash_age < _flash_life


func get_live_count() -> int:
	return _flares.size() + _streaks.size() + _chips.size()


func clear_all() -> void:
	_flares.clear()
	_streaks.clear()
	_chips.clear()
	_flash_age = _flash_life
	_flash_light.visible = false
	_array_mesh.clear_surfaces()
	_mesh_node.visible = false


func advance(delta: float, is_frozen: bool) -> void:
	var dt: float = delta * (FROZEN_TIME_SCALE if is_frozen else 1.0)
	var star_dt: float = delta * (FROZEN_STAR_TIME_SCALE if is_frozen else 1.0)
	for i: int in range(_flares.size() - 1, -1, -1):
		_flares[i].age += star_dt
		if _flares[i].age >= _flares[i].life:
			_flares.remove_at(i)
	for i: int in range(_streaks.size() - 1, -1, -1):
		_step_streak(_streaks[i], dt)
		if _streaks[i].age >= _streaks[i].life:
			_streaks.remove_at(i)
	for i: int in range(_chips.size() - 1, -1, -1):
		var c: Chip = _chips[i]
		c.age += dt
		if c.age >= c.life:
			_chips.remove_at(i)
			continue
		c.vel += Vector3(0.0, -9.8, 0.0) * dt
		c.vel *= exp(-2.4 * dt)
		c.pos += c.vel * dt
		var turn: Basis = Basis(c.spin_axis, c.spin_rate * dt)
		c.long_axis = turn * c.long_axis
		c.flat_axis = turn * c.flat_axis
	_flash_age += dt


func rebuild(cam: Camera3D) -> void:
	if _flash_age < _flash_life:
		var k: float = 1.0 - _flash_age / _flash_life
		_flash_light.light_energy = _flash_energy * k * k
		_flash_light.visible = true
	elif _flash_light.visible:
		_flash_light.visible = false
	if cam == null or get_live_count() == 0:
		if _mesh_node.visible:
			_array_mesh.clear_surfaces()
			_mesh_node.visible = false
		return
	var cam_pos: Vector3 = cam.global_position
	var cam_right: Vector3 = cam.global_transform.basis.x.normalized()
	_array_mesh.clear_surfaces()
	_add_chips()
	_add_flares(cam_pos, cam_right)
	_add_streaks(cam_pos)
	_mesh_node.global_transform = Transform3D.IDENTITY
	_mesh_node.visible = true


func _step_streak(s: Streak, dt: float) -> void:
	s.age += dt
	s.vel += Vector3(0.0, -7.0, 0.0) * dt
	s.vel *= exp(-s.drag * dt)
	s.pos += s.vel * dt


func _random_in_sphere() -> Vector3:
	for _try: int in range(8):
		var v: Vector3 = Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
		var l2: float = v.length_squared()
		if l2 <= 1.0 and l2 > 0.0025:
			return v
	return Vector3(0.3, 0.5, 0.2)


func _add_flares(cam_pos: Vector3, cam_right: Vector3) -> void:
	if _flares.is_empty():
		return
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var uv2s: PackedVector2Array = PackedVector2Array()
	var cols: PackedColorArray = PackedColorArray()
	for f: Flare in _flares:
		var to_cam: Vector3 = (cam_pos - f.pos).normalized()
		var nrm: Vector3 = to_cam if f.normal == Vector3.ZERO else f.normal
		var ax: Vector3 = f.axis - nrm * f.axis.dot(nrm)
		if ax.length_squared() < 0.02:
			ax = cam_right - nrm * cam_right.dot(nrm)
			if ax.length_squared() < 1e-4:
				ax = Vector3.UP.cross(nrm)
		ax = ax.normalized()
		var ay: Vector3 = nrm.cross(ax).normalized()
		var cam_distance: float = cam_pos.distance_to(f.pos)
		var center: Vector3 = f.pos + to_cam * minf(CAMERA_OFFSET_M, cam_distance * 0.4)
		var half_size: Vector2 = f.half_size * minf(1.0, cam_distance * LARGEST_PER_METRE / maxf(f.half_size.x, f.half_size.y))
		var progress: float = clampf(f.age / f.life, 0.0, 1.0)
		var corners: Array[Vector2] = [Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0)]
		for idx: int in [0, 1, 2, 0, 2, 3]:
			var q: Vector2 = corners[idx]
			verts.append(center + ax * (q.x * half_size.x) + ay * (q.y * half_size.y))
			uvs.append(q * 0.5 + Vector2(0.5, 0.5))
			uv2s.append(Vector2(progress, f.pattern))
			cols.append(f.tint)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_COLOR] = cols
	_array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_array_mesh.surface_set_material(_array_mesh.get_surface_count() - 1, _star_mat)


func _add_streaks(cam_pos: Vector3) -> void:
	if _streaks.is_empty():
		return
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var cols: PackedColorArray = PackedColorArray()
	for s: Streak in _streaks:
		var k: float = clampf(s.age / s.life, 0.0, 1.0)
		var tail: Vector3 = s.pos - s.vel * s.stretch_sec
		var side: Vector3 = s.vel.cross(cam_pos - s.pos)
		if side.length_squared() < 1e-8:
			continue
		side = side.normalized() * s.width * (1.0 - 0.6 * k)
		var col: Color = Color(s.tint.r, s.tint.g, s.tint.b, 1.0 - k * k)
		append_needle(verts, uvs, cols, s.pos, tail, side, col)
	if verts.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	_array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_array_mesh.surface_set_material(_array_mesh.get_surface_count() - 1, _needle_mat)


func _add_chips() -> void:
	if _chips.is_empty():
		return
	var verts: PackedVector3Array = PackedVector3Array()
	var cols: PackedColorArray = PackedColorArray()
	for c: Chip in _chips:
		var k: float = clampf(c.age / c.life, 0.0, 1.0)
		var shrink: float = 1.0 - smoothstep(0.72, 1.0, k)
		var a: Vector3 = c.long_axis * c.half_size.x * shrink
		var b: Vector3 = c.flat_axis * c.half_size.y * shrink
		# A tumbling straw catches the light in turns.
		var glint: float = 0.70 + 0.34 * absf(c.long_axis.cross(c.flat_axis).y)
		var col: Color = Color(c.tint.r * glint, c.tint.g * glint, c.tint.b * glint, 1.0)
		for p: Vector3 in [c.pos - a - b, c.pos + a - b * 0.35, c.pos + a + b * 0.35, c.pos - a - b, c.pos + a + b * 0.35, c.pos - a + b]:
			verts.append(p)
			cols.append(col)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	_array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_array_mesh.surface_set_material(_array_mesh.get_surface_count() - 1, _chip_mat)


## Adds one pointed streak as two triangles for `anime_light_needle.gdshader`.
static func append_needle(verts: PackedVector3Array, uvs: PackedVector2Array, cols: PackedColorArray, front: Vector3, tail: Vector3, side: Vector3, col: Color) -> void:
	var p: Array[Vector3] = [front - side, tail - side, tail + side, front + side]
	var t: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)]
	for idx: int in [0, 1, 2, 0, 2, 3]:
		verts.append(p[idx])
		uvs.append(t[idx])
		cols.append(col)
