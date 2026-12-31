class_name PaintStrokes3D
extends MeshInstance3D

## Lays distant things down in dabs of paint before the lens blur softens them (painted_distance.gdshader). A child of
## the camera that fills the picture.

const DAB_PX: float = 8.0 # radius of the largest dabs in a picture that is 900 pixels high

var _mat: ShaderMaterial = ShaderMaterial.new()
var _set: Vector3 = Vector3.ZERO # what the shader has now: dab, blur_from, blur_over


func _init() -> void:
	name = "PaintStrokes"
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mesh = quad
	_mat.shader = load("res://shaders/painted_distance.gdshader") as Shader
	_mat.render_priority = Material.RENDER_PRIORITY_MIN # after the solid world, before sparks, trails and signs
	material_override = _mat
	extra_cull_margin = 16384.0
	position = Vector3(0.0, 0.0, -1.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The dabs grow over the same distance as the blur of the lens. strength: 0 off, 1 normal
func follow(lens: CameraAttributesPractical, strength: float) -> void:
	visible = strength > 0.01
	var now: Vector3 = Vector3(DAB_PX * strength, lens.dof_blur_far_distance, lens.dof_blur_far_transition)
	if visible and not now.is_equal_approx(_set):
		_set = now
		_mat.set_shader_parameter("dab", now.x)
		_mat.set_shader_parameter("blur_from", now.y)
		_mat.set_shader_parameter("blur_over", now.z)
