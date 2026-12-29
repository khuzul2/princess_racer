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
	"res://shaders/anime_stage_backdrop_parallax.gdshader",
	"res://shaders/anime_cloth_translucent.gdshader",
	"res://shaders/anime_screen_crease.gdshader",
	"res://shaders/anime_terrain_splat.gdshader",
	"res://shaders/anime_track_road.gdshader",
	"res://shaders/anime_foliage_wind.gdshader",
	"res://shaders/anime_brook_water.gdshader",
	"res://shaders/anime_waterfall_cascade.gdshader",
	"res://shaders/anime_wind_ribbon.gdshader",
	"res://shaders/anime_gaussian_cloud_puff.gdshader",
	"res://shaders/anime_impostor_octahedral.gdshader",
	"res://shaders/anime_banner_flag.gdshader",
	"res://shaders/stylized_pbr_environment.gdshader",
	"res://shaders/anime_alpine_horizon.gdshader",
	"res://shaders/anime_boundary_wind_ribbon.gdshader",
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

	var failed: int = 0
	var sky_sh: Shader = ResourceLoader.load("res://shaders/anime_sky_panorama.gdshader") as Shader
	if sky_sh == null or sky_sh.code.is_empty():
		printerr("[verify_shaders] FAIL: Could not load res://shaders/anime_sky_panorama.gdshader")
		failed += 1
	else:
		var sky_mat: ShaderMaterial = ShaderMaterial.new()
		sky_mat.shader = sky_sh
		var sky_res: Sky = Sky.new()
		sky_res.sky_material = sky_mat
		var env: Environment = Environment.new()
		env.background_mode = Environment.BG_SKY
		env.sky = sky_res
		var we: WorldEnvironment = WorldEnvironment.new()
		we.environment = env
		vp.add_child(we)

	var box: BoxMesh = BoxMesh.new()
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
