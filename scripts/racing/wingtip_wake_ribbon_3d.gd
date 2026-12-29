class_name WingtipWakeRibbon3D
extends MeshInstance3D

# Architecture §4.1: Zero-allocation pooled 28-knot dual-wingtip helical vortex trail on Flying Mounts.
# Thickens with airspeed & Skim-Rush, and shifts color across Sky-Drift charge tiers (Misty White -> Azure -> Rose -> Gold).

const MAX_KNOTS: int = 28
const SAMPLE_INTERVAL_SEC: float = 0.022

var _knots_l: PackedVector3Array = PackedVector3Array()
var _knots_r: PackedVector3Array = PackedVector3Array()
var _rights_l: PackedVector3Array = PackedVector3Array()
var _rights_r: PackedVector3Array = PackedVector3Array()
var _head_count: int = 0
var _sample_accum: float = 0.0

var _im_mesh: ImmediateMesh = null
var _mat: StandardMaterial3D = null


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_im_mesh = ImmediateMesh.new()
	mesh = _im_mesh
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.vertex_color_use_as_albedo = true
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_mat.disable_fog = true
	material_override = _mat
	_knots_l.resize(MAX_KNOTS)
	_knots_r.resize(MAX_KNOTS)
	_rights_l.resize(MAX_KNOTS)
	_rights_r.resize(MAX_KNOTS)


func clear_trail() -> void:
	_head_count = 0
	if _im_mesh != null:
		_im_mesh.clear_surfaces()


func step_trail(
	delta: float,
	active: bool,
	tip_l_ws: Vector3,
	tip_r_ws: Vector3,
	side_axis_ws: Vector3,
	airspeed_mps: float,
	drift_tier: int,
	is_skim_rush: bool
) -> void:
	if _im_mesh == null:
		return
	if not active or airspeed_mps < 7.5:
		if _head_count > 0:
			clear_trail()
		return

	_sample_accum += delta
	if _sample_accum >= SAMPLE_INTERVAL_SEC or _head_count == 0:
		_sample_accum = 0.0
		var limit: int = mini(_head_count, MAX_KNOTS - 1)
		for i: int in range(limit, 0, -1):
			_knots_l[i] = _knots_l[i - 1]
			_knots_r[i] = _knots_r[i - 1]
			_rights_l[i] = _rights_l[i - 1]
			_rights_r[i] = _rights_r[i - 1]
		_knots_l[0] = tip_l_ws
		_knots_r[0] = tip_r_ws
		_rights_l[0] = side_axis_ws
		_rights_r[0] = side_axis_ws
		_head_count = mini(_head_count + 1, MAX_KNOTS)

	if _head_count < 2:
		return

	var base_col: Color = Color(0.92, 0.96, 1.0, 0.34)
	if drift_tier == 1:
		base_col = Color(0.26, 0.72, 1.0, 0.56)
	elif drift_tier == 2:
		base_col = Color(1.0, 0.36, 0.66, 0.64)
	elif drift_tier >= 3:
		base_col = Color(1.0, 0.84, 0.28, 0.74)
	elif is_skim_rush:
		base_col = Color(0.62, 0.92, 1.0, 0.50)

	var spd_k: float = clampf((airspeed_mps - 8.0) / 20.0, 0.15, 1.25)
	var half_w_base: float = (0.11 if is_skim_rush or drift_tier > 0 else 0.072) * spd_k

	_im_mesh.clear_surfaces()
	_emit_ribbon(_knots_l, _rights_l, base_col, half_w_base)
	_emit_ribbon(_knots_r, _rights_r, base_col, half_w_base)


func _emit_ribbon(pts: PackedVector3Array, axes: PackedVector3Array, col: Color, half_w: float) -> void:
	_im_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i: int in range(_head_count):
		var t: float = 1.0 - (float(i) / float(maxi(1, _head_count - 1)))
		var fade: float = t * t
		var w: float = half_w * (0.35 + 0.65 * t)
		var c: Color = Color(col.r, col.g, col.b, col.a * fade)
		var ax: Vector3 = axes[i]
		_im_mesh.surface_set_color(c)
		_im_mesh.surface_add_vertex(pts[i] - ax * w)
		_im_mesh.surface_set_color(c)
		_im_mesh.surface_add_vertex(pts[i] + ax * w)
	_im_mesh.surface_end()
