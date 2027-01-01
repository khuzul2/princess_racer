class_name LotusLanterns
extends MultiMeshInstance3D

## Lotus flowers of paper with a candle, which float on a brook. shaders/painted_lantern.gdshader says what the colours and
## coordinates of their mesh mean.

const RINGS: Array[Array] = [ # petals, turned by so many, tip: metres from the middle and up, half width, 0 outer to 1 inner
	[8, 0.0, 0.33, 0.105, 0.085, 0.0],
	[8, 0.5, 0.25, 0.195, 0.080, 0.5],
	[6, 0.2, 0.15, 0.245, 0.066, 1.0],
]
const ACROSS: int = 4 # cells across a petal
const ALONG: int = 5 # and from its foot to its tip
const SHINE_M: float = 1.7


func _init(places: PackedVector3Array) -> void:
	name = "LotusLanterns"
	var flower: ArrayMesh = _flower()
	flower.surface_set_material(0, PaintedLook.make("painted_lantern.gdshader"))
	flower.surface_set_material(1, PaintedLook.make("painted_lantern_shine.gdshader"))
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = flower
	multimesh.instance_count = places.size()
	for i: int in places.size():
		multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(i) * 2.4).scaled(Vector3.ONE * (0.9 + 0.1 * float(i % 3))), places[i]))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_range_end = 135.0


func _flower() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring: Array in RINGS:
		for k: int in int(ring[0]):
			_add_petal(st, (float(k) + float(ring[1])) * TAU / float(ring[0]), Vector2(ring[2], ring[3]), ring[4], ring[5])
	_add_round(st, 0.36, 0.012, Color(0.0, 1.0, 0.0)) # the leaf below
	for side: int in 6: # the flame
		var a: Vector3 = Vector3(0.022, 0.0, 0.0).rotated(Vector3.UP, side * TAU / 6.0)
		var b: Vector3 = Vector3(0.022, 0.0, 0.0).rotated(Vector3.UP, (side + 1) * TAU / 6.0)
		for corner: Vector3 in [a, b, Vector3(0.0, 0.075, 0.0), b, a, Vector3(0.0, -0.030, 0.0)]:
			st.set_color(Color(0.0, 0.0, 1.0))
			st.set_uv(Vector2(0.5, 0.5))
			st.add_vertex(corner + Vector3(0.0, 0.150, 0.0))
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	st.clear()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_round(st, SHINE_M, -0.045, Color.WHITE) # below the leaf also where that dips with the waves
	return st.commit(mesh)


## A petal that is narrow at its foot, hollow in the middle and bent up to a point.
func _add_petal(st: SurfaceTool, turn: float, tip: Vector2, half_wide: float, inner: float) -> void:
	var points: PackedVector3Array = PackedVector3Array()
	for j: int in ALONG + 1:
		var v: float = float(j) / ALONG
		var wide: float = half_wide * pow(sin(PI * lerpf(0.13, 1.0, pow(v, 1.15))), 0.8)
		for i: int in ACROSS + 1:
			var u: float = float(i) / ACROSS * 2.0 - 1.0
			var out: float = lerpf(0.045, tip.x, v)
			var up: float = 0.022 + (tip.y - 0.022) * pow(v, 1.7) + u * u * wide * 0.55
			points.append(Vector3(out, up, u * wide).rotated(Vector3.UP, turn))
	for j: int in ALONG:
		for i: int in ACROSS:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				st.set_color(Color(inner, 0.0, 0.0))
				st.set_uv(Vector2(float(i + corner.x) / ACROSS, float(j + corner.y) / ALONG))
				st.add_vertex(points[(j + corner.y) * (ACROSS + 1) + i + corner.x])


func _add_round(st: SurfaceTool, radius: float, high: float, color: Color) -> void:
	const SIDES: int = 20
	for side: int in SIDES:
		for corner: Vector2i in [Vector2i(0, 0), Vector2i(side, 1), Vector2i(side + 1, 1)]:
			var way: Vector2 = Vector2.from_angle(float(corner.x) * TAU / SIDES) * float(corner.y)
			st.set_color(color)
			st.set_uv(way if color == Color.WHITE else Vector2(float(corner.x) / SIDES, float(corner.y)))
			st.add_vertex(Vector3(way.x * radius, high, way.y * radius))
