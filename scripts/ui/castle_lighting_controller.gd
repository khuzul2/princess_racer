class_name CastleLightingController
extends RefCounted

## Applies anime_toon_uber.gdshader (preserving glTF base colours + vertex colours)
## to the 3D castle diorama and synchronizes all RoyalStageBackdrop lighting presets
## across sun, shadows, sky panorama, atmospheric depth fog, ambient/hemisphere tints,
## warm window/lantern glow, and drifting particles.

const TOON_UBER_SHADER_PATH: String = "res://shaders/anime_toon_uber.gdshader"
const SKY_SHADER_PATH: String = "res://shaders/anime_sky_panorama.gdshader"
const SKY_VISTA_PATH: String = "res://assets/tracks/textures/tex_sky_shinkai_cumulus_vista.png"
const SKY_VISTA_FALLBACK_PATH: String = "res://assets/tracks/textures/tex_sky_meadowbrook_vista.png"
const CLOUD_SHADER_PATH: String = "res://shaders/anime_gaussian_cloud_puff.gdshader"
const CLOUD_ATLAS_PATH: String = "res://assets/tracks/textures/tex_anime_cloud_puff_atlas_rgba.png"
const FIREFLY_SHADER_PATH: String = "res://shaders/castle_firefly.gdshader"

const DEFAULT_LIGHTING_PRESET_ID: String = "meadowbrook_pavilion"

var active_preset_id: String = DEFAULT_LIGHTING_PRESET_ID
var active_is_twilight: bool = false

var _toon_shader: Shader = null
var _sky_material: ShaderMaterial = null
var _cloud_material: ShaderMaterial = null
var _cloud_mmi: MultiMeshInstance3D = null
var _firefly_material: ShaderMaterial = null
var _firefly_mmi: MultiMeshInstance3D = null
var _painted_landscape: CastlePaintedLandscape = null
var _all_toon_mats: Array[ShaderMaterial] = []
var _place_mats: Dictionary = {} # place_id -> Array[ShaderMaterial]
var _window_mats: Array[ShaderMaterial] = []
var _lantern_mats: Array[ShaderMaterial] = []
var _mirror_mats: Array[ShaderMaterial] = []
var _glow_lights: Array[OmniLight3D] = []
var _glow_light_base_energies: PackedFloat32Array = PackedFloat32Array()

var _particles: CPUParticles3D = null
var _particle_mat: StandardMaterial3D = null
var _orb_tex: ImageTexture = null
var _petal_tex: ImageTexture = null


func set_painted_landscape(landscape: CastlePaintedLandscape) -> void:
	_painted_landscape = landscape


func setup_environment_and_sky(world_env: WorldEnvironment, key_light: DirectionalLight3D, host_node: Node3D) -> void:
	if DisplayServer.get_name() != "headless":
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)

	var sky_sh: Shader = ResourceLoader.load(SKY_SHADER_PATH) as Shader if ResourceLoader.exists(SKY_SHADER_PATH) else null
	var env: Environment = Environment.new()
	if sky_sh != null:
		_sky_material = ShaderMaterial.new()
		_sky_material.shader = sky_sh
		var vista_path: String = SKY_VISTA_PATH if ResourceLoader.exists(SKY_VISTA_PATH) else SKY_VISTA_FALLBACK_PATH
		if ResourceLoader.exists(vista_path):
			_sky_material.set_shader_parameter("vista_panorama_tex", ResourceLoader.load(vista_path))
			_sky_material.set_shader_parameter("use_vista_panorama", true)
			_sky_material.set_shader_parameter("vista_repeat_count", 2.0)
			_sky_material.set_shader_parameter("vista_yaw_offset", 0.145)
			_sky_material.set_shader_parameter("painted_sky", true)
			_sky_material.set_shader_parameter("sky_cloud_recede", 0.62)
		else:
			_sky_material.set_shader_parameter("use_vista_panorama", false)
			_sky_material.set_shader_parameter("painted_sky", false)
		var sky: Sky = Sky.new()
		sky.sky_material = _sky_material
		env.background_mode = Environment.BG_SKY
		env.sky = sky
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.45, 0.72, 0.96, 1.0)

	# Match Royal Proving Grounds film_curve.gdshaderinc (AgX, exposure 0.98, contrast 1.05, saturation 1.07)
	# so all PaintedFlora, PaintedGrass, PaintedMountains, and PaintedSky colors arrive true to the painting!
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.98
	env.tonemap_white = 7.2

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY if env.sky != null else Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.68, 0.78, 0.98, 1.0)
	env.ambient_light_sky_contribution = 0.62
	env.ambient_light_energy = 0.25
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# Light aerial perspective starting far behind the cottage & fields so midground stays crisp while far hills melt into mountains
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 115.0
	env.fog_depth_end = 360.0
	env.fog_depth_curve = 1.15
	env.fog_density = 0.22
	env.fog_light_color = Color(0.72, 0.87, 0.99, 1.0)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.28
	env.fog_aerial_perspective = 0.30
	env.fog_sky_affect = 0.0

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.00
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.07
	env.adjustment_color_correction = _build_storybook_lut()

	env.glow_enabled = true
	env.glow_normalized = true
	env.glow_intensity = 0.20
	env.glow_strength = 0.82
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.55

	if world_env != null:
		world_env.environment = env

	if key_light != null:
		var gm: Node = host_node.get_node_or_null("/root/GraphicsManager") if host_node != null else null
		key_light.shadow_enabled = bool(gm.call("are_directional_shadows_enabled")) if (gm != null and gm.has_method("are_directional_shadows_enabled")) else true
		key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		key_light.directional_shadow_blend_splits = true
		key_light.directional_shadow_split_1 = 0.08
		key_light.directional_shadow_split_2 = 0.22
		key_light.directional_shadow_split_3 = 0.50
		key_light.directional_shadow_max_distance = 190.0
		key_light.shadow_bias = 0.024
		key_light.shadow_normal_bias = 1.30
		key_light.shadow_blur = 0.92

	if host_node != null:
		_build_painted_sky_clouds(host_node)
		_build_fireflies(host_node)
		_build_atmospheric_particles(host_node)


func bind_cottage_materials(cottage_root: Node3D, place_ids: PackedStringArray, glow_lights_parent: Node3D) -> void:
	_all_toon_mats.clear()
	_place_mats.clear()
	_window_mats.clear()
	_lantern_mats.clear()
	_mirror_mats.clear()
	for pid: String in place_ids:
		_place_mats[pid] = [] as Array[ShaderMaterial]

	_toon_shader = ResourceLoader.load(TOON_UBER_SHADER_PATH) as Shader if ResourceLoader.exists(TOON_UBER_SHADER_PATH) else null
	if _toon_shader == null or cottage_root == null:
		return

	var mat_cache: Dictionary = {}
	var lantern_centers: Array[Vector3] = []
	var window_centers: Array[Vector3] = []
	_bind_recursive(cottage_root, "", place_ids, mat_cache, lantern_centers, window_centers)

	if glow_lights_parent != null:
		_build_warm_glow_lights(glow_lights_parent, lantern_centers, window_centers)


func _bind_recursive(
	node: Node,
	current_place_id: String,
	place_ids: PackedStringArray,
	mat_cache: Dictionary,
	lantern_centers: Array[Vector3],
	window_centers: Array[Vector3]
) -> void:
	var place_id: String = current_place_id
	if place_ids.has(node.name):
		place_id = node.name

	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.name.contains("mat_meadow"):
			return
		if mi.mesh != null:
			var sc: int = mi.mesh.get_surface_count()
			for s: int in range(sc):
				var orig_mat: Material = mi.get_active_material(s)
				var mat_name: String = _infer_material_name(orig_mat, mi.name)
				var alb_col: Color = Color.WHITE
				var alb_tex: Texture2D = null
				if orig_mat is BaseMaterial3D:
					var bm: BaseMaterial3D = orig_mat as BaseMaterial3D
					alb_col = bm.albedo_color
					alb_tex = bm.albedo_texture

				if mat_name == "mat_lantern_glass" and mi.is_inside_tree():
					lantern_centers.append(mi.global_transform * mi.get_aabb().get_center())
				elif mat_name == "mat_window_glass" and mi.is_inside_tree():
					window_centers.append(mi.global_transform * mi.get_aabb().get_center())

				# Each place gets its own material instances so hover highlight stays strictly local to that place
				var cache_key: String = "%s|%s|%s" % [place_id, mat_name, alb_col.to_html(true)]
				var sm: ShaderMaterial = mat_cache.get(cache_key, null) as ShaderMaterial
				if sm == null:
					sm = _create_cottage_toon_material(mat_name, alb_col, alb_tex)
					mat_cache[cache_key] = sm
					_all_toon_mats.append(sm)
					if not place_id.is_empty() and _place_mats.has(place_id):
						(_place_mats[place_id] as Array[ShaderMaterial]).append(sm)
					if mat_name == "mat_window_glass":
						_window_mats.append(sm)
					elif mat_name == "mat_lantern_glass":
						_lantern_mats.append(sm)
					elif mat_name == "mat_mirror_glass":
						_mirror_mats.append(sm)
				mi.set_surface_override_material(s, sm)

	for ch: Node in node.get_children():
		_bind_recursive(ch, place_id, place_ids, mat_cache, lantern_centers, window_centers)


func _infer_material_name(mat: Material, mesh_node_name: String) -> String:
	if mat != null and not mat.resource_name.is_empty():
		return mat.resource_name
	var idx: int = mesh_node_name.find("mat_")
	if idx >= 0:
		return mesh_node_name.substr(idx)
	return mesh_node_name


func _create_cottage_toon_material(mat_name: String, base_col: Color, alb_tex: Texture2D) -> ShaderMaterial:
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = _toon_shader
	sm.set_shader_parameter("use_vertex_color", true)
	sm.set_shader_parameter("disable_ground_contact_ao", true)
	sm.set_shader_parameter("base_tint", base_col)
	if alb_tex != null:
		sm.set_shader_parameter("albedo_tex", alb_tex)
	sm.set_meta("mat_name", mat_name)
	sm.set_meta("orig_col", base_col)

	match mat_name:
		"mat_meadow":
			sm.set_shader_parameter("cel_threshold", -0.16)
			sm.set_shader_parameter("cel_softness", 0.25)
			sm.set_shader_parameter("shadow_depth", 0.38)
			sm.set_shader_parameter("form_wrap_strength", 0.56)
			sm.set_shader_parameter("hemi_strength", 0.58)
			sm.set_shader_parameter("velvet_sheen", 0.02)
			sm.set_shader_parameter("backlight_rim_intensity", 0.08)
			sm.set_shader_parameter("terminator_glow", 0.05)
			sm.set_shader_parameter("shade_tint", 0.28)
			sm.set_shader_parameter("painterly_dapple_strength", 0.09)
		"mat_foliage":
			sm.set_shader_parameter("cel_threshold", -0.06)
			sm.set_shader_parameter("cel_softness", 0.18)
			sm.set_shader_parameter("shadow_depth", 0.50)
			sm.set_shader_parameter("form_wrap_strength", 0.48)
			sm.set_shader_parameter("hemi_strength", 0.52)
			sm.set_shader_parameter("velvet_sheen", 0.06)
			sm.set_shader_parameter("backlight_rim_intensity", 0.24)
			sm.set_shader_parameter("terminator_glow", 0.16)
			sm.set_shader_parameter("shade_tint", 0.38)
			sm.set_shader_parameter("painterly_dapple_strength", 0.11)
		"mat_flowers":
			sm.set_shader_parameter("cel_threshold", -0.12)
			sm.set_shader_parameter("cel_softness", 0.20)
			sm.set_shader_parameter("shadow_depth", 0.36)
			sm.set_shader_parameter("form_wrap_strength", 0.46)
			sm.set_shader_parameter("hemi_strength", 0.52)
			sm.set_shader_parameter("velvet_sheen", 0.10)
			sm.set_shader_parameter("backlight_rim_intensity", 0.18)
			sm.set_shader_parameter("terminator_glow", 0.10)
			sm.set_shader_parameter("shade_tint", 0.25)
		"mat_thatch":
			sm.set_shader_parameter("cel_threshold", -0.04)
			sm.set_shader_parameter("cel_softness", 0.15)
			sm.set_shader_parameter("shadow_depth", 0.48)
			sm.set_shader_parameter("form_wrap_strength", 0.46)
			sm.set_shader_parameter("hemi_strength", 0.48)
			sm.set_shader_parameter("velvet_sheen", 0.10)
			sm.set_shader_parameter("backlight_rim_intensity", 0.22)
			sm.set_shader_parameter("terminator_glow", 0.08)
			sm.set_shader_parameter("shade_tint", 0.24)
			sm.set_shader_parameter("painterly_dapple_strength", 0.08)
		"mat_slate":
			sm.set_shader_parameter("cel_threshold", -0.02)
			sm.set_shader_parameter("cel_softness", 0.12)
			sm.set_shader_parameter("shadow_depth", 0.52)
			sm.set_shader_parameter("form_wrap_strength", 0.38)
			sm.set_shader_parameter("hemi_strength", 0.48)
			sm.set_shader_parameter("velvet_sheen", 0.20)
			sm.set_shader_parameter("backlight_rim_intensity", 0.28)
			sm.set_shader_parameter("terminator_glow", 0.0)
			sm.set_shader_parameter("shade_tint", 0.35)
			sm.set_shader_parameter("painterly_dapple_strength", 0.05)
		"mat_mirror_glass":
			sm.set_shader_parameter("cel_threshold", -0.14)
			sm.set_shader_parameter("cel_softness", 0.18)
			sm.set_shader_parameter("shadow_depth", 0.26)
			sm.set_shader_parameter("form_wrap_strength", 0.40)
			sm.set_shader_parameter("hemi_strength", 0.60)
			sm.set_shader_parameter("velvet_sheen", 0.65)
			sm.set_shader_parameter("backlight_rim_intensity", 0.42)
			sm.set_shader_parameter("terminator_glow", 0.0)
			sm.set_shader_parameter("shade_tint", 0.20)
			sm.set_shader_parameter("self_emission_color", Color(0.84, 0.93, 1.0, 1.0))
			sm.set_shader_parameter("self_emission_energy", 0.32)
		"mat_window_glass":
			sm.set_shader_parameter("cel_threshold", -0.06)
			sm.set_shader_parameter("cel_softness", 0.14)
			sm.set_shader_parameter("shadow_depth", 0.44)
			sm.set_shader_parameter("form_wrap_strength", 0.36)
			sm.set_shader_parameter("hemi_strength", 0.50)
			sm.set_shader_parameter("velvet_sheen", 0.36)
			sm.set_shader_parameter("backlight_rim_intensity", 0.20)
			sm.set_shader_parameter("terminator_glow", 0.0)
			sm.set_shader_parameter("shade_tint", 0.30)
		"mat_lantern_glass":
			sm.set_shader_parameter("cel_threshold", -0.12)
			sm.set_shader_parameter("cel_softness", 0.20)
			sm.set_shader_parameter("shadow_depth", 0.30)
			sm.set_shader_parameter("form_wrap_strength", 0.45)
			sm.set_shader_parameter("hemi_strength", 0.50)
			sm.set_shader_parameter("velvet_sheen", 0.20)
			sm.set_shader_parameter("backlight_rim_intensity", 0.16)
			sm.set_shader_parameter("terminator_glow", 0.0)
			sm.set_shader_parameter("shade_tint", 0.20)
		"mat_iron":
			sm.set_shader_parameter("cel_threshold", 0.00)
			sm.set_shader_parameter("cel_softness", 0.10)
			sm.set_shader_parameter("shadow_depth", 0.56)
			sm.set_shader_parameter("form_wrap_strength", 0.34)
			sm.set_shader_parameter("hemi_strength", 0.40)
			sm.set_shader_parameter("velvet_sheen", 0.28)
			sm.set_shader_parameter("backlight_rim_intensity", 0.24)
			sm.set_shader_parameter("terminator_glow", 0.0)
			sm.set_shader_parameter("shade_tint", 0.28)
		_:
			# Warm Cotswold stone, plaster, cobbles, timber, shingles, terracotta, rope, earth, parchment, bark
			sm.set_shader_parameter("cel_threshold", -0.04)
			sm.set_shader_parameter("cel_softness", 0.14)
			sm.set_shader_parameter("shadow_depth", 0.46)
			sm.set_shader_parameter("form_wrap_strength", 0.40)
			sm.set_shader_parameter("hemi_strength", 0.48)
			sm.set_shader_parameter("velvet_sheen", 0.05)
			sm.set_shader_parameter("backlight_rim_intensity", 0.16)
			sm.set_shader_parameter("terminator_glow", 0.0)
			sm.set_shader_parameter("shade_tint", 0.22)
			sm.set_shader_parameter("painterly_dapple_strength", 0.06 if (mat_name == "mat_stone" or mat_name == "mat_cobble" or mat_name == "mat_earth" or mat_name == "mat_plaster") else 0.04)

	return sm


func _build_warm_glow_lights(parent: Node3D, lantern_centers: Array[Vector3], window_centers: Array[Vector3]) -> void:
	for l: OmniLight3D in _glow_lights:
		if is_instance_valid(l):
			l.queue_free()
	_glow_lights.clear()
	_glow_light_base_energies = PackedFloat32Array()

	for i: int in range(lantern_centers.size()):
		var light: OmniLight3D = OmniLight3D.new()
		light.name = "LanternWarmLight_%02d" % i
		light.light_color = Color(1.0, 0.78, 0.40, 1.0)
		light.light_energy = 0.0
		light.omni_range = 10.5
		light.omni_attenuation = 1.38
		light.light_cull_mask = 1 # illuminates castle architecture & painted ground (layer 1) without blowing out mounts (layer 2)
		light.shadow_enabled = false
		light.visible = false
		parent.add_child(light)
		light.global_position = lantern_centers[i] + Vector3(0.0, 0.12, 0.22)
		_glow_lights.append(light)
		_glow_light_base_energies.append(1.35)

	# Warm hearth bounce light outside the cottage front windows & turret
	for wi: int in range(window_centers.size()):
		var wc: Vector3 = window_centers[wi]
		var win_light: OmniLight3D = OmniLight3D.new()
		win_light.name = "WindowWarmLight_%02d" % wi
		win_light.light_color = Color(1.0, 0.74, 0.36, 1.0)
		win_light.light_energy = 0.0
		win_light.omni_range = 11.5
		win_light.omni_attenuation = 1.42
		win_light.light_cull_mask = 1
		win_light.shadow_enabled = false
		win_light.visible = false
		parent.add_child(win_light)
		win_light.global_position = wc + Vector3(0.0, 0.0, 1.20)
		_glow_lights.append(win_light)
		_glow_light_base_energies.append(1.05)


func set_place_hover_weight(place_id: String, weight: float) -> void:
	if not _place_mats.has(place_id):
		return
	var w: float = clampf(weight, 0.0, 1.25)
	var mats: Array[ShaderMaterial] = _place_mats[place_id] as Array[ShaderMaterial]
	for sm: ShaderMaterial in mats:
		if sm != null and is_instance_valid(sm):
			sm.set_shader_parameter("hover_highlight", w)


func get_window_glow_energy() -> float:
	if _window_mats.is_empty():
		return 0.0
	return float(_window_mats[0].get_shader_parameter("self_emission_energy"))


func get_lantern_glow_energy() -> float:
	if _lantern_mats.is_empty():
		return 0.0
	return float(_lantern_mats[0].get_shader_parameter("self_emission_energy"))


func get_active_glow_light_count() -> int:
	var n: int = 0
	for l: OmniLight3D in _glow_lights:
		if is_instance_valid(l) and l.visible and l.light_energy > 0.05:
			n += 1
	return n


func apply_lighting_preset(
	preset_id: String,
	world_env: WorldEnvironment,
	key_light: DirectionalLight3D,
	mounts: Array[Node3D],
	host_node: Node3D,
	farm_animals: Array[FarmAnimal] = []
) -> Dictionary:
	var idx: int = RoyalStageBackdrop.find_preset_index(preset_id)
	var p: Dictionary = RoyalStageBackdrop.get_preset_by_index(idx)
	active_preset_id = String(p["id"])
	active_is_twilight = bool(p.get("is_twilight_cinema", false))

	var pid: String = active_preset_id.to_lower()
	var is_sunset: bool = pid.contains("sunset")
	var is_moonlit: bool = pid.contains("moon")
	var is_golden: bool = pid.contains("golden")
	var is_atelier: bool = pid.contains("atelier")
	var is_rose: bool = pid.contains("rose") or pid.contains("sakura")
	var is_night_like: bool = is_moonlit or active_is_twilight

	var sun_col: Color = p["sun"] as Color
	var shadow_col: Color = p["shadow"] as Color
	var rim_col: Color = p["rim_col"] as Color
	var amb_col: Color = p["amb"] as Color
	var sky_top: Color = p["sky_top"] as Color
	var sky_hor: Color = p["sky_hor"] as Color
	var floor_tint: Color = p["floor_tint"] as Color
	var yaw_f: float = float(p["yaw"])
	var pitch_f: float = maxf(21.0, float(p["pitch"]))
	var key_e: float = float(p["key_e"])

	# For crisp summer daylight (Meadowbrook / Celestial), use a warm storybook sun elevation from front-left
	if pid == "meadowbrook_pavilion":
		pitch_f = 38.0
		yaw_f = -42.0
		key_e = 1.04
	elif is_sunset:
		# Lower golden-hour sun carving long cool-blue shadows across courtyard, hills & cottage!
		pitch_f = 16.5
		yaw_f = -58.0
		key_e = 1.08
	elif is_moonlit:
		# Unmistakable serene full-moon night: cool silver-blue moonlight keeping every building & path readable!
		pitch_f = 28.0
		yaw_f = -44.0
		key_e = 0.66
	elif active_is_twilight:
		pitch_f = 22.0
		key_e = 0.90

	# 1. Sun & Shadows
	if key_light != null:
		key_light.rotation_degrees = Vector3(-pitch_f, yaw_f, 0.0)
		if is_moonlit:
			key_light.light_color = Color(0.56, 0.72, 1.0, 1.0)
		elif is_sunset:
			key_light.light_color = Color(1.0, 0.78, 0.50, 1.0)
		elif active_is_twilight:
			key_light.light_color = Color(1.0, 0.80, 0.58, 1.0)
		elif is_golden:
			key_light.light_color = Color(1.0, 0.89, 0.66, 1.0)
		else:
			key_light.light_color = sun_col.lerp(Color(1.0, 0.98, 0.92, 1.0), 0.55)
		key_light.light_energy = key_e
		var gm: Node = host_node.get_node_or_null("/root/GraphicsManager") if host_node != null else null
		key_light.shadow_enabled = bool(gm.call("are_directional_shadows_enabled")) if (gm != null and gm.has_method("are_directional_shadows_enabled")) else true
		key_light.shadow_blur = 1.15 if is_night_like else (1.05 if is_sunset else 0.88)

	var to_sun_dir: Vector3 = key_light.global_transform.basis.z.normalized() if key_light != null else Vector3(0.45, 0.56, 0.69)
	var light_fwd: Vector3 = -to_sun_dir

	# 2. Sky Gradient & 3D Painted Cumulus Clouds (matching Proving Grounds & all 9 RoyalStageBackdrop moods!)
	var crown_c: Color
	var warm_c: Color
	var mid_c: Color
	var shd_c: Color
	var rim_cloud_c: Color
	var mood_grade: float = 0.0
	var underlight: float = 0.0
	var night_f: float = 0.0
	var eff_top: Color = sky_top
	var eff_mid: Color = sky_top.lerp(sky_hor, 0.52)
	var eff_hor: Color = sky_hor

	if is_moonlit:
		# Deep midnight-cobalt night sky + luminous silver-rimmed moonlit clouds!
		crown_c = Color(0.50, 0.62, 0.88, 1.0)
		warm_c = Color(0.30, 0.42, 0.68, 1.0)
		mid_c = Color(0.15, 0.24, 0.48, 1.0)
		shd_c = Color(0.06, 0.11, 0.28, 1.0)
		rim_cloud_c = Color(0.84, 0.96, 1.24, 1.0)
		mood_grade = 0.96
		underlight = 0.08
		night_f = 1.0
		eff_top = Color(0.012, 0.028, 0.11, 1.0)
		eff_mid = Color(0.032, 0.075, 0.22, 1.0)
		eff_hor = Color(0.095, 0.175, 0.38, 1.0)
	elif active_is_twilight:
		crown_c = Color(1.38, 0.98, 0.70, 1.0)
		warm_c = Color(1.04, 0.68, 0.72, 1.0)
		mid_c = Color(0.50, 0.42, 0.74, 1.0)
		shd_c = Color(0.22, 0.24, 0.54, 1.0)
		rim_cloud_c = Color(1.48, 1.08, 0.64, 1.0)
		mood_grade = 0.90
		underlight = 0.38
		night_f = 0.55
		eff_top = Color(0.05, 0.09, 0.30, 1.0)
		eff_mid = Color(0.20, 0.22, 0.52, 1.0)
		eff_hor = Color(0.80, 0.44, 0.40, 1.0)
	elif is_sunset:
		# Classic Shinkai Sunset: deep twilight cerulean-blue upper sky (visible within dir.y=0.06..0.15!)
		# meeting warm apricot-gold horizon, with golden sunlit cloud crowns & cool periwinkle-blue undersides!
		crown_c = Color(1.48, 1.18, 0.80, 1.0)
		warm_c = Color(1.22, 0.86, 0.62, 1.0)
		mid_c = Color(0.42, 0.50, 0.80, 1.0)
		shd_c = Color(0.22, 0.32, 0.68, 1.0)
		rim_cloud_c = Color(1.58, 1.22, 0.68, 1.0)
		mood_grade = 0.72
		underlight = 0.24
		night_f = 0.06
		eff_top = Color(0.05, 0.16, 0.54, 1.0)
		eff_mid = Color(0.14, 0.30, 0.68, 1.0)
		eff_hor = Color(1.00, 0.60, 0.34, 1.0)
	elif is_atelier:
		crown_c = Color(1.24, 1.06, 0.96, 1.0)
		warm_c = Color(0.96, 0.80, 0.84, 1.0)
		mid_c = Color(0.58, 0.42, 0.58, 1.0)
		shd_c = Color(0.34, 0.22, 0.40, 1.0)
		rim_cloud_c = Color(1.36, 1.12, 0.92, 1.0)
		mood_grade = 0.78
		underlight = 0.22
	elif is_golden:
		crown_c = Color(1.44, 1.36, 1.08, 1.0)
		warm_c = Color(1.20, 1.10, 0.86, 1.0)
		mid_c = Color(0.76, 0.80, 0.84, 1.0)
		shd_c = Color(0.46, 0.58, 0.78, 1.0)
		rim_cloud_c = Color(1.52, 1.34, 0.86, 1.0)
		mood_grade = 0.46
		underlight = 0.24
		eff_top = Color(0.12, 0.38, 0.80, 1.0)
		eff_mid = Color(0.32, 0.62, 0.88, 1.0)
		eff_hor = Color(0.98, 0.84, 0.54, 1.0)
	elif is_rose:
		crown_c = Color(1.38, 1.34, 1.34, 1.0)
		warm_c = Color(1.14, 1.08, 1.16, 1.0)
		mid_c = Color(0.78, 0.80, 0.94, 1.0)
		shd_c = Color(0.54, 0.62, 0.84, 1.0)
		rim_cloud_c = Color(1.44, 1.32, 1.26, 1.0)
		mood_grade = 0.32
		eff_top = Color(0.18, 0.50, 0.90, 1.0)
		eff_mid = Color(0.44, 0.70, 0.94, 1.0)
		eff_hor = Color(0.98, 0.86, 0.84, 1.0)
	else:
		# Royal Proving Grounds painted anime daylight sky with vibrant sunlit cerulean upper sky!
		crown_c = Color(1.44, 1.43, 1.38, 1.0)
		warm_c = Color(1.16, 1.22, 1.28, 1.0)
		mid_c = Color(0.74, 0.86, 0.98, 1.0)
		shd_c = Color(0.48, 0.66, 0.88, 1.0)
		rim_cloud_c = Color(1.52, 1.48, 1.36, 1.0)
		mood_grade = 0.18
		eff_top = Color(0.06, 0.34, 0.84, 1.0)
		eff_mid = Color(0.14, 0.52, 0.92, 1.0)
		eff_hor = Color(0.62, 0.84, 0.98, 1.0)

	if _sky_material != null:
		_sky_material.set_shader_parameter("is_twilight_sky", active_is_twilight)
		_sky_material.set_shader_parameter("sky_zenith", eff_top)
		_sky_material.set_shader_parameter("sky_mid", eff_mid)
		_sky_material.set_shader_parameter("sky_horizon", eff_hor)
		_sky_material.set_shader_parameter("cloud_lit", crown_c)
		_sky_material.set_shader_parameter("cloud_shadow", shd_c.lerp(mid_c, 0.35))
		_sky_material.set_shader_parameter("mood_grade_strength", mood_grade)
		_sky_material.set_shader_parameter("sun_direction", to_sun_dir)

	if _cloud_material != null:
		_cloud_material.set_shader_parameter("sun_dir_ws", to_sun_dir)
		_cloud_material.set_shader_parameter("crown_peak_color", crown_c)
		_cloud_material.set_shader_parameter("warm_lit_color", warm_c)
		_cloud_material.set_shader_parameter("mid_pocket_color", mid_c)
		_cloud_material.set_shader_parameter("shadow_base_color", shd_c)
		_cloud_material.set_shader_parameter("rim_silver_color", rim_cloud_c)
		_cloud_material.set_shader_parameter("horizon_haze_color", eff_hor)
		_cloud_material.set_shader_parameter("silver_lining_strength", 1.25 if (is_sunset or active_is_twilight) else 0.95)
		_cloud_material.set_shader_parameter("sunset_underlight", underlight)
		_cloud_material.set_shader_parameter("night_mode_factor", night_f)
		_cloud_material.set_shader_parameter("painted", 1.0 - mood_grade)

	# 3. WorldEnvironment: Ambient, Crisp Atmospheric Depth Fog, Exposure & Bloom
	if world_env != null and world_env.environment != null:
		var env: Environment = world_env.environment
		env.ambient_light_color = amb_col.lerp(eff_top, 0.28)
		env.ambient_light_energy = 0.18 if is_moonlit else (0.20 if active_is_twilight else clampf(float(p["amb_e"]) * 2.6, 0.20, 0.30))
		# Stay aligned to film_curve.gdshaderinc (0.98) by day and crisp readable moonlight (0.90) at night!
		env.tonemap_exposure = 0.90 if is_moonlit else (0.95 if active_is_twilight else 0.98)

		var fog_tint: Color = eff_hor.lerp(Color(0.76, 0.88, 0.99, 1.0), 0.35)
		if pid == "meadowbrook_pavilion" or pid == "celestial_eyrie":
			fog_tint = Color(0.68, 0.86, 0.99, 1.0)
		elif is_sunset:
			# Cool violet-blue sunset mist instead of uniform orange wash!
			fog_tint = Color(0.56, 0.56, 0.78, 1.0)
		elif is_moonlit:
			fog_tint = Color(0.11, 0.19, 0.42, 1.0)
		elif active_is_twilight:
			fog_tint = Color(0.38, 0.32, 0.56, 1.0)
		elif is_golden:
			fog_tint = Color(0.92, 0.84, 0.62, 1.0)

		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_depth_begin = 92.0 if (is_sunset or is_night_like) else 118.0
		env.fog_depth_end = 335.0 if (is_sunset or is_night_like) else 370.0
		env.fog_depth_curve = 1.15
		env.fog_density = 0.34 if is_night_like else (0.26 if is_sunset else 0.20)
		env.fog_light_color = fog_tint
		env.fog_light_energy = 0.76 if is_moonlit else 1.00
		env.fog_sun_scatter = 0.14 if is_moonlit else (0.34 if is_sunset else 0.24)
		env.fog_aerial_perspective = 0.28 if is_moonlit else 0.36
		env.fog_sky_affect = 0.0

		var gm2: Node = host_node.get_node_or_null("/root/GraphicsManager") if host_node != null else null
		if gm2 != null and gm2.has_method("apply_bloom_to_environment"):
			var b_val: float = float(p["bloom"]) + (0.28 if (is_sunset or is_night_like) else 0.0)
			gm2.call("apply_bloom_to_environment", env, b_val)
		if not is_night_like and not is_sunset:
			env.glow_hdr_threshold = lerpf(env.glow_hdr_threshold, 3.2, 1.0 - mood_grade)

	# 4. Sync All Cottage anime_toon_uber Materials (preserving colours & vertex colours!)
	var base_sh_depth: float = 0.52 if is_moonlit else (0.68 if active_is_twilight else (0.60 if is_sunset else 0.46))
	var pastel_shd: Color = shadow_col
	if is_moonlit:
		pastel_shd = Color(0.32, 0.44, 0.78, 1.0)
	elif is_sunset:
		# Crisp cool slate-blue shadows contrasting against warm golden sunset light!
		pastel_shd = Color(0.28, 0.40, 0.84, 1.0)
	elif not is_night_like:
		pastel_shd = shadow_col.lerp(Color(0.66, 0.78, 0.92, 1.0), 0.34)

	var hemi_sky: Color = eff_top.lerp(Color.WHITE, 0.24 if is_night_like else 0.30)
	var hemi_gnd: Color = floor_tint.lerp(Color(0.38, 0.46, 0.32, 1.0), 0.35)
	if is_moonlit:
		hemi_sky = Color(0.22, 0.34, 0.68, 1.0)
		hemi_gnd = Color(0.13, 0.20, 0.40, 1.0)
	elif is_sunset:
		hemi_sky = Color(0.36, 0.50, 0.88, 1.0)
		hemi_gnd = Color(0.32, 0.38, 0.62, 1.0)

	# Window & lantern glow strengths: OFF in bright daylight, cozy warm amber in sunset, golden, atelier, twilight & moonlit!
	var window_glow: float = 0.0
	var lantern_glow: float = 0.0
	var omni_mult: float = 0.0
	if is_moonlit:
		window_glow = 3.85
		lantern_glow = 5.00
		omni_mult = 2.65
	elif active_is_twilight:
		window_glow = 2.85
		lantern_glow = 3.90
		omni_mult = 1.90
	elif is_sunset:
		window_glow = 2.40
		lantern_glow = 3.40
		omni_mult = 1.55
	elif is_atelier:
		window_glow = 1.75
		lantern_glow = 2.50
		omni_mult = 1.15
	elif is_golden:
		window_glow = 0.95
		lantern_glow = 1.65
		omni_mult = 0.55

	var warm_win_col: Color = Color(1.0, 0.78, 0.36, 1.0)
	var warm_lan_col: Color = Color(1.0, 0.86, 0.46, 1.0)

	for sm: ShaderMaterial in _all_toon_mats:
		if sm == null or not is_instance_valid(sm):
			continue
		var mname: String = String(sm.get_meta("mat_name", ""))
		var orig_c: Color = sm.get_meta("orig_col", Color.WHITE) as Color

		var tint_c: Color = orig_c
		# Soft watercolor storybook harmonization: tame overly hot shingle/thatch saturation to match concept.jpg
		if mname == "mat_shingles":
			tint_c = orig_c.lerp(Color(0.68, 0.52, 0.40, 1.0), 0.34)
		elif mname == "mat_thatch":
			tint_c = orig_c.lerp(Color(0.88, 0.80, 0.55, 1.0), 0.32)
		elif mname == "mat_timber":
			tint_c = orig_c.lerp(Color(0.58, 0.47, 0.37, 1.0), 0.24)
		elif mname == "mat_foliage":
			tint_c = Color(0.92, 0.97, 0.90, 1.0)
		elif mname == "mat_mirror_glass":
			tint_c = orig_c.lerp(Color(0.72, 0.86, 0.96, 1.0), 0.38)

		if is_moonlit and mname != "mat_window_glass" and mname != "mat_lantern_glass":
			# Unmistakable cool moonlit blue wash while keeping walls, cobbles, thatch, stables & earth plots readable!
			if mname == "mat_mirror_glass":
				tint_c = Color(tint_c.r * 0.30, tint_c.g * 0.42, tint_c.b * 0.70, tint_c.a)
			elif mname == "mat_earth" or mname == "mat_shingles" or mname == "mat_timber":
				tint_c = Color(tint_c.r * 0.68, tint_c.g * 0.74, tint_c.b * 0.96, tint_c.a)
			else:
				tint_c = Color(tint_c.r * 0.58, tint_c.g * 0.68, tint_c.b * 0.94, tint_c.a)
		elif active_is_twilight and mname != "mat_window_glass" and mname != "mat_lantern_glass":
			tint_c = Color(tint_c.r * 0.82, tint_c.g * 0.78, tint_c.b * 0.94, tint_c.a)
		elif is_sunset and mname != "mat_window_glass" and mname != "mat_lantern_glass":
			# Keep blue channel intact so sunset shadows & sky bounce read genuinely blue-violet!
			tint_c = Color(minf(1.06, tint_c.r * 1.02), tint_c.g * 0.98, tint_c.b * 0.99, tint_c.a)

		if mname == "mat_window_glass" and window_glow > 0.05:
			tint_c = orig_c.lerp(warm_win_col, clampf(window_glow / 2.2, 0.35, 0.92))
		elif mname == "mat_lantern_glass" and lantern_glow > 0.05:
			tint_c = orig_c.lerp(warm_lan_col, clampf(lantern_glow / 2.0, 0.45, 0.96))

		sm.set_shader_parameter("base_tint", tint_c)
		sm.set_shader_parameter("shadow_color", pastel_shd)
		sm.set_shader_parameter("shadow_depth", base_sh_depth)
		sm.set_shader_parameter("rim_color", rim_col)
		sm.set_shader_parameter("backlight_rim_color", rim_col)
		sm.set_shader_parameter("hemi_sky_color", hemi_sky)
		sm.set_shader_parameter("hemi_ground_color", hemi_gnd)
		sm.set_shader_parameter("theatrical_twilight_mode", active_is_twilight)

		if mname == "mat_window_glass":
			sm.set_shader_parameter("self_emission_color", warm_win_col)
			sm.set_shader_parameter("self_emission_energy", window_glow)
		elif mname == "mat_lantern_glass":
			sm.set_shader_parameter("self_emission_color", warm_lan_col)
			sm.set_shader_parameter("self_emission_energy", lantern_glow)
		elif mname == "mat_mirror_glass":
			sm.set_shader_parameter("self_emission_color", eff_hor.lerp(Color.WHITE, 0.22))
			sm.set_shader_parameter("self_emission_energy", 0.14 if is_moonlit else (0.05 if active_is_twilight else 0.18))

	# 5. Warm Lantern & Cottage Window OmniLight3Ds (OFF in bright daylight, glowing warmly at sunset & night)
	for li: int in range(_glow_lights.size()):
		var ol: OmniLight3D = _glow_lights[li]
		if not is_instance_valid(ol):
			continue
		var e: float = _glow_light_base_energies[li] * omni_mult
		ol.light_energy = e
		ol.visible = (e > 0.05)

	# 6. Sync Painted Countryside Landscape (terrain, trees, bushes, flowers, grass, wheat, mountains)
	if _painted_landscape != null and is_instance_valid(_painted_landscape):
		_painted_landscape.apply_lighting_mood(active_preset_id, _sky_material, _cloud_material, light_fwd, mood_grade)

	# 7. Sync Fireflies (magical warm pulsing fireflies at Night & Twilight, subtle few at Sunset!)
	if _firefly_material != null and _firefly_mmi != null:
		var ff_e: float = 0.0
		if is_moonlit:
			ff_e = 1.95
		elif active_is_twilight:
			ff_e = 0.78
		elif is_sunset:
			ff_e = 0.24
		_firefly_material.set_shader_parameter("firefly_intensity", ff_e)
		_firefly_mmi.visible = (ff_e > 0.02)

	# 8. Sync Spawned Mounts with Exact Preset Atmosphere
	var mount_rim: float = float(p["rim"]) * (0.34 if is_moonlit else (0.66 if active_is_twilight else 0.82))
	var mount_rim_col: Color = Color(0.56, 0.74, 1.0, 1.0) if is_moonlit else rim_col
	for m: Node3D in mounts:
		if m == null or not is_instance_valid(m):
			continue
		if m.has_method("apply_atmosphere_params"):
			m.call(
				"apply_atmosphere_params",
				mount_rim,
				mount_rim_col,
				float(p["shade"]) * (0.98 if is_moonlit else 1.0),
				pastel_shd,
				0.0,
				0.0,
				active_is_twilight,
				hemi_sky,
				hemi_gnd
			)
		if m.has_method("set_sun_direction"):
			m.call("set_sun_direction", light_fwd)

	# 8b. Sync Farm Animals with Exact Preset Atmosphere & Night Readability
	var animal_rim: float = float(p["rim"]) * (0.65 if is_moonlit else (0.72 if active_is_twilight else 0.78))
	for fa: FarmAnimal in farm_animals:
		if fa != null and is_instance_valid(fa):
			fa.apply_castle_lighting(
				active_preset_id,
				pastel_shd,
				base_sh_depth,
				rim_col,
				animal_rim,
				hemi_sky,
				hemi_gnd,
				active_is_twilight
			)

	# 9. Sync Floating Storybook Particles (Blossom Petals / Golden Pollen Motes)
	if _particles != null and _particle_mat != null:
		var use_petal: bool = String(p.get("part_shape", "orb")) == "petal"
		var rise: bool = bool(p.get("part_rise", false))
		_particle_mat.albedo_texture = _petal_tex if use_petal else _orb_tex
		_particle_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX if use_petal else BaseMaterial3D.BLEND_MODE_ADD
		_particle_mat.albedo_color = p.get("part_col", Color(1.0, 0.95, 0.80, 0.75)) as Color
		_particles.direction = Vector3(0.15, 0.35, 0.05) if rise else Vector3(0.35, -0.18, 0.10)
		_particles.gravity = Vector3(0.0, 0.025, 0.0) if rise else Vector3(0.0, -0.025, 0.0)

	return p


func _build_painted_sky_clouds(host_node: Node3D) -> void:
	if not ResourceLoader.exists(CLOUD_SHADER_PATH) or not ResourceLoader.exists(CLOUD_ATLAS_PATH):
		return
	var cloud_sh: Shader = ResourceLoader.load(CLOUD_SHADER_PATH) as Shader
	var atlas_tex: Texture2D = ResourceLoader.load(CLOUD_ATLAS_PATH) as Texture2D
	if cloud_sh == null or atlas_tex == null:
		return

	_cloud_material = ShaderMaterial.new()
	_cloud_material.shader = cloud_sh
	_cloud_material.set_shader_parameter("puff_atlas_tex", atlas_tex)
	_cloud_material.set_shader_parameter("cloud_opacity_scale", 0.94)
	_cloud_material.set_shader_parameter("wind_drift_speed", 0.14)
	_cloud_material.set_shader_parameter("soft_depth_cumulus_m", 18.0)

	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)

	# Hand-composed billowing painted cumulus cloud formations behind the rolling hills (r = 300..360 m)
	# Positioned to echo concept.jpg: soft billowing banks left & right, airy open blue sky behind the turret spire!
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20270101
	var puffs: Array[Dictionary] = []

	var bank_specs: Array[Dictionary] = [
		# Left fluffy cumulus cluster floating cleanly in the upper painted sky band above the left hill!
		{"center": Vector3(-135.0, 34.0, -325.0), "rx": 46.0, "ry": 10.5, "cnt": 10, "tiles": PackedInt32Array([0, 1, 2, 4, 5]), "dens": 0.88},
		# Mid-left soft wispy cloud floating gently above thatched roof
		{"center": Vector3(-42.0, 44.0, -345.0), "rx": 32.0, "ry": 6.5, "cnt": 5, "tiles": PackedInt32Array([4, 5, 8, 9]), "dens": 0.76},
		# Right billowing cumulus bank framing the turret spire & right hill (matching concept.jpg!)
		{"center": Vector3(118.0, 36.0, -320.0), "rx": 50.0, "ry": 12.0, "cnt": 11, "tiles": PackedInt32Array([0, 1, 2, 3, 5, 6]), "dens": 0.90},
		# Far-right soft horizon bank
		{"center": Vector3(212.0, 30.0, -275.0), "rx": 40.0, "ry": 9.5, "cnt": 7, "tiles": PackedInt32Array([4, 5, 6, 7]), "dens": 0.84},
		# Far-left soft horizon bank
		{"center": Vector3(-218.0, 30.0, -265.0), "rx": 40.0, "ry": 9.5, "cnt": 7, "tiles": PackedInt32Array([4, 5, 6, 7]), "dens": 0.84},
		# Side banks for closer place camera angles (eyrie, stables, wardrobe, mirror)
		{"center": Vector3(-305.0, 36.0, -60.0), "rx": 48.0, "ry": 11.0, "cnt": 7, "tiles": PackedInt32Array([1, 2, 5, 6]), "dens": 0.82},
		{"center": Vector3(305.0, 36.0, -50.0), "rx": 48.0, "ry": 11.0, "cnt": 7, "tiles": PackedInt32Array([0, 2, 4, 6]), "dens": 0.82},
	]

	for bs: Dictionary in bank_specs:
		var c: Vector3 = bs["center"] as Vector3
		var rx: float = float(bs["rx"])
		var ry: float = float(bs["ry"])
		var cnt: int = int(bs["cnt"])
		var tiles: PackedInt32Array = bs["tiles"] as PackedInt32Array
		var base_d: float = float(bs["dens"])
		for i: int in range(cnt):
			var u: float = (float(i) / float(maxi(1, cnt - 1))) * 2.0 - 1.0
			var dome: float = maxf(0.0, 1.0 - u * u * 0.82)
			var ox: float = u * rx + rng.randf_range(-7.0, 7.0)
			var oy: float = (dome * 0.80 - 0.10) * ry + rng.randf_range(-2.5, 3.5)
			var oz: float = rng.randf_range(-14.0, 14.0)
			var w_rad: float = lerpf(16.0, 28.0, dome) * rng.randf_range(0.84, 1.12)
			var h_rad: float = w_rad * rng.randf_range(0.70, 0.92)
			var tile_id: int = tiles[rng.randi_range(0, tiles.size() - 1)]
			var packed_g: float = (float(tile_id) + rng.randf_range(0.06, 0.94)) / 16.0
			var h_norm: float = clampf(0.32 + dome * 0.62 + rng.randf_range(-0.08, 0.08), 0.15, 0.98)
			var expo: float = clampf(0.62 + dome * 0.36, 0.45, 1.0)
			var dens_code: float = clampf(base_d - absf(u) * 0.08, 0.62, 0.96)
			puffs.append({
				"pos": c + Vector3(ox, oy, oz),
				"scale": Vector3(w_rad, h_rad, w_rad),
				"custom": Color(h_norm, packed_g, expo, dens_code),
			})

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = puffs.size()
	for idx: int in range(puffs.size()):
		var pf: Dictionary = puffs[idx]
		var xf: Transform3D = Transform3D(Basis.from_scale(pf["scale"] as Vector3), pf["pos"] as Vector3)
		mm.set_instance_transform(idx, xf)
		mm.set_instance_custom_data(idx, pf["custom"] as Color)

	_cloud_mmi = MultiMeshInstance3D.new()
	_cloud_mmi.name = "CastlePaintedClouds"
	_cloud_mmi.multimesh = mm
	_cloud_mmi.material_override = _cloud_material
	_cloud_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cloud_mmi.extra_cull_margin = 200.0
	host_node.add_child(_cloud_mmi)


func _build_fireflies(host_node: Node3D) -> void:
	if not ResourceLoader.exists(FIREFLY_SHADER_PATH):
		return
	var ff_sh: Shader = ResourceLoader.load(FIREFLY_SHADER_PATH) as Shader
	if ff_sh == null:
		return

	_firefly_material = ShaderMaterial.new()
	_firefly_material.shader = ff_sh
	_firefly_material.set_shader_parameter("firefly_intensity", 0.0)

	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)

	# Hand-placed + meadow-scattered firefly clusters hovering over flowers, wall, garden & wheat field
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 90421
	var spots: Array[Vector3] = [
		# Around stone wall florals & gate
		Vector3(-5.8, 1.35, 13.8), Vector3(-4.2, 1.75, 15.6), Vector3(-9.5, 1.45, 12.2),
		Vector3(3.6, 1.55, 14.5), Vector3(6.8, 1.65, 13.0), Vector3(11.4, 1.30, 10.6),
		# Inside courtyard & cottage garden flowers
		Vector3(-2.6, 1.60, -1.2), Vector3(-4.2, 1.95, -2.0), Vector3(1.8, 1.55, 1.6),
		Vector3(-6.2, 1.45, 4.8), Vector3(5.2, 1.50, 4.2), Vector3(7.4, 1.90, -0.4),
		Vector3(-8.4, 2.35, -3.5), Vector3(4.6, 2.65, -6.2),
		# Foreground wildflowers near camera
		Vector3(-11.2, 1.15, 19.2), Vector3(-7.4, 1.05, 22.0), Vector3(-14.8, 1.25, 17.4),
		Vector3(6.4, 1.15, 19.8), Vector3(12.2, 1.30, 17.6), Vector3(15.6, 1.20, 13.8),
		# Over the vegetable patch & west paddock
		Vector3(-16.2, 1.35, 9.2), Vector3(-17.4, 1.65, 7.6), Vector3(-19.2, 1.50, -5.5),
		# Over the swaying wheat field & east pasture
		Vector3(19.2, 1.55, 5.4), Vector3(22.5, 1.60, -1.2),
		Vector3(21.0, 2.35, -14.5), Vector3(26.5, 2.85, -18.0), Vector3(31.5, 3.10, -21.5),
		Vector3(18.5, 2.15, -20.0), Vector3(29.0, 2.65, -14.0),
		# Under hero trees
		Vector3(-9.2, 3.10, -8.4), Vector3(6.0, 3.30, -8.8), Vector3(14.0, 2.50, -7.4),
		Vector3(-14.2, 2.10, -10.8),
	]

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = spots.size()
	for i: int in range(spots.size()):
		var p: Vector3 = spots[i]
		var gy: float = CastlePaintedLandscape.terrain_height_at(p.x, p.z)
		var world_p: Vector3 = Vector3(p.x, gy + p.y, p.z)
		var sz: float = rng.randf_range(0.11, 0.19)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * sz), world_p))
		mm.set_instance_custom_data(i, Color(
			rng.randf() * TAU,
			rng.randf_range(0.55, 1.15),
			rng.randf_range(0.32, 0.68),
			rng.randf()
		))

	_firefly_mmi = MultiMeshInstance3D.new()
	_firefly_mmi.name = "CastleFireflies"
	_firefly_mmi.multimesh = mm
	_firefly_mmi.material_override = _firefly_material
	_firefly_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_firefly_mmi.extra_cull_margin = 4.0
	_firefly_mmi.visible = false
	host_node.add_child(_firefly_mmi)


func _build_storybook_lut() -> ImageTexture:
	# Exact Royal Proving Grounds split-tone LUT (cool sapphire shadows + warm champagne highlights)
	var lut_img: Image = Image.create(256, 1, false, Image.FORMAT_RGB8)
	for lx: int in range(256):
		var lt: float = float(lx) / 255.0
		var l_sh: float = maxf(0.0, (1.0 - minf(1.0, lt / 0.38)) * (lt / 0.14 if lt < 0.14 else 1.0))
		var l_hi: float = maxf(0.0, (lt - 0.62) / 0.38) * (1.0 - lt) * 4.0
		var lr: float = clampf(lt - 0.014 * l_sh + 0.010 * l_hi, 0.0, 1.0)
		var lg: float = clampf(lt - 0.003 * l_sh + 0.005 * l_hi, 0.0, 1.0)
		var lb: float = clampf(lt + 0.018 * l_sh - 0.012 * l_hi, 0.0, 1.0)
		lut_img.set_pixel(lx, 0, Color(lr, lg, lb, 1.0))
	return ImageTexture.create_from_image(lut_img)


func _build_atmospheric_particles(host_node: Node3D) -> void:
	var orb_img: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y: int in range(32):
		for x: int in range(32):
			var d: float = Vector2(float(x) - 15.5, float(y) - 15.5).length() / 15.0
			orb_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, pow(clampf(1.0 - d, 0.0, 1.0), 1.9)))
	_orb_tex = ImageTexture.create_from_image(orb_img)

	var pet_img: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y: int in range(32):
		var ny: float = (float(y) - 15.5) / 13.5
		for x: int in range(32):
			var nx: float = (float(x) - 15.5) / 9.5
			var notch: float = maxf(0.0, -ny - 0.55) * 0.45
			var dist: float = sqrt(nx * nx * (1.0 + ny * 0.25) + ny * ny) + notch
			var a: float = clampf((1.0 - dist) * 4.5, 0.0, 1.0)
			pet_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_petal_tex = ImageTexture.create_from_image(pet_img)

	_particles = CPUParticles3D.new()
	_particles.name = "CastleAtmosphereMotes"
	_particles.position = Vector3(0.0, 4.5, 2.0)
	_particles.amount = 34
	_particles.lifetime = 8.5
	_particles.preprocess = 4.0
	_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_particles.emission_box_extents = Vector3(16.0, 4.0, 14.0)
	_particles.direction = Vector3(0.35, -0.18, 0.10)
	_particles.spread = 32.0
	_particles.gravity = Vector3(0.0, -0.025, 0.0)
	_particles.initial_velocity_min = 0.22
	_particles.initial_velocity_max = 0.55
	_particles.scale_amount_min = 0.70
	_particles.scale_amount_max = 1.40

	var qm: QuadMesh = QuadMesh.new()
	qm.size = Vector2(0.11, 0.11)
	_particle_mat = StandardMaterial3D.new()
	_particle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_particle_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_particle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_particle_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_particle_mat.billboard_keep_scale = true
	_particle_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_particle_mat.disable_fog = true
	_particle_mat.albedo_texture = _orb_tex
	_particle_mat.albedo_color = Color(1.0, 0.96, 0.80, 0.78)
	qm.material = _particle_mat
	_particles.mesh = qm
	host_node.add_child(_particles)
