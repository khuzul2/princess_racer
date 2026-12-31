extends SceneTree

## Uses every shader in res://shaders/ on a surface, on the screen or as a sky and fails if one of them has an error.
## Without a window (--headless) the shaders are compiled but not drawn.

const SHADER_DIR: String = "res://shaders/"


## Counts the shader errors that the engine reports. The engine may call it from any thread.
class ShaderErrors:
	extends Logger

	var _mutex: Mutex = Mutex.new()
	var _count: int = 0

	func _log_error(
		_function: String, _file: String, _line: int, _code: String, _rationale: String,
		_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]
	) -> void:
		if error_type == Logger.ERROR_TYPE_SHADER:
			_mutex.lock()
			_count += 1
			_mutex.unlock()

	func get_count() -> int:
		_mutex.lock()
		var count: int = _count
		_mutex.unlock()
		return count


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	var errors: ShaderErrors = ShaderErrors.new()
	OS.add_logger(errors)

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

	var paths: PackedStringArray = PackedStringArray()
	for file_name: String in DirAccess.get_files_at(SHADER_DIR):
		if file_name.ends_with(".gdshader"):
			paths.append(SHADER_DIR + file_name)

	# A grid that fits into the picture, because the graphics card only draws what can be seen
	var failed: PackedStringArray = PackedStringArray()
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3.ONE * 0.4
	var columns: int = maxi(1, ceili(sqrt(float(paths.size()))))
	for i: int in range(paths.size()):
		var errors_before: int = errors.get_count()
		var shader: Shader = ResourceLoader.load(paths[i]) as Shader
		if shader == null or shader.code.is_empty():
			printerr("[verify_shaders] FAIL: Could not load %s" % paths[i])
			failed.append(paths[i])
			continue
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = shader
		if shader.get_mode() == Shader.MODE_SKY:
			_add_sky(vp, mat)
		elif shader.get_mode() == Shader.MODE_SPATIAL:
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.mesh = box
			mi.material_override = mat
			var cell: Vector2 = Vector2(float(i % columns), floorf(float(i) / float(columns))) - Vector2.ONE * float(columns - 1) * 0.5
			mi.position = Vector3(cell.x, -cell.y, 0.0) * (3.6 / float(columns))
			vp.add_child(mi)
		elif shader.get_mode() == Shader.MODE_CANVAS_ITEM:
			var panel: ColorRect = ColorRect.new()
			panel.size = Vector2(16.0, 16.0)
			panel.material = mat
			vp.add_child(panel)
		else:
			printerr("[verify_shaders] FAIL: This check can't use the shader type of %s yet" % paths[i])
			failed.append(paths[i])
			continue
		RenderingServer.force_sync()
		if errors.get_count() > errors_before:
			printerr("[verify_shaders] FAIL: %s has an error" % paths[i])
			failed.append(paths[i])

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

	OS.remove_logger(errors)
	if paths.is_empty():
		printerr("[verify_shaders] FAIL: No shaders found in %s" % SHADER_DIR)
		quit(1)
	elif failed.is_empty() and errors.get_count() == 0:
		var done: String = "compiled" if DisplayServer.get_name() == "headless" else "compiled and drawn"
		print("[verify_shaders] PASS: %d shaders %s without errors." % [paths.size(), done])
		quit(0)
	else:
		printerr("[verify_shaders] FAIL: %d of %d shaders, %d errors reported." % [failed.size(), paths.size(), errors.get_count()])
		quit(1)


func _add_sky(vp: SubViewport, mat: ShaderMaterial) -> void:
	var sky: Sky = Sky.new()
	sky.sky_material = mat
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.environment = env
	vp.add_child(world_env)
