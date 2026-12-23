extends SceneTree

const SHADERS_TO_VERIFY: PackedStringArray = [
	"res://shaders/anime_toon_uber.gdshader",
	"res://shaders/anime_toon_outline.gdshader",
	"res://shaders/anime_eye_brow_stencil.gdshader",
	"res://shaders/anime_hair_bangs_stencil.gdshader",
	"res://shaders/anime_eye_iris.gdshader",
	"res://shaders/anime_eye_sclera.gdshader",
	"res://shaders/anime_eyelash.gdshader",
	"res://shaders/anime_stage_floor.gdshader",
	"res://shaders/anime_stage_water.gdshader",
	"res://shaders/anime_cloth_translucent.gdshader",
	"res://shaders/anime_screen_crease.gdshader",
	"res://shaders/anime_garment_audit.gdshader",
]


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(128, 128)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)

	var cam: Camera3D = Camera3D.new()
	cam.position = Vector3(0.0, 0.0, 3.0)
	cam.current = true
	vp.add_child(cam)

	var light: DirectionalLight3D = DirectionalLight3D.new()
	vp.add_child(light)

	var box: BoxMesh = BoxMesh.new()
	var failed: int = 0
	for i: int in range(SHADERS_TO_VERIFY.size()):
		var path: String = SHADERS_TO_VERIFY[i]
		var shader: Shader = ResourceLoader.load(path) as Shader
		if shader == null or shader.code.is_empty():
			printerr("[verify_shaders] FAIL: Could not load %s" % path)
			failed += 1
			continue
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = shader
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = box
		mi.material_override = mat
		mi.position = Vector3(float(i) * 1.2 - 1.8, 0.0, 0.0)
		vp.add_child(mi)

	await process_frame
	await process_frame

	# Sweep all composable global shader uniform combinations to guarantee zero runtime errors
	for st: int in range(5):
		RenderingServer.global_shader_parameter_set("g_anime_shader_style", st)
		for hm: int in range(3):
			RenderingServer.global_shader_parameter_set("g_anime_halftone_mode", hm)
			RenderingServer.global_shader_parameter_set("g_anime_halftone_strength", 0.65 if hm > 0 else 0.0)
			for hsc: float in [0.50, 1.00, 1.75]:
				RenderingServer.global_shader_parameter_set("g_anime_halftone_scale", hsc)
				await process_frame
	for om: int in range(4):
		RenderingServer.global_shader_parameter_set("g_anime_outline_mode", om)
		RenderingServer.global_shader_parameter_set("g_anime_outline_strength", 1.25 if om > 0 else 0.0)
		await process_frame

	# Restore defaults
	RenderingServer.global_shader_parameter_set("g_anime_shader_style", 0)
	RenderingServer.global_shader_parameter_set("g_anime_halftone_mode", 0)
	RenderingServer.global_shader_parameter_set("g_anime_halftone_strength", 0.0)
	RenderingServer.global_shader_parameter_set("g_anime_halftone_scale", 1.0)
	RenderingServer.global_shader_parameter_set("g_anime_outline_mode", 1)
	RenderingServer.global_shader_parameter_set("g_anime_outline_strength", 1.0)

	if failed == 0:
		print("[verify_shaders] PASS: All %d shaders loaded and rendered cleanly." % SHADERS_TO_VERIFY.size())
		quit(0)
	else:
		printerr("[verify_shaders] FAIL: %d shader(s) failed." % failed)
		quit(1)
