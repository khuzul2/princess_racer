class_name RoyalPennantFlag3D
extends MeshInstance3D

# Subdivided Double-Sided Silk Royal Heraldic Pennant / Tournament Banner
# Driven 100% by the Unified Global World Wind Field (g_world_wind_vec, g_world_wind_travel, g_world_wind_gust)
# via res://shaders/anime_banner_flag.gdshader. Mounts directly onto existing sculpted stonework/timber finials (0 primitive poles).

const BANNER_SHADER_PATH: String = "res://shaders/anime_banner_flag.gdshader"

static var _cached_shader: Shader = null


static func create_pennant(
	parent: Node3D,
	local_pos: Vector3,
	primary_col: Color,
	trim_gold: Color = Color(0.95, 0.78, 0.34, 1.0),
	accent_col: Color = Color(0.96, 0.92, 0.84, 1.0),
	length_m: float = 2.4,
	height_m: float = 0.78,
	is_vertical: bool = false,
	swallowtail: float = 0.24,
	seed_val: float = 0.0
) -> RoyalPennantFlag3D:
	var inst: RoyalPennantFlag3D = RoyalPennantFlag3D.new()
	inst.position = local_pos
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	inst.visibility_range_end = 360.0
	inst.visibility_range_end_margin = 0.0
	inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	inst.mesh = _build_subdivided_cloth_mesh(length_m, height_m, is_vertical, 16, 4)

	if _cached_shader == null and ResourceLoader.exists(BANNER_SHADER_PATH):
		_cached_shader = ResourceLoader.load(BANNER_SHADER_PATH) as Shader
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _cached_shader
	mat.set_shader_parameter("primary_color", primary_col)
	mat.set_shader_parameter("trim_gold_color", trim_gold)
	mat.set_shader_parameter("accent_stripe_color", accent_col)
	mat.set_shader_parameter("flag_length_m", length_m)
	mat.set_shader_parameter("flag_height_m", height_m)
	mat.set_shader_parameter("is_vertical_banner", is_vertical)
	mat.set_shader_parameter("swallowtail_cut", swallowtail)
	mat.set_shader_parameter("phase_seed", seed_val)
	inst.material_override = mat

	# Expand local AABB generously so wind-vaned 360-deg horizontal flags never frustum-cull when wind rotates!
	var r_aabb: float = maxf(length_m, height_m) + 1.2
	inst.custom_aabb = AABB(Vector3(-r_aabb, -r_aabb, -r_aabb), Vector3(r_aabb * 2.0, r_aabb * 2.0, r_aabb * 2.0))

	if parent != null:
		parent.add_child(inst)
	return inst


static func _build_subdivided_cloth_mesh(
	length_m: float,
	height_m: float,
	is_vertical: bool,
	seg_along: int,
	seg_cross: int
) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var nx: int = seg_cross if is_vertical else seg_along
	var ny: int = seg_along if is_vertical else seg_cross

	var verts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	for iy: int in range(ny + 1):
		var v: float = float(iy) / float(ny)
		for ix: int in range(nx + 1):
			var u: float = float(ix) / float(nx)
			var p: Vector3
			if is_vertical:
				# Hangs downward from y = 0 to y = -length_m, centered in X [-height_m/2 .. +height_m/2]
				p = Vector3((u - 0.5) * height_m, -v * length_m, 0.0)
			else:
				# Extends along +X from 0 to length_m, tapers slightly toward flying tip
				var taper_y: float = lerpf(1.0, 0.72, u)
				p = Vector3(u * length_m, (0.5 - v) * height_m * taper_y, 0.0)
			verts.append(p)
			uvs.append(Vector2(u, v))

	var stride: int = nx + 1
	for iy: int in range(ny):
		for ix: int in range(nx):
			var i00: int = iy * stride + ix
			var i10: int = i00 + 1
			var i01: int = i00 + stride
			var i11: int = i01 + 1

			st.set_normal(Vector3(0.0, 0.0, 1.0))
			st.set_uv(uvs[i00]); st.add_vertex(verts[i00])
			st.set_uv(uvs[i10]); st.add_vertex(verts[i10])
			st.set_uv(uvs[i11]); st.add_vertex(verts[i11])

			st.set_normal(Vector3(0.0, 0.0, 1.0))
			st.set_uv(uvs[i00]); st.add_vertex(verts[i00])
			st.set_uv(uvs[i11]); st.add_vertex(verts[i11])
			st.set_uv(uvs[i01]); st.add_vertex(verts[i01])

	# Sculpted 10-sided tapered gilded-brass flagpole mast & diamond finial spire anchoring horizontal flags solidly into roofs/cornices!
	if not is_vertical:
		var pole_uv: Vector2 = Vector2(-1.0, 0.0)
		var y_bot: float = -maxf(1.35, height_m * 1.95)
		var y_collar: float = height_m * 0.56
		var y_mid_fin: float = height_m * 0.70
		var y_tip_fin: float = height_m * 0.90
		var r_bot: float = 0.044
		var r_top: float = 0.030
		var r_fin: float = 0.072
		var n_sides: int = 10
		for si: int in range(n_sides):
			var a0: float = (float(si) / float(n_sides)) * TAU
			var a1: float = (float(si + 1) / float(n_sides)) * TAU
			var n0: Vector3 = Vector3(cos(a0), 0.0, sin(a0))
			var n1: Vector3 = Vector3(cos(a1), 0.0, sin(a1))
			var b0: Vector3 = Vector3(n0.x * r_bot, y_bot, n0.z * r_bot)
			var b1: Vector3 = Vector3(n1.x * r_bot, y_bot, n1.z * r_bot)
			var t0: Vector3 = Vector3(n0.x * r_top, y_collar, n0.z * r_top)
			var t1: Vector3 = Vector3(n1.x * r_top, y_collar, n1.z * r_top)
			st.set_normal(n0); st.set_uv(pole_uv); st.add_vertex(b0)
			st.set_normal(n1); st.set_uv(pole_uv); st.add_vertex(b1)
			st.set_normal(n1); st.set_uv(pole_uv); st.add_vertex(t1)
			st.set_normal(n0); st.set_uv(pole_uv); st.add_vertex(b0)
			st.set_normal(n1); st.set_uv(pole_uv); st.add_vertex(t1)
			st.set_normal(n0); st.set_uv(pole_uv); st.add_vertex(t0)

			var f0: Vector3 = Vector3(n0.x * r_fin, y_mid_fin, n0.z * r_fin)
			var f1: Vector3 = Vector3(n1.x * r_fin, y_mid_fin, n1.z * r_fin)
			var tip_v: Vector3 = Vector3(0.0, y_tip_fin, 0.0)
			st.set_normal(n0); st.set_uv(pole_uv); st.add_vertex(t0)
			st.set_normal(n1); st.set_uv(pole_uv); st.add_vertex(t1)
			st.set_normal(n1); st.set_uv(pole_uv); st.add_vertex(f1)
			st.set_normal(n0); st.set_uv(pole_uv); st.add_vertex(t0)
			st.set_normal(n1); st.set_uv(pole_uv); st.add_vertex(f1)
			st.set_normal(n0); st.set_uv(pole_uv); st.add_vertex(f0)

			var fn_up: Vector3 = (n0 + n1 + Vector3.UP * 0.9).normalized()
			st.set_normal(fn_up); st.set_uv(pole_uv); st.add_vertex(f0)
			st.set_normal(fn_up); st.set_uv(pole_uv); st.add_vertex(f1)
			st.set_normal(fn_up); st.set_uv(pole_uv); st.add_vertex(tip_v)

	return st.commit()
