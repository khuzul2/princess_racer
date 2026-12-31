class_name CombatSprites3D
extends Node3D

## Drawn dust clouds, dizzy stars and sparkles that always face the camera, all in one draw call.
## They run on game time, so they slow down together with everything else in a finisher.

enum Kind {
	DUST = 0,
	STAR = 1,
	SPARKLE = 2,
}

const SPRITE_SHADER: Shader = preload("res://shaders/anime_cartoon_sprite.gdshader")
const MAX_SPRITES: int = 224
const FLOATS_PER_SPRITE: int = 20
const DUST_TINT: Color = Color(1.0, 0.93, 0.82)
const STAR_TINT: Color = Color(1.0, 0.80, 0.22)


class Sprite:
	extends RefCounted
	var kind: int = Kind.DUST
	var pos: Vector3 = Vector3.ZERO
	var vel: Vector3 = Vector3.ZERO
	var lift: float = 0.0
	var drag: float = 3.0
	var size_from: float = 0.3
	var size_to: float = 0.6
	var roll: float = 0.0
	var roll_speed: float = 0.0
	var age: float = 0.0
	var life: float = 0.6
	var pattern: float = 0.0
	var tint: Color = Color.WHITE


var _sprites: Array[Sprite] = []
## Sprites that something else places anew in every frame, such as the stars around a dizzy head.
var _placed: Array[Sprite] = []
var _node: MultiMeshInstance3D = null
var _multimesh: MultiMesh = null
var _buffer: PackedFloat32Array = PackedFloat32Array()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	top_level = true
	# Behind everything that places a sprite in the same frame
	process_priority = 40
	var quad: ArrayMesh = ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, -0.5, 0.0), Vector3(0.5, -0.5, 0.0), Vector3(0.5, 0.5, 0.0), Vector3(-0.5, 0.5, 0.0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.use_colors = true
	_multimesh.use_custom_data = true
	_multimesh.mesh = quad
	_multimesh.instance_count = MAX_SPRITES
	_multimesh.visible_instance_count = 0
	_buffer.resize(MAX_SPRITES * FLOATS_PER_SPRITE)
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = SPRITE_SHADER
	_node = MultiMeshInstance3D.new()
	_node.name = "Sprites"
	_node.multimesh = _multimesh
	_node.material_override = mat
	_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_node.layers = FinisherCutIn.GAME_CAMERA_ONLY_LAYER
	_node.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	_node.visible = false
	add_child(_node)


## A burst of dust at a place where something lands or pushes off. `along` is the way that it is blown.
func add_dust(at: Vector3, along: Vector3, count: int, size_m: float, speed_mps: float = 2.4, tint: Color = DUST_TINT) -> void:
	for i: int in range(count):
		var s: Sprite = _new_sprite(Kind.DUST)
		if s == null:
			return
		var a: float = (float(i) + _rng.randf()) / float(count) * TAU
		var out: Vector3 = Vector3(cos(a), 0.0, sin(a))
		s.pos = at + out * size_m * 0.35 + Vector3(0.0, size_m * _rng.randf_range(0.12, 0.35), 0.0)
		s.vel = (out * _rng.randf_range(0.5, 1.1) + along * _rng.randf_range(0.2, 1.0)) * speed_mps
		s.lift = _rng.randf_range(0.25, 0.7)
		s.drag = 4.2
		s.size_from = size_m * _rng.randf_range(0.45, 0.75)
		s.size_to = size_m * _rng.randf_range(1.1, 1.7)
		s.life = _rng.randf_range(0.45, 0.85)
		s.roll = _rng.randf_range(-0.5, 0.5)
		s.roll_speed = _rng.randf_range(-0.7, 0.7)
		s.tint = tint * _rng.randf_range(0.94, 1.04)
		s.tint.a = 0.86


## Little lights that drift away and twinkle.
func add_sparkles(at: Vector3, spread_m: float, count: int, tint: Color, speed: Vector3 = Vector3.ZERO, size_m: float = 0.16) -> void:
	for _i: int in range(count):
		var s: Sprite = _new_sprite(Kind.SPARKLE)
		if s == null:
			return
		var off: Vector3 = Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.6, 1.0), _rng.randf_range(-1.0, 1.0))
		s.pos = at + off * spread_m
		s.vel = speed * _rng.randf_range(0.2, 0.9) + off * 1.6
		s.lift = _rng.randf_range(-0.5, 0.6)
		s.drag = 2.6
		s.size_from = size_m * _rng.randf_range(0.6, 1.6)
		s.size_to = s.size_from * 0.5
		s.life = _rng.randf_range(0.35, 0.95)
		s.roll = _rng.randf_range(0.0, PI)
		s.tint = tint


## Little stars that jump off, for a piece that snaps back into its place.
func add_pop_stars(at: Vector3, count: int, size_m: float) -> void:
	for i: int in range(count):
		var s: Sprite = _new_sprite(Kind.STAR)
		if s == null:
			return
		var a: float = (float(i) + _rng.randf() * 0.6) / float(count) * TAU
		s.pos = at
		s.vel = Vector3(cos(a), 0.9, sin(a)) * _rng.randf_range(1.6, 2.6)
		s.lift = -5.0
		s.drag = 1.8
		s.size_from = size_m
		s.size_to = size_m * 0.35
		s.life = _rng.randf_range(0.40, 0.60)
		s.roll = _rng.randf_range(0.0, TAU)
		s.roll_speed = _rng.randf_range(-9.0, 9.0)
		s.tint = STAR_TINT


## Shows a star for this frame only.
func place_star(at: Vector3, size_m: float, roll: float, alpha: float) -> void:
	if _placed.size() >= 48:
		return
	var s: Sprite = Sprite.new()
	s.kind = Kind.STAR
	s.pos = at
	s.size_from = size_m
	s.size_to = size_m
	s.roll = roll
	s.tint = STAR_TINT
	s.tint.a = alpha
	_placed.append(s)


func get_live_count() -> int:
	return _sprites.size()


func clear_all() -> void:
	_sprites.clear()
	_placed.clear()
	_multimesh.visible_instance_count = 0
	_node.visible = false


func _new_sprite(kind: int) -> Sprite:
	if _sprites.size() >= MAX_SPRITES:
		return null
	var s: Sprite = Sprite.new()
	s.kind = kind
	s.pattern = _rng.randf()
	_sprites.append(s)
	return s


func _process(delta: float) -> void:
	if _sprites.is_empty() and _placed.is_empty():
		if _node.visible:
			_node.visible = false
			_multimesh.visible_instance_count = 0
		return
	var shown: int = 0
	for i: int in range(_sprites.size() - 1, -1, -1):
		var s: Sprite = _sprites[i]
		s.age += delta
		if s.age >= s.life:
			_sprites.remove_at(i)
			continue
		s.vel.y += s.lift * delta
		s.vel *= exp(-s.drag * delta)
		s.pos += s.vel * delta
		s.roll += s.roll_speed * delta
		shown = _write(shown, s)
	for s: Sprite in _placed:
		shown = _write(shown, s)
	_placed.clear()
	_multimesh.buffer = _buffer
	_multimesh.visible_instance_count = shown
	_node.visible = shown > 0


func _write(index: int, s: Sprite) -> int:
	if index >= MAX_SPRITES:
		return index
	var k: float = clampf(s.age / s.life, 0.0, 1.0)
	var size: float = lerpf(s.size_from, s.size_to, 1.0 - pow(1.0 - k, 2.5))
	var o: int = index * FLOATS_PER_SPRITE
	_buffer[o] = size
	_buffer[o + 1] = 0.0
	_buffer[o + 2] = 0.0
	_buffer[o + 3] = s.pos.x
	_buffer[o + 4] = 0.0
	_buffer[o + 5] = size
	_buffer[o + 6] = 0.0
	_buffer[o + 7] = s.pos.y
	_buffer[o + 8] = 0.0
	_buffer[o + 9] = 0.0
	_buffer[o + 10] = size
	_buffer[o + 11] = s.pos.z
	var tint: Color = s.tint.srgb_to_linear()
	_buffer[o + 12] = tint.r
	_buffer[o + 13] = tint.g
	_buffer[o + 14] = tint.b
	_buffer[o + 15] = s.tint.a
	_buffer[o + 16] = k
	_buffer[o + 17] = s.pattern
	_buffer[o + 18] = s.roll
	_buffer[o + 19] = float(s.kind)
	return index + 1
