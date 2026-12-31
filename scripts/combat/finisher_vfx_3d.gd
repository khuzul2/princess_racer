class_name FinisherVfx3D
extends Node3D

## The big light effects of a full charge: a wave that runs over the yard, a ring around her, a comet, light that breaks
## out of the ground, a star that falls from the sky, and arrows of light that burst apart.
## They run on game time, so slow motion holds them up. Only the falling star keeps real time, because it lands in the
## moment in which time runs on.

## `source` is whatever came with the order for the star or the arrows.
signal star_landed(at: Vector3, source: RefCounted)
## An arrow of light has reached the target that it was sent to.
signal star_arrow_arrived(target: Node3D, at: Vector3, dir: Vector3, source: RefCounted)

enum Shape {
	WAVE = 0,
	RING = 1,
	COMET = 2,
}

const WAVE_SHADER: Shader = preload("res://shaders/anime_light_wave.gdshader")

## Crest, body and tail of the light
const PALETTES: Dictionary = {
	&"wooden_sword": [Color(1.0, 0.97, 0.92), Color(1.0, 0.16, 0.46), Color(0.42, 0.16, 1.0)],
	&"wooden_lance": [Color(1.0, 0.98, 0.86), Color(1.0, 0.47, 0.05), Color(1.0, 0.12, 0.38)],
	&"wooden_bow": [Color(0.95, 0.99, 1.0), Color(0.14, 0.55, 1.0), Color(0.50, 0.18, 1.0)],
}
const GLOWS: int = 14
const LIGHTS: int = 3
const GRID_COLUMNS: int = 60
const GRID_ROWS: int = 14
const DUST_EVERY_M: float = 1.3
const ARROW_GRAVITY_MPS2: float = 13.0


class Glow:
	extends RefCounted
	var node: MeshInstance3D = null
	var mat: ShaderMaterial = null
	var is_on: bool = false
	var kind: int = Shape.WAVE
	var delay: float = 0.0
	var age: float = 0.0
	var life: float = 1.0
	var origin: Vector3 = Vector3.ZERO
	var dir: Vector3 = Vector3.FORWARD
	var speed_mps: float = 0.0
	## Speed at the end, as a part of the one at the start
	var end_speed: float = 1.0
	var gone_m: float = 0.0
	var run_m: float = INF
	## Radius, height and length: at the start, when it is full, and now
	var size_from: Vector3 = Vector3.ONE
	var size_to: Vector3 = Vector3.ONE
	var size_now: Vector3 = Vector3.ONE
	var grow_sec: float = 0.2
	var spread_rad: float = 2.1
	var strength: float = 1.0
	var is_on_ground: bool = true
	var rises: bool = false
	## A ring that stands upright across the way instead of lying on the ground
	var stands: bool = false
	## A spike of light leans to this side.
	var lean: Vector3 = Vector3.ZERO
	## The comet that stays in front of something
	var follow: Node3D = null
	var follow_offset: Vector3 = Vector3.ZERO
	var next_dust_m: float = 0.0
	## The full charge whose light knocks over what it reaches. Without one it only shines.
	var source: RefCounted = null


class StarArrow:
	extends RefCounted
	var pos: Vector3 = Vector3.ZERO
	var vel: Vector3 = Vector3.ZERO
	var age: float = 0.0
	var life: float = 1.0
	var size: float = 0.3
	var roll: float = 0.0
	var tint: Color = Color.WHITE
	var target: Node3D = null
	var source: RefCounted = null


class FlashLight:
	extends RefCounted
	var node: OmniLight3D = null
	var age: float = 1.0
	var life: float = 0.0
	var energy: float = 0.0


static var _grid: ArrayMesh = null

var _glows: Array[Glow] = []
var _lights: Array[FlashLight] = []
var _next_light: int = 0
var _arrows: Array[StarArrow] = []
var _arrow_node: MeshInstance3D = null
var _arrow_mesh: ArrayMesh = null
var _arrow_mat: ShaderMaterial = null
var _sprites: CombatSprites3D = null
var _ground: Callable = Callable()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# The star that falls from the sky
var _star_glow: Glow = null
var _star_source: RefCounted = null
var _star_age: float = 0.0
var _star_sec: float = 0.0
var _star_from: Vector3 = Vector3.ZERO
var _star_to: Vector3 = Vector3.ZERO
var _star_size: float = 1.0


func setup(sprites: CombatSprites3D, ground: Callable) -> void:
	_sprites = sprites
	_ground = ground


func _init() -> void:
	top_level = true
	process_priority = 20


func _ready() -> void:
	for i: int in range(GLOWS):
		var g: Glow = Glow.new()
		g.mat = ShaderMaterial.new()
		g.mat.shader = WAVE_SHADER
		g.node = MeshInstance3D.new()
		g.node.name = "Glow%02d" % i
		g.node.mesh = _get_grid()
		g.node.material_override = g.mat
		g.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		g.node.layers = FinisherCutIn.GAME_CAMERA_ONLY_LAYER
		g.node.custom_aabb = AABB(Vector3.ONE * -14.0, Vector3.ONE * 28.0)
		g.node.visible = false
		add_child(g.node)
		_glows.append(g)
	for i: int in range(LIGHTS):
		var l: FlashLight = FlashLight.new()
		l.node = OmniLight3D.new()
		l.node.name = "FinisherLight%d" % i
		l.node.shadow_enabled = false
		l.node.light_specular = 0.2
		l.node.layers = FinisherCutIn.GAME_CAMERA_ONLY_LAYER
		l.node.visible = false
		add_child(l.node)
		_lights.append(l)
	_arrow_mat = ShaderMaterial.new()
	_arrow_mat.shader = MeleeImpactVfx3D.NEEDLE_SHADER
	_arrow_mesh = ArrayMesh.new()
	_arrow_node = MeshInstance3D.new()
	_arrow_node.name = "StarArrows"
	_arrow_node.mesh = _arrow_mesh
	_arrow_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrow_node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_arrow_node.layers = FinisherCutIn.GAME_CAMERA_ONLY_LAYER
	_arrow_node.visible = false
	add_child(_arrow_node)


## A plain grid. The shader bends it into a wave, a ring or a comet. Its rows are closer together at the crest.
static func _get_grid() -> ArrayMesh:
	if _grid != null:
		return _grid
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	for r: int in range(GRID_ROWS + 1):
		var t: float = float(r) / float(GRID_ROWS)
		for c: int in range(GRID_COLUMNS + 1):
			var uv: Vector2 = Vector2(float(c) / float(GRID_COLUMNS), 1.0 - t * t)
			verts.append(Vector3(uv.x - 0.5, uv.y, 0.0))
			normals.append(Vector3.BACK)
			uvs.append(uv)
	var row: int = GRID_COLUMNS + 1
	for r: int in range(GRID_ROWS):
		for c: int in range(GRID_COLUMNS):
			var a: int = r * row + c
			indices.append_array(PackedInt32Array([a, a + 1, a + row, a + 1, a + row + 1, a + row]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	_grid = ArrayMesh.new()
	_grid.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _grid


# =============================================================================
# Effects
# =============================================================================

## A crescent that runs away from her over the ground. `size` 1 is about 7 m wide.
## `carried_mps` is the speed of the mount, so that the wave runs ahead of it.
func add_wave(from_ws: Vector3, dir_ws: Vector3, run_m: float, size: float, weapon_id: StringName, on_ground: bool = true, carried_mps: float = 0.0) -> Glow:
	var g: Glow = _start_glow(Shape.WAVE, weapon_id)
	g.origin = from_ws
	g.dir = _get_dir(dir_ws, on_ground)
	g.is_on_ground = on_ground
	g.run_m = run_m
	g.speed_mps = 25.0 + carried_mps * 1.25
	g.end_speed = 0.55
	g.life = run_m / (g.speed_mps * 0.775)
	g.size_from = Vector3(1.5, 0.7, 0.9) * size
	g.size_to = Vector3(4.1, 1.75, 2.9) * size
	g.grow_sec = 0.20
	g.spread_rad = 2.0
	return g


## A ring around a place, up to `radius_m`.
func add_ring(center_ws: Vector3, radius_m: float, height_m: float, life_sec: float, weapon_id: StringName) -> Glow:
	var g: Glow = _start_glow(Shape.RING, weapon_id)
	g.origin = center_ws
	g.life = life_sec
	g.size_from = Vector3(0.7, height_m * 0.55, 0.5)
	g.size_to = Vector3(radius_m, height_m, minf(2.4, radius_m * 0.32))
	g.grow_sec = life_sec
	g.spread_rad = TAU
	return g


## A comet that flies ahead, nose first.
func add_comet(from_ws: Vector3, dir_ws: Vector3, run_m: float, radius_m: float, length_m: float, weapon_id: StringName, carried_mps: float = 0.0) -> Glow:
	var g: Glow = _start_glow(Shape.COMET, weapon_id)
	g.origin = from_ws
	g.dir = _get_dir(dir_ws, false)
	g.is_on_ground = false
	g.run_m = run_m
	g.speed_mps = 30.0 + carried_mps * 1.25
	g.end_speed = 0.7
	g.life = run_m / (g.speed_mps * 0.85)
	g.size_from = Vector3(radius_m * 0.35, 1.0, length_m * 0.30)
	g.size_to = Vector3(radius_m, 1.0, length_m)
	g.grow_sec = 0.14
	return g


## Rings that a thrust leaves behind in the air, one after the other, like a shell that breaks the sound barrier.
## `step_sec` lies between two rings.
func add_shock_rings(from_ws: Vector3, dir_ws: Vector3, count: int, step_m: float, radius_m: float, weapon_id: StringName, step_sec: float = 0.045) -> void:
	for i: int in range(count):
		var g: Glow = add_ring(from_ws + dir_ws * (step_m * float(i)), radius_m * lerpf(1.0, 0.72, float(i) / float(maxi(1, count - 1))), 0.55, 0.34, weapon_id)
		g.dir = _get_dir(dir_ws, false)
		g.stands = true
		g.is_on_ground = false
		g.delay = step_sec * float(i)
		g.size_from = Vector3(0.45, 0.35, 0.3)
		g.size_to.z = 0.75


## A comet around the front of a mount, or around an arrow. `offset` is in the space of what it follows.
func add_following_comet(follow: Node3D, offset: Vector3, life_sec: float, radius_m: float, length_m: float, weapon_id: StringName) -> Glow:
	var g: Glow = add_comet(follow.global_position, -follow.global_transform.basis.z, 1.0, radius_m, length_m, weapon_id)
	g.follow = follow
	g.follow_offset = offset
	g.speed_mps = 0.0
	g.run_m = INF
	g.life = life_sec
	return g


## Light that breaks out of the ground, one after the other along a line.
func add_eruptions(from_ws: Vector3, dir_ws: Vector3, count: int, step_m: float, height_m: float, weapon_id: StringName) -> Array[Glow]:
	var out: Array[Glow] = []
	var dir: Vector3 = _get_dir(dir_ws, true)
	var side: Vector3 = Vector3.UP.cross(dir)
	for i: int in range(count):
		var g: Glow = _start_glow(Shape.COMET, weapon_id)
		var k: float = float(i) / float(maxi(1, count - 1))
		var size: float = lerpf(1.0, 0.62, k)
		var turn: float = 1.0 if i % 2 == 0 else -1.0
		g.origin = from_ws + dir * (step_m * float(i)) + side * (0.55 * turn * minf(1.0, float(i)))
		g.dir = Vector3.UP
		g.lean = side * (turn * _rng.randf_range(0.10, 0.34) * minf(1.0, float(i))) + dir * _rng.randf_range(0.02, 0.22)
		g.rises = true
		g.delay = 0.050 * float(i)
		g.life = 0.50
		g.size_from = Vector3(0.22, 1.0, 0.4)
		g.size_to = Vector3(0.62 * size, 1.0, height_m * size)
		g.grow_sec = 0.12
		out.append(g)
	return out


## A star that falls on `at` within `sec` real seconds, over her head and away from her.
func drop_star(at: Vector3, dir_ws: Vector3, sec: float, size_m: float, weapon_id: StringName, source: RefCounted = null) -> void:
	_finish_star(false)
	_star_source = source
	_star_to = at
	# It comes out of the sky behind the target, so that the game camera sees all of its way.
	_star_from = at + _get_dir(dir_ws, true) * 14.0 + Vector3(0.0, 7.4, 0.0) - Vector3.UP.cross(_get_dir(dir_ws, true)) * 6.5
	_star_age = 0.0
	_star_sec = maxf(sec, 0.05)
	_star_size = size_m
	_star_glow = _start_glow(Shape.COMET, weapon_id)
	_star_glow.is_on_ground = false
	_star_glow.dir = (_star_to - _star_from).normalized()
	_star_glow.origin = _star_from
	_star_glow.life = 1000.0
	_star_glow.size_from = Vector3(0.75, 1.0, 7.5) * size_m
	_star_glow.size_to = _star_glow.size_from
	_star_glow.grow_sec = 0.01


## Arrows of light that burst out of a place like a firework. The first ones look for the targets that are given.
## `size` grows with the distance, so that one sees them over the whole yard.
func burst_star_arrows(at: Vector3, away_ws: Vector3, count: int, targets: Array[Node3D], weapon_id: StringName, size: float = 1.0, source: RefCounted = null) -> void:
	var tints: Array = PALETTES.get(weapon_id, PALETTES[&"wooden_bow"]) as Array
	var away: Vector3 = _get_dir(away_ws, true)
	for i: int in range(count):
		var s: StarArrow = StarArrow.new()
		s.pos = at
		s.size = _rng.randf_range(0.34, 0.52) * size
		s.roll = _rng.randf_range(0.0, TAU)
		s.tint = (tints[1] as Color).lerp(tints[2] as Color, _rng.randf()).lerp(Color(1.0, 0.86, 0.40), 0.35 if i % 3 == 0 else 0.0)
		if i < targets.size():
			s.target = targets[i]
			s.source = source
			var sec: float = 0.55
			var way: Vector3 = _get_aim(targets[i]) - at
			s.vel = way / sec + Vector3.UP * (0.5 * ARROW_GRAVITY_MPS2 * sec)
			s.life = sec
		else:
			var a: float = (float(i) + _rng.randf_range(-0.25, 0.25)) / float(count) * TAU
			var out: Vector3 = Vector3(cos(a), 0.0, sin(a))
			s.vel = (out * _rng.randf_range(3.5, 7.5) + away * 1.5 + Vector3.UP * _rng.randf_range(4.6, 8.2)) * lerpf(1.0, size, 0.40)
			s.life = _rng.randf_range(1.4, 2.0)
		_arrows.append(s)


func add_light(at: Vector3, color: Color, energy: float, range_m: float, life_sec: float) -> void:
	var l: FlashLight = _lights[_next_light]
	_next_light = (_next_light + 1) % LIGHTS
	l.age = 0.0
	l.life = life_sec
	l.energy = energy
	l.node.light_color = color
	l.node.omni_range = range_m
	l.node.global_position = at
	l.node.light_energy = energy
	l.node.visible = true


static func get_tint(weapon_id: StringName) -> Color:
	return (PALETTES.get(weapon_id, PALETTES[&"wooden_sword"]) as Array)[1] as Color


## All lights, also those that are off
func get_glows() -> Array[Glow]:
	return _glows


## True if the light has come as far as `at` by now.
func has_reached(g: Glow, at: Vector3, radius_m: float) -> bool:
	if g.age <= 0.0:
		return false  # It hasn't appeared yet.
	var way: Vector3 = at - g.origin
	if g.rises:
		return Vector2(way.x, way.z).length() < g.size_now.x + radius_m
	if absf(way.y) > 3.0 and g.is_on_ground:
		return false
	way.y = 0.0
	if g.kind == Shape.RING:
		return way.length() < g.size_now.x + radius_m
	var dir: Vector3 = Vector3(g.dir.x, 0.0, g.dir.z).normalized()
	var half_width: float = g.size_now.x * (0.86 if g.kind == Shape.WAVE else 1.0) + radius_m * 0.5
	var ahead: float = way.dot(dir)
	var beside: float = (way - dir * ahead).length()
	# The ends of the crescent come later than its middle.
	var behind: float = g.size_now.x * 0.55 * pow(minf(1.0, beside / maxf(0.1, half_width)), 2.0) if g.kind == Shape.WAVE else 0.0
	return beside < half_width and ahead > -0.6 and ahead < g.gone_m - behind + radius_m


func is_showing() -> bool:
	if not _arrows.is_empty() or _star_glow != null:
		return true
	for g: Glow in _glows:
		if g.is_on:
			return true
	return false


func clear_all() -> void:
	_star_glow = null
	_star_source = null
	_arrows.clear()
	_draw_arrows()
	for g: Glow in _glows:
		g.is_on = false
		g.node.visible = false
	for l: FlashLight in _lights:
		l.age = l.life
		l.node.visible = false


# =============================================================================
# Frame
# =============================================================================
func _process(delta: float) -> void:
	_step_star(delta)
	for g: Glow in _glows:
		if g.is_on:
			_step_glow(g, delta)
	_step_arrows(delta)
	for l: FlashLight in _lights:
		if not l.node.visible:
			continue
		l.age += delta
		var k: float = 1.0 - l.age / maxf(l.life, 0.01)
		l.node.visible = k > 0.0
		l.node.light_energy = l.energy * maxf(0.0, k) * maxf(0.0, k)


func _start_glow(kind: int, weapon_id: StringName) -> Glow:
	var g: Glow = null
	for cand: Glow in _glows:
		if not cand.is_on:
			g = cand
			break
		if g == null or cand.age / cand.life > g.age / g.life:
			g = cand
	var node: MeshInstance3D = g.node
	var mat: ShaderMaterial = g.mat
	if g == _star_glow:
		_star_glow = null
	var i: int = _glows.find(g)
	# A fresh record, so that nobody who still holds the old one changes this light.
	g.is_on = false
	g = Glow.new()
	g.node = node
	g.mat = mat
	g.is_on = true
	g.kind = kind
	_glows[i] = g
	var colors: Array = PALETTES.get(weapon_id, PALETTES[&"wooden_sword"]) as Array
	mat.set_shader_parameter("shape", kind)
	mat.set_shader_parameter("crest_color", colors[0])
	mat.set_shader_parameter("body_color", colors[1])
	mat.set_shader_parameter("tail_color", colors[2])
	mat.set_shader_parameter("seed", _rng.randf_range(0.0, 40.0))
	# A ring that grows past the camera would cover the whole picture.
	mat.set_shader_parameter("near_fade_begin_m", 2.2 if kind == Shape.RING else 0.9)
	mat.set_shader_parameter("near_fade_end_m", 5.5 if kind == Shape.RING else 2.6)
	node.visible = false
	return g


func _step_glow(g: Glow, delta: float) -> void:
	if g.delay > 0.0:
		g.delay -= delta
		return
	g.age += delta
	if g.age >= g.life or (g.follow != null and not is_instance_valid(g.follow)):
		g.is_on = false
		g.node.visible = false
		return
	var k: float = g.age / g.life
	var speed: float = g.speed_mps * lerpf(1.0, g.end_speed, k)
	var step: float = minf(speed * delta, g.run_m - g.gone_m)
	g.gone_m += step
	if g.gone_m >= g.run_m and g.life > 1e-3 and k < 0.80 and g.speed_mps > 0.0:
		# It ran against a wall and breaks there.
		g.age = g.life * 0.80
	var grown: float = 1.0 - pow(1.0 - clampf(g.age / g.grow_sec, 0.0, 1.0), 2.4)
	g.size_now = g.size_from.lerp(g.size_to, grown)
	if g.kind == Shape.WAVE:
		g.size_now.y *= 1.0 - 0.45 * smoothstep(0.55, 1.0, k)
	elif g.kind == Shape.RING:
		g.size_now.y *= 1.0 - 0.70 * smoothstep(0.35, 1.0, k)

	var at: Vector3 = g.origin
	var basis: Basis = Basis.IDENTITY
	if g.follow != null:
		var f: Transform3D = g.follow.global_transform.orthonormalized()
		at = f * g.follow_offset
		basis = f.basis
		g.gone_m += delta * 22.0
	elif g.rises:
		var up: Vector3 = (Vector3.UP + g.lean).normalized()
		at = Vector3(g.origin.x, _ground_y(g.origin) - 0.12, g.origin.z) + up * g.size_now.z
		basis = Basis.looking_at(up, Vector3.RIGHT)
		if g.next_dust_m <= 0.0:
			g.next_dust_m = INF
			var foot: Vector3 = at - up * g.size_now.z + Vector3(0.0, 0.15, 0.0)
			_sprites.add_dust(foot, Vector3.ZERO, 5, 0.75, 3.0)
			_sprites.add_sparkles(foot + Vector3(0.0, 0.8, 0.0), 0.7, 5, Color(1.0, 0.90, 0.62), Vector3.UP * 4.0, 0.20)
	elif g.stands:
		at = g.origin
		basis = Basis.looking_at(g.dir, Vector3.UP if absf(g.dir.y) < 0.95 else Vector3.RIGHT) * Basis(Vector3.RIGHT, -PI * 0.5)
	else:
		at = g.origin + g.dir * g.gone_m
		if g.is_on_ground:
			at.y = _ground_y(at)
			basis = _get_ground_basis(at, g.dir) if g.kind == Shape.WAVE else basis
		else:
			basis = Basis.looking_at(g.dir, Vector3.UP if absf(g.dir.y) < 0.95 else Vector3.RIGHT)
		_leave_dust(g, at)
	g.node.global_transform = Transform3D(basis, at)
	g.node.visible = true
	g.mat.set_shader_parameter("radius_m", g.size_now.x)
	g.mat.set_shader_parameter("height_m", g.size_now.y)
	g.mat.set_shader_parameter("length_m", g.size_now.z)
	g.mat.set_shader_parameter("spread_rad", g.spread_rad)
	g.mat.set_shader_parameter("age", k)
	g.mat.set_shader_parameter("travelled_m", g.gone_m if g.kind != Shape.RING else g.size_now.x * 1.5)
	g.mat.set_shader_parameter("strength", g.strength)


## The wave tears dust and little lights out of the ground on both sides.
func _leave_dust(g: Glow, at: Vector3) -> void:
	if g.kind == Shape.RING:
		var r: float = g.size_now.x
		if r < g.next_dust_m:
			return
		g.next_dust_m = r + 2.2
		for i: int in range(6):
			var a: float = (float(i) + _rng.randf()) / 6.0 * TAU
			var out: Vector3 = Vector3(cos(a), 0.0, sin(a))
			var p: Vector3 = g.origin + out * r
			p.y = _ground_y(p)
			_sprites.add_dust(p, out * 1.2, 1, 0.70, 3.0)
		return
	if g.gone_m < g.next_dust_m or g.speed_mps <= 0.0:
		return
	g.next_dust_m = g.gone_m + DUST_EVERY_M
	var side: Vector3 = Vector3.UP.cross(g.dir).normalized()
	if g.kind == Shape.WAVE:
		if g.is_on_ground:
			for s: float in [-1.0, 1.0]:
				var p: Vector3 = at + side * (s * g.size_now.x * _rng.randf_range(0.35, 0.75)) - g.dir * (g.size_now.x * 0.35)
				p.y = _ground_y(p)
				_sprites.add_dust(p, g.dir * 1.1 + side * s * 0.5, 1, 0.80, 3.2)
		_sprites.add_sparkles(at + Vector3(0.0, g.size_now.y * 0.7, 0.0) - g.dir, g.size_now.x * 0.5, 3, Color(1.0, 0.86, 0.72), g.dir * 6.0, 0.20)
	else:
		_sprites.add_sparkles(at - g.dir * 0.6, g.size_now.x * 0.8, 3, Color(1.0, 0.90, 0.66), g.dir * 4.0, 0.18)


func _step_star(delta: float) -> void:
	if _star_glow == null:
		return
	_star_age += SlowMotion.to_real_sec(delta)
	var k: float = clampf(_star_age / _star_sec, 0.0, 1.0)
	# It gets faster and faster.
	var at: Vector3 = _star_from.lerp(_star_to, pow(k, 1.5))
	_star_glow.origin = at
	_star_glow.gone_m = 0.0
	_star_glow.strength = smoothstep(0.0, 0.15, k)
	_sprites.place_star(at - _star_glow.dir * 0.3, _star_size * lerpf(1.5, 1.9, k), _star_age * 9.0, smoothstep(0.0, 0.1, k))
	_sprites.add_sparkles(at, 0.6 * _star_size, 2, Color(1.0, 0.88, 0.55), -_star_glow.dir * 3.0, 0.34)
	if k >= 1.0:
		_finish_star(true)


func _finish_star(has_landed: bool) -> void:
	if _star_glow == null:
		return
	var source: RefCounted = _star_source
	_star_glow.is_on = false
	_star_glow.node.visible = false
	_star_glow = null
	_star_source = null
	if has_landed:
		star_landed.emit(_star_to, source)


func _step_arrows(delta: float) -> void:
	if _arrows.is_empty():
		if _arrow_node.visible:
			_draw_arrows()
		return
	for i: int in range(_arrows.size() - 1, -1, -1):
		var s: StarArrow = _arrows[i]
		s.age += delta
		s.vel.y -= ARROW_GRAVITY_MPS2 * delta
		s.pos += s.vel * delta
		s.roll += delta * 7.0
		var is_sent: bool = s.target != null
		if is_sent and (not is_instance_valid(s.target) or not s.target.is_inside_tree()):
			s.target = null
			is_sent = false
		if is_sent and s.age < s.life:
			# It follows a target that walks on.
			s.pos = s.pos.lerp(_get_aim(s.target), clampf(delta / maxf(0.02, s.life - s.age + delta), 0.0, 1.0) * 0.35)
		if is_sent and s.age >= s.life:
			star_arrow_arrived.emit(s.target, s.pos, s.vel.normalized(), s.source)
			_sprites.add_pop_stars(s.pos, 4, s.size * 0.55)
			_arrows.remove_at(i)
			continue
		var ground_y: float = _ground_y(s.pos) + 0.06
		if s.age >= s.life or (s.pos.y < ground_y and s.vel.y < 0.0):
			if s.pos.y < ground_y + 0.3:
				_sprites.add_dust(Vector3(s.pos.x, ground_y, s.pos.z), Vector3.ZERO, 2, s.size, 1.4)
				_sprites.add_pop_stars(Vector3(s.pos.x, ground_y + 0.1, s.pos.z), 2, s.size * 0.45)
			_arrows.remove_at(i)
			continue
		_sprites.place_star(s.pos, s.size, s.roll, 1.0)
	_draw_arrows()


func _draw_arrows() -> void:
	_arrow_mesh.clear_surfaces()
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if _arrows.is_empty() or cam == null:
		_arrow_node.visible = false
		return
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var cols: PackedColorArray = PackedColorArray()
	for s: StarArrow in _arrows:
		var side: Vector3 = s.vel.cross(cam.global_position - s.pos)
		if side.length_squared() < 1e-8:
			continue
		var tint: Color = s.tint.srgb_to_linear()
		tint.a = 1.0
		var length_sec: float = minf(0.13, s.age)
		MeleeImpactVfx3D.append_needle(verts, uvs, cols, s.pos, s.pos - s.vel * length_sec, side.normalized() * s.size * 0.42, tint)
	if verts.is_empty():
		_arrow_node.visible = false
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	_arrow_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_arrow_mesh.surface_set_material(0, _arrow_mat)
	_arrow_node.global_transform = Transform3D.IDENTITY
	_arrow_node.visible = true


# =============================================================================
# Ground and directions
# =============================================================================
static func _get_dir(dir_ws: Vector3, on_ground: bool) -> Vector3:
	var d: Vector3 = Vector3(dir_ws.x, 0.0 if on_ground else dir_ws.y, dir_ws.z)
	return d.normalized() if d.length_squared() > 1e-6 else Vector3.FORWARD


func _ground_y(at: Vector3) -> float:
	return float(_ground.call(at.x, at.z)) if _ground.is_valid() else at.y


## Lies on the slope and looks along `dir`.
func _get_ground_basis(at: Vector3, dir: Vector3) -> Basis:
	var side: Vector3 = Vector3.UP.cross(dir).normalized()
	var ahead: Vector3 = dir * 1.6
	ahead.y = _ground_y(at + ahead) - _ground_y(at)
	var across: Vector3 = side * 1.6
	across.y = _ground_y(at + across) - _ground_y(at)
	var up: Vector3 = ahead.cross(-across).normalized()
	if up.y < 0.0:
		up = -up
	if up.y < 0.5:
		up = Vector3.UP
	return Basis.looking_at(ahead.normalized(), up)


static func _get_aim(target: Node3D) -> Vector3:
	if target.has_method("get_target_lock_world_position"):
		return target.call("get_target_lock_world_position") as Vector3
	return target.global_position + Vector3(0.0, 1.2, 0.0)
