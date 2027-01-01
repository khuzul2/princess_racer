class_name PaintStrokes3D
extends MeshInstance3D

## Lays distant things down in paint before the lens blur softens them, in one of three styles. A child of the camera that
## fills the picture.

const STYLES: PackedStringArray = [ # in the order of GraphicsManager.PaintStrokesStyle; all take the same values
	"res://shaders/painted_distance.gdshader",
	"res://shaders/painted_distance_brush.gdshader",
	"res://shaders/painted_distance_patches.gdshader",
]
const DAB_PX: float = 8.0 # radius of the largest dabs in a picture that is 900 pixels high, at 100 %
const BOLD_FROM: float = 1.3 # the strongest optical profile; up to here the strokes look as the profiles were designed
const DAB_PX_MAX: float = 30.0 # the same at 200 %, the end of the slider

var _mat: ShaderMaterial = ShaderMaterial.new()
var _style: int = 0 # what the shader has now
var _set: Vector3 = Vector3.ZERO


func _init() -> void:
	name = "PaintStrokes"
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mesh = quad
	_mat.shader = load(STYLES[_style]) as Shader
	_mat.render_priority = Material.RENDER_PRIORITY_MIN # after the solid world, before sparks, trails and signs
	material_override = _mat
	extra_cull_margin = 16384.0
	position = Vector3(0.0, 0.0, -1.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## look: from GraphicsManager.get_paint_strokes(). x: 0 off, 1 normal, 2 very bold; y: where the dabs begin; z: how much farther on they
## are largest. style: a GraphicsManager.PaintStrokesStyle
func apply(look: Vector3, style: int) -> void:
	visible = look.x > 0.01
	if visible and style != _style:
		_style = style
		_mat.shader = load(STYLES[style]) as Shader # keeps the values below
	if visible and not look.is_equal_approx(_set):
		_set = look
		# up to BOLD_FROM the dabs only grow; above it they also grow much faster, cover their subject and begin sooner,
		# or the lens blur would swallow the difference
		var bold: float = clampf((look.x - BOLD_FROM) / (2.0 - BOLD_FROM), 0.0, 1.0)
		_mat.set_shader_parameter("dab", lerpf(DAB_PX * minf(look.x, BOLD_FROM), DAB_PX_MAX, bold))
		_mat.set_shader_parameter("bold", bold)
		_mat.set_shader_parameter("from_m", look.y)
		_mat.set_shader_parameter("over_m", look.z)
