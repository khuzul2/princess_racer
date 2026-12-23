class_name RoyalStageBackdrop
extends Node3D

const STAGES_ART_DIR: String = "res://scenes/ui/art/stages"
const FLOOR_SHADER_PATH: String = "res://shaders/anime_stage_floor.gdshader"
const WATER_SHADER_PATH: String = "res://shaders/anime_stage_water.gdshader"
const CREASE_SHADER_PATH: String = "res://shaders/anime_screen_crease.gdshader"

const QUICK_MOOD_PRESETS: Array[Dictionary] = [
	{"id": "royal_rose_garden", "pill": "Rose"},
	{"id": "meadowbrook_pavilion", "pill": "Meadow"},
	{"id": "sakura_komorebi", "pill": "Sakura"},
	{"id": "sunset_terrace", "pill": "Sunset"},
	{"id": "moonlit_pond", "pill": "Moonlit"},
	{"id": "twilight_cinema", "pill": "Twilight"},
]

const WORLD_PRESETS: Array[Dictionary] = [
	{
		"id": "royal_rose_garden",
		"label": "Royal Rose Garden",
		"short_label": "Rose Garden",
		"bg": "bg_royal_rose_garden.jpg",
		"is_water": false,
		"is_twilight_cinema": false,
		"bg_brightness": 0.68,
		"yaw": 68.0, "pitch": 28.0, "rim": 0.68, "shade": 0.92, "bloom": 0.28, "dapple": 0.38,
		"sun": Color(1.0, 0.95, 0.86, 1.0), "shadow": Color(0.76, 0.60, 0.62, 1.0),
		"rim_col": Color(1.0, 0.92, 0.82, 1.0), "amb": Color(0.96, 0.90, 0.90, 1.0),
		"amb_e": 0.09, "key_e": 0.96,
		"floor_tint": Color(0.90, 0.85, 0.78, 1.0), "accent_tint": Color(0.84, 0.72, 0.48, 1.0),
		"sky_top": Color(0.32, 0.58, 0.90, 1.0), "sky_hor": Color(0.99, 0.88, 0.82, 1.0),
		"beam": Color(1.0, 0.95, 0.84, 0.11), "beam_tilt": -28.0,
		"part_col": Color(1.0, 0.66, 0.78, 0.88), "part_shape": "petal", "part_rise": false,
	},
	{
		"id": "sakura_komorebi",
		"label": "Sakura Courtyard",
		"short_label": "Sakura Courtyard",
		"bg": "bg_sakura_courtyard.jpg",
		"is_water": false,
		"is_twilight_cinema": false,
		"bg_brightness": 0.68,
		"yaw": 74.0, "pitch": 30.0, "rim": 0.76, "shade": 0.96, "bloom": 0.36, "dapple": 0.62,
		"sun": Color(1.0, 0.94, 0.90, 1.0), "shadow": Color(0.66, 0.58, 0.76, 1.0),
		"rim_col": Color(1.0, 0.86, 0.94, 1.0), "amb": Color(0.92, 0.84, 0.98, 1.0),
		"amb_e": 0.09, "key_e": 0.98,
		"floor_tint": Color(0.88, 0.83, 0.86, 1.0), "accent_tint": Color(0.84, 0.68, 0.76, 1.0),
		"sky_top": Color(0.42, 0.56, 0.86, 1.0), "sky_hor": Color(0.99, 0.82, 0.88, 1.0),
		"beam": Color(1.0, 0.88, 0.94, 0.16), "beam_tilt": -32.0,
		"part_col": Color(1.0, 0.78, 0.88, 0.90), "part_shape": "petal", "part_rise": false,
	},
	{
		"id": "golden_forest",
		"label": "Golden Forest",
		"short_label": "Golden Forest",
		"bg": "bg_golden_forest.jpg",
		"is_water": false,
		"is_twilight_cinema": false,
		"bg_brightness": 0.68,
		"yaw": 72.0, "pitch": 26.0, "rim": 0.84, "shade": 0.94, "bloom": 0.40, "dapple": 0.68,
		"sun": Color(1.0, 0.86, 0.58, 1.0), "shadow": Color(0.68, 0.58, 0.44, 1.0),
		"rim_col": Color(1.0, 0.88, 0.50, 1.0), "amb": Color(0.82, 0.86, 0.62, 1.0),
		"amb_e": 0.08, "key_e": 1.00,
		"floor_tint": Color(0.62, 0.64, 0.50, 1.0), "accent_tint": Color(0.46, 0.54, 0.34, 1.0),
		"sky_top": Color(0.24, 0.38, 0.22, 1.0), "sky_hor": Color(0.86, 0.74, 0.40, 1.0),
		"beam": Color(1.0, 0.90, 0.54, 0.20), "beam_tilt": -30.0,
		"part_col": Color(1.0, 0.92, 0.54, 0.90), "part_shape": "orb", "part_rise": false,
	},
	{
		"id": "meadowbrook_pavilion",
		"label": "Meadowbrook Pavilion",
		"short_label": "Meadowbrook",
		"bg": "bg_meadowbrook_pavilion.jpg",
		"is_water": false,
		"is_twilight_cinema": false,
		"bg_brightness": 0.68,
		"yaw": 64.0, "pitch": 34.0, "rim": 0.60, "shade": 0.90, "bloom": 0.22, "dapple": 0.32,
		"sun": Color(1.0, 0.96, 0.84, 1.0), "shadow": Color(0.74, 0.62, 0.56, 1.0),
		"rim_col": Color(1.0, 0.95, 0.80, 1.0), "amb": Color(0.80, 0.90, 1.0, 1.0),
		"amb_e": 0.09, "key_e": 0.96,
		"floor_tint": Color(0.86, 0.80, 0.70, 1.0), "accent_tint": Color(0.78, 0.66, 0.48, 1.0),
		"sky_top": Color(0.20, 0.54, 0.92, 1.0), "sky_hor": Color(0.82, 0.92, 0.99, 1.0),
		"beam": Color(1.0, 0.96, 0.84, 0.10), "beam_tilt": -24.0,
		"part_col": Color(1.0, 0.96, 0.80, 0.82), "part_shape": "orb", "part_rise": false,
	},
	{
		"id": "sunset_terrace",
		"label": "Sunset Terrace",
		"short_label": "Sunset Terrace",
		"bg": "bg_sunset_terrace.jpg",
		"is_water": false,
		"is_twilight_cinema": false,
		"bg_brightness": 0.62,
		"yaw": -68.0, "pitch": 26.0, "rim": 0.86, "shade": 0.98, "bloom": 0.38, "dapple": 0.22,
		"sun": Color(1.0, 0.74, 0.52, 1.0), "shadow": Color(0.60, 0.46, 0.68, 1.0),
		"rim_col": Color(1.0, 0.78, 0.48, 1.0), "amb": Color(0.84, 0.58, 0.72, 1.0),
		"amb_e": 0.09, "key_e": 0.98,
		"floor_tint": Color(0.84, 0.68, 0.62, 1.0), "accent_tint": Color(0.76, 0.48, 0.46, 1.0),
		"sky_top": Color(0.32, 0.18, 0.42, 1.0), "sky_hor": Color(0.98, 0.56, 0.38, 1.0),
		"beam": Color(1.0, 0.74, 0.48, 0.15), "beam_tilt": -36.0,
		"part_col": Color(1.0, 0.76, 0.46, 0.88), "part_shape": "orb", "part_rise": true,
	},
	{
		"id": "moonlit_pond",
		"label": "Moonlit Lotus Pond",
		"short_label": "Moonlit Pond",
		"bg": "bg_moonlit_pond.jpg",
		"is_water": true,
		"is_twilight_cinema": false,
		"bg_brightness": 0.72,
		"yaw": -66.0, "pitch": 32.0, "rim": 0.84, "shade": 1.04, "bloom": 0.42, "dapple": 0.20,
		"sun": Color(0.80, 0.90, 1.0, 1.0), "shadow": Color(0.46, 0.52, 0.76, 1.0),
		"rim_col": Color(0.72, 0.92, 1.0, 1.0), "amb": Color(0.54, 0.68, 0.96, 1.0),
		"amb_e": 0.08, "key_e": 0.92,
		"floor_tint": Color(0.10, 0.20, 0.38, 1.0), "accent_tint": Color(0.46, 0.90, 1.0, 1.0),
		"sky_top": Color(0.05, 0.08, 0.20, 1.0), "sky_hor": Color(0.18, 0.28, 0.52, 1.0),
		"beam": Color(0.74, 0.90, 1.0, 0.13), "beam_tilt": 26.0,
		"part_col": Color(0.68, 0.96, 0.92, 0.92), "part_shape": "orb", "part_rise": true,
	},
	{
		"id": "royal_atelier",
		"label": "Grand Royal Atelier",
		"short_label": "Royal Atelier",
		"bg": "bg_royal_atelier.jpg",
		"is_water": false,
		"is_twilight_cinema": false,
		"bg_brightness": 0.68,
		"yaw": 62.0, "pitch": 26.0, "rim": 0.52, "shade": 0.84, "bloom": 0.22, "dapple": 0.10,
		"sun": Color(1.0, 0.95, 0.90, 1.0), "shadow": Color(0.78, 0.62, 0.68, 1.0),
		"rim_col": Color(1.0, 0.88, 0.76, 1.0), "amb": Color(0.86, 0.74, 0.86, 1.0),
		"amb_e": 0.10, "key_e": 0.94,
		"floor_tint": Color(0.76, 0.68, 0.72, 1.0), "accent_tint": Color(0.58, 0.38, 0.48, 1.0),
		"sky_top": Color(0.18, 0.10, 0.24, 1.0), "sky_hor": Color(0.48, 0.26, 0.38, 1.0),
		"beam": Color(1.0, 0.90, 0.74, 0.10), "beam_tilt": -22.0,
		"part_col": Color(1.0, 0.90, 0.68, 0.84), "part_shape": "orb", "part_rise": false,
	},
	{
		"id": "celestial_eyrie",
		"label": "Celestial Sky-Dock",
		"short_label": "Celestial Eyrie",
		"bg": "bg_celestial_eyrie.jpg",
		"is_water": false,
		"is_twilight_cinema": false,
		"bg_brightness": 0.68,
		"yaw": 66.0, "pitch": 34.0, "rim": 0.74, "shade": 0.88, "bloom": 0.36, "dapple": 0.24,
		"sun": Color(1.0, 0.97, 0.92, 1.0), "shadow": Color(0.68, 0.72, 0.88, 1.0),
		"rim_col": Color(0.94, 0.96, 1.0, 1.0), "amb": Color(0.86, 0.92, 1.0, 1.0),
		"amb_e": 0.10, "key_e": 0.98,
		"floor_tint": Color(0.92, 0.93, 0.96, 1.0), "accent_tint": Color(0.90, 0.78, 0.46, 1.0),
		"sky_top": Color(0.24, 0.50, 0.90, 1.0), "sky_hor": Color(0.94, 0.96, 1.0, 1.0),
		"beam": Color(0.96, 0.98, 1.0, 0.14), "beam_tilt": -26.0,
		"part_col": Color(0.96, 0.98, 1.0, 0.90), "part_shape": "orb", "part_rise": true,
	},
	{
		"id": "twilight_cinema",
		"label": "Twilight Cinema",
		"short_label": "Twilight",
		"bg": "bg_sunset_terrace.jpg",
		"is_water": false,
		"is_twilight_cinema": true,
		"bg_brightness": 0.48,
		"yaw": 82.0, "pitch": 26.0, "rim": 1.35, "shade": 1.24, "bloom": 0.62, "dapple": 0.0,
		"sun": Color(1.0, 0.84, 0.62, 1.0), "shadow": Color(0.32, 0.36, 0.74, 1.0),
		"rim_col": Color(1.0, 0.78, 0.44, 1.0), "amb": Color(0.36, 0.34, 0.62, 1.0),
		"amb_e": 0.06, "key_e": 1.06,
		"floor_tint": Color(0.46, 0.40, 0.56, 1.0), "accent_tint": Color(0.66, 0.46, 0.48, 1.0),
		"sky_top": Color(0.10, 0.10, 0.26, 1.0), "sky_hor": Color(0.68, 0.36, 0.36, 1.0),
		"beam": Color(1.0, 0.76, 0.44, 0.18), "beam_tilt": -34.0,
		"part_col": Color(1.0, 0.78, 0.46, 0.90), "part_shape": "orb", "part_rise": true,
	},
]

const BACKDROP_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_opaque, cull_disabled;

uniform sampler2D bg_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool has_tex = false;
uniform vec4 fallback_top : source_color = vec4(0.26, 0.46, 0.80, 1.0);
uniform vec4 fallback_hor : source_color = vec4(0.96, 0.82, 0.68, 1.0);
uniform vec2 uv_offset = vec2(0.0, 0.0);
uniform float uv_scale = 0.88;
uniform float macro_blur = 0.0;
uniform float brightness = 0.96;

void fragment() {
	vec2 uv = (UV - vec2(0.5)) * uv_scale + vec2(0.5) + uv_offset;
	uv = clamp(uv, vec2(0.002), vec2(0.998));
	vec3 col;
	if (has_tex) {
		if (macro_blur > 0.02) {
			float r = macro_blur * 0.0055;
			vec3 c0 = texture(bg_tex, uv).rgb * 0.36;
			vec3 c1 = texture(bg_tex, clamp(uv + vec2(r, 0.0), vec2(0.002), vec2(0.998))).rgb * 0.16;
			vec3 c2 = texture(bg_tex, clamp(uv - vec2(r, 0.0), vec2(0.002), vec2(0.998))).rgb * 0.16;
			vec3 c3 = texture(bg_tex, clamp(uv + vec2(0.0, r), vec2(0.002), vec2(0.998))).rgb * 0.16;
			vec3 c4 = texture(bg_tex, clamp(uv - vec2(0.0, r), vec2(0.002), vec2(0.998))).rgb * 0.16;
			col = c0 + c1 + c2 + c3 + c4;
		} else {
			col = texture(bg_tex, uv).rgb;
		}
	} else {
		float t = clamp(1.0 - uv.y, 0.0, 1.0);
		col = mix(fallback_hor.rgb, fallback_top.rgb, pow(t, 0.72));
	}
	ALBEDO = col * brightness;
}
"""

const SUN_TINT_SWATCHES: Array[Dictionary] = [
	{"name": "Ivory Daylight", "col": Color(1.0, 0.97, 0.93, 1.0)},
	{"name": "Warm Honey", "col": Color(1.0, 0.85, 0.56, 1.0)},
	{"name": "Sakura Peach", "col": Color(1.0, 0.90, 0.88, 1.0)},
	{"name": "Amber Sunset", "col": Color(1.0, 0.66, 0.44, 1.0)},
	{"name": "Silver Moon", "col": Color(0.76, 0.88, 1.0, 1.0)},
]

const SHADOW_MOOD_SWATCHES: Array[Dictionary] = [
	{"name": "Warm Peach", "col": Color(0.90, 0.74, 0.70, 1.0)},
	{"name": "Spring Lavender", "col": Color(0.78, 0.72, 0.88, 1.0)},
	{"name": "Forest Sage", "col": Color(0.74, 0.74, 0.64, 1.0)},
	{"name": "Midnight Indigo", "col": Color(0.58, 0.64, 0.84, 1.0)},
]

var active_world_id: String = "royal_rose_garden"
var active_world_index: int = 0
var active_is_twilight: bool = false

var _backdrop_mesh: MeshInstance3D = null
var _backdrop_mat: ShaderMaterial = null
var _crease_quad: MeshInstance3D = null
var _crease_mat: ShaderMaterial = null
var _floor_mesh: MeshInstance3D = null
var _floor_mat: ShaderMaterial = null
var _water_mat: ShaderMaterial = null
var _pond_props_root: Node3D = null
var _pond_bob_nodes: Array[Node3D] = []
var _pond_bob_base_y: PackedFloat32Array = PackedFloat32Array()
var _pond_bob_phases: PackedFloat32Array = PackedFloat32Array()

var _beam_root: Node3D = null
var _beam_nodes: Array[MeshInstance3D] = []
var _beam_mats: Array[StandardMaterial3D] = []
var _particles: CPUParticles3D = null
var _particle_mat: StandardMaterial3D = null
var _orb_tex: ImageTexture = null
var _petal_tex: ImageTexture = null
var _tex_cache: Dictionary = {}

var _floor_y: float = 0.0
var _floor_center_xz: Vector2 = Vector2(0.0, -0.25)
var _pedestal_0: Vector3 = Vector3(0.0, 0.55, 0.80)
var _pedestal_1: Vector3 = Vector3(-1.24, -1.25, 0.96)
var _pedestal_2: Vector3 = Vector3(1.28, -1.42, 1.02)
var _time_acc: float = 0.0


static func get_preset_count() -> int:
	return WORLD_PRESETS.size()


static func get_preset_by_index(idx: int) -> Dictionary:
	return WORLD_PRESETS[posmod(idx, WORLD_PRESETS.size())]


static func find_preset_index(world_id: String) -> int:
	var key: String = world_id.strip_edges()
	# Backward-compatible aliases from pre-S1 atmosphere presets
	if key == "golden_courtyard" or key == "sunlit_terrace":
		key = "royal_rose_garden"
	elif key == "sunset_citadel":
		key = "sunset_terrace"
	elif key == "moonlight_gala":
		key = "moonlit_pond"
	for i: int in range(WORLD_PRESETS.size()):
		if String(WORLD_PRESETS[i]["id"]) == key:
			return i
	return 0


func configure_stage(
	floor_y: float,
	floor_center_xz: Vector2,
	ped0: Vector3,
	ped1: Vector3 = Vector3.ZERO,
	ped2: Vector3 = Vector3.ZERO
) -> void:
	_floor_y = floor_y
	_floor_center_xz = floor_center_xz
	_pedestal_0 = ped0
	_pedestal_1 = ped1
	_pedestal_2 = ped2
	_ensure_built()
	_sync_floor_uniforms()
	_rebuild_pond_props()


func _ready() -> void:
	_ensure_built()


func _process(delta: float) -> void:
	_time_acc += delta
	if _pond_props_root != null and _pond_props_root.visible:
		for i: int in range(_pond_bob_nodes.size()):
			var n: Node3D = _pond_bob_nodes[i]
			var ph: float = _pond_bob_phases[i]
			n.position.y = _pond_bob_base_y[i] + sin(_time_acc * 1.45 + ph) * 0.024
			n.rotation.y = ph + sin(_time_acc * 0.55 + ph) * 0.14


func _ensure_built() -> void:
	if _backdrop_mesh != null:
		return

	# 1. Camera-locked 16:9 Painted Vista Backdrop Quad
	var bg_shader: Shader = Shader.new()
	bg_shader.code = BACKDROP_SHADER_CODE
	_backdrop_mat = ShaderMaterial.new()
	_backdrop_mat.shader = bg_shader
	_backdrop_mat.render_priority = -5

	var bg_quad: QuadMesh = QuadMesh.new()
	bg_quad.size = Vector2(1.0, 1.0)
	_backdrop_mesh = MeshInstance3D.new()
	_backdrop_mesh.name = "VistaBackdropQuad"
	_backdrop_mesh.mesh = bg_quad
	_backdrop_mesh.material_override = _backdrop_mat
	_backdrop_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_backdrop_mesh)

	# 2. Seamless Radial-Feathered 3D Floor / Moonlit Reflective Water Plane
	var floor_plane: PlaneMesh = PlaneMesh.new()
	floor_plane.size = Vector2(9.6, 9.6)
	floor_plane.subdivide_width = 24
	floor_plane.subdivide_depth = 24
	_floor_mesh = MeshInstance3D.new()
	_floor_mesh.name = "SeamlessStageFloor"
	_floor_mesh.mesh = floor_plane
	_floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_floor_mesh)

	if ResourceLoader.exists(FLOOR_SHADER_PATH):
		_floor_mat = ShaderMaterial.new()
		_floor_mat.shader = ResourceLoader.load(FLOOR_SHADER_PATH) as Shader
	if ResourceLoader.exists(WATER_SHADER_PATH):
		_water_mat = ShaderMaterial.new()
		_water_mat.shader = ResourceLoader.load(WATER_SHADER_PATH) as Shader
	if _floor_mat != null:
		_floor_mesh.material_override = _floor_mat

	# 3. Midground Komorebi Sunbeams
	_build_komorebi_beams()

	# 4. Biome-Adaptive Particles (Petals / Orbs / Fireflies)
	_build_particles()

	# 5. Moonlit Pond Floating 3D Paper Lanterns & Blooming Lotus Pads
	_pond_props_root = Node3D.new()
	_pond_props_root.name = "MoonlitPondProps"
	_pond_props_root.visible = false
	add_child(_pond_props_root)
	_rebuild_pond_props()


func _sync_floor_uniforms() -> void:
	if _floor_mesh != null:
		_floor_mesh.position = Vector3(_floor_center_xz.x, _floor_y, _floor_center_xz.y)
	for sm: ShaderMaterial in [_floor_mat, _water_mat]:
		if sm == null:
			continue
		sm.set_shader_parameter("floor_center_xz", _floor_center_xz)
		sm.set_shader_parameter("pedestal_0", _pedestal_0)
		sm.set_shader_parameter("pedestal_1", _pedestal_1)
		sm.set_shader_parameter("pedestal_2", _pedestal_2)


func _build_komorebi_beams() -> void:
	_beam_root = Node3D.new()
	_beam_root.name = "KomorebiBeams"
	add_child(_beam_root)

	var grad_img: Image = Image.create(64, 128, false, Image.FORMAT_RGBA8)
	for y: int in range(128):
		var v: float = float(y) / 127.0
		var v_fade: float = sin(v * PI) * (1.0 - v * 0.30)
		for x: int in range(64):
			var u: float = absf(float(x) / 63.0 - 0.5) * 2.0
			var h_fade: float = pow(maxf(0.0, 1.0 - u), 1.9)
			grad_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(v_fade * h_fade, 0.0, 1.0)))
	var beam_tex: ImageTexture = ImageTexture.create_from_image(grad_img)

	var specs: Array[Dictionary] = [
		{"pos": Vector3(-1.1, 2.5, -6.2), "size": Vector2(1.69, 7.02)},
		{"pos": Vector3(0.45, 2.7, -6.6), "size": Vector2(2.16, 7.56)},
		{"pos": Vector3(1.95, 2.4, -6.3), "size": Vector2(1.55, 6.75)},
	]
	for sp: Dictionary in specs:
		var qm: QuadMesh = QuadMesh.new()
		qm.size = sp["size"] as Vector2
		var bm: StandardMaterial3D = StandardMaterial3D.new()
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		bm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		bm.disable_fog = true
		bm.albedo_texture = beam_tex
		bm.albedo_color = Color(1.0, 0.94, 0.80, 0.12)
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = qm
		mi.material_override = bm
		mi.position = sp["pos"] as Vector3
		mi.rotation_degrees = Vector3(0.0, 12.0, -28.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_beam_root.add_child(mi)
		_beam_nodes.append(mi)
		_beam_mats.append(bm)


func _build_particles() -> void:
	# Soft glowing orb texture
	var orb_img: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y: int in range(32):
		for x: int in range(32):
			var d: float = Vector2(float(x) - 15.5, float(y) - 15.5).length() / 15.0
			orb_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, pow(clampf(1.0 - d, 0.0, 1.0), 1.9)))
	_orb_tex = ImageTexture.create_from_image(orb_img)

	# Stylized fluttering anime petal silhouette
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
	_particles.name = "BiomeMotes"
	_particles.position = Vector3(0.2, 2.0, -1.6)
	_particles.amount = 38
	_particles.lifetime = 7.2
	_particles.preprocess = 3.0
	_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_particles.emission_box_extents = Vector3(3.1, 1.5, 1.2)
	_particles.direction = Vector3(-0.32, -0.24, 0.08)
	_particles.spread = 30.0
	_particles.gravity = Vector3(0.0, -0.04, 0.0)
	_particles.initial_velocity_min = 0.14
	_particles.initial_velocity_max = 0.30
	_particles.scale_amount_min = 0.70
	_particles.scale_amount_max = 1.45

	var p_quad: QuadMesh = QuadMesh.new()
	p_quad.size = Vector2(0.048, 0.048)
	_particle_mat = StandardMaterial3D.new()
	_particle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_particle_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_particle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_particle_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_particle_mat.billboard_keep_scale = true
	_particle_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_particle_mat.disable_fog = true
	_particle_mat.albedo_texture = _petal_tex
	_particle_mat.albedo_color = Color(1.0, 0.72, 0.82, 0.88)
	p_quad.material = _particle_mat
	_particles.mesh = p_quad
	add_child(_particles)


func _rebuild_pond_props() -> void:
	if _pond_props_root == null:
		return
	for ch: Node in _pond_props_root.get_children():
		_pond_props_root.remove_child(ch)
		ch.queue_free()
	_pond_bob_nodes.clear()
	_pond_bob_base_y = PackedFloat32Array()
	_pond_bob_phases = PackedFloat32Array()

	var mat_pad: StandardMaterial3D = StandardMaterial3D.new()
	mat_pad.albedo_color = Color(0.08, 0.26, 0.20, 1.0)
	mat_pad.roughness = 0.62
	mat_pad.disable_fog = true

	var mat_petal_outer: StandardMaterial3D = StandardMaterial3D.new()
	mat_petal_outer.albedo_color = Color(0.98, 0.68, 0.82, 1.0)
	mat_petal_outer.emission_enabled = true
	mat_petal_outer.emission = Color(0.96, 0.56, 0.76, 1.0)
	mat_petal_outer.emission_energy_multiplier = 0.62
	mat_petal_outer.disable_fog = true

	var mat_petal_inner: StandardMaterial3D = StandardMaterial3D.new()
	mat_petal_inner.albedo_color = Color(1.0, 0.92, 0.96, 1.0)
	mat_petal_inner.emission_enabled = true
	mat_petal_inner.emission = Color(1.0, 0.86, 0.92, 1.0)
	mat_petal_inner.emission_energy_multiplier = 0.85
	mat_petal_inner.disable_fog = true

	var mat_stamen: StandardMaterial3D = StandardMaterial3D.new()
	mat_stamen.albedo_color = Color(1.0, 0.86, 0.36, 1.0)
	mat_stamen.emission_enabled = true
	mat_stamen.emission = Color(1.0, 0.78, 0.28, 1.0)
	mat_stamen.emission_energy_multiplier = 1.45
	mat_stamen.disable_fog = true

	var mat_lantern_paper: StandardMaterial3D = StandardMaterial3D.new()
	mat_lantern_paper.albedo_color = Color(1.0, 0.76, 0.38, 1.0)
	mat_lantern_paper.emission_enabled = true
	mat_lantern_paper.emission = Color(1.0, 0.62, 0.22, 1.0)
	mat_lantern_paper.emission_energy_multiplier = 1.55
	mat_lantern_paper.disable_fog = true

	var mat_lantern_core: StandardMaterial3D = StandardMaterial3D.new()
	mat_lantern_core.albedo_color = Color(1.0, 0.94, 0.74, 1.0)
	mat_lantern_core.emission_enabled = true
	mat_lantern_core.emission = Color(1.0, 0.84, 0.42, 1.0)
	mat_lantern_core.emission_energy_multiplier = 2.20
	mat_lantern_core.disable_fog = true

	var mat_wood: StandardMaterial3D = StandardMaterial3D.new()
	mat_wood.albedo_color = Color(0.18, 0.10, 0.08, 1.0)
	mat_wood.roughness = 0.72
	mat_wood.disable_fog = true

	var pad_mesh: CylinderMesh = CylinderMesh.new()
	pad_mesh.top_radius = 0.24
	pad_mesh.bottom_radius = 0.24
	pad_mesh.height = 0.012
	pad_mesh.radial_segments = 18

	var petal_mesh: SphereMesh = SphereMesh.new()
	petal_mesh.radius = 0.052
	petal_mesh.height = 0.11
	petal_mesh.radial_segments = 8
	petal_mesh.rings = 5

	var stamen_mesh: SphereMesh = SphereMesh.new()
	stamen_mesh.radius = 0.032
	stamen_mesh.height = 0.045
	stamen_mesh.radial_segments = 8
	stamen_mesh.rings = 4

	var raft_mesh: BoxMesh = BoxMesh.new()
	raft_mesh.size = Vector3(0.24, 0.022, 0.24)

	var lantern_body_mesh: BoxMesh = BoxMesh.new()
	lantern_body_mesh.size = Vector3(0.145, 0.185, 0.145)

	var lantern_core_mesh: SphereMesh = SphereMesh.new()
	lantern_core_mesh.radius = 0.055
	lantern_core_mesh.height = 0.09
	lantern_core_mesh.radial_segments = 8
	lantern_core_mesh.rings = 4

	var trim_collar_mesh: BoxMesh = BoxMesh.new()
	trim_collar_mesh.size = Vector3(0.175, 0.018, 0.175)

	var post_mesh: BoxMesh = BoxMesh.new()
	post_mesh.size = Vector3(0.016, 0.20, 0.016)

	var cx: float = _floor_center_xz.x
	var cz: float = _floor_center_xz.y
	var prop_specs: Array[Dictionary] = [
		{"pos": Vector3(cx - 1.65, _floor_y + 0.018, cz + 0.75), "lantern": true, "phase": 0.4},
		{"pos": Vector3(cx + 1.55, _floor_y + 0.018, cz + 0.60), "lantern": true, "phase": 1.9},
		{"pos": Vector3(cx - 0.72, _floor_y + 0.018, cz - 2.05), "lantern": true, "phase": 3.2},
		{"pos": Vector3(cx + 1.95, _floor_y + 0.018, cz - 0.55), "lantern": false, "phase": 4.5},
		{"pos": Vector3(cx - 2.10, _floor_y + 0.018, cz - 0.45), "lantern": false, "phase": 5.4},
		{"pos": Vector3(cx + 0.75, _floor_y + 0.018, cz - 2.15), "lantern": false, "phase": 2.6},
	]
	for sp: Dictionary in prop_specs:
		var holder: Node3D = Node3D.new()
		var p: Vector3 = sp["pos"] as Vector3
		holder.position = p
		_pond_props_root.add_child(holder)

		if bool(sp["lantern"]):
			var raft: MeshInstance3D = MeshInstance3D.new()
			raft.mesh = raft_mesh
			raft.material_override = mat_wood
			holder.add_child(raft)

			var lantern: MeshInstance3D = MeshInstance3D.new()
			lantern.mesh = lantern_body_mesh
			lantern.material_override = mat_lantern_paper
			lantern.position = Vector3(0.0, 0.105, 0.0)
			holder.add_child(lantern)

			var flame: MeshInstance3D = MeshInstance3D.new()
			flame.mesh = lantern_core_mesh
			flame.material_override = mat_lantern_core
			flame.position = Vector3(0.0, 0.085, 0.0)
			holder.add_child(flame)

			var top_rim: MeshInstance3D = MeshInstance3D.new()
			top_rim.mesh = trim_collar_mesh
			top_rim.material_override = mat_wood
			top_rim.position = Vector3(0.0, 0.20, 0.0)
			holder.add_child(top_rim)

			for corner: Vector2 in [Vector2(-0.075, -0.075), Vector2(0.075, -0.075), Vector2(-0.075, 0.075), Vector2(0.075, 0.075)]:
				var post: MeshInstance3D = MeshInstance3D.new()
				post.mesh = post_mesh
				post.material_override = mat_wood
				post.position = Vector3(corner.x, 0.105, corner.y)
				holder.add_child(post)
		else:
			var pad: MeshInstance3D = MeshInstance3D.new()
			pad.mesh = pad_mesh
			pad.material_override = mat_pad
			holder.add_child(pad)

			# Multi-layered blooming lotus crown (6 outer soft-pink petals + 4 inner ivory petals + golden heart)
			for k: int in range(6):
				var ang: float = float(k) * (TAU / 6.0)
				var pet: MeshInstance3D = MeshInstance3D.new()
				pet.mesh = petal_mesh
				pet.material_override = mat_petal_outer
				pet.position = Vector3(cos(ang) * 0.068, 0.036, sin(ang) * 0.068)
				pet.rotation = Vector3(0.58 * sin(ang), -ang, -0.58 * cos(ang))
				pet.scale = Vector3(0.85, 1.0, 0.55)
				holder.add_child(pet)

			for k2: int in range(4):
				var ang2: float = float(k2) * (TAU / 4.0) + 0.4
				var pet2: MeshInstance3D = MeshInstance3D.new()
				pet2.mesh = petal_mesh
				pet2.material_override = mat_petal_inner
				pet2.position = Vector3(cos(ang2) * 0.038, 0.052, sin(ang2) * 0.038)
				pet2.rotation = Vector3(0.28 * sin(ang2), -ang2, -0.28 * cos(ang2))
				pet2.scale = Vector3(0.68, 0.85, 0.48)
				holder.add_child(pet2)

			var heart: MeshInstance3D = MeshInstance3D.new()
			heart.mesh = stamen_mesh
			heart.material_override = mat_stamen
			heart.position = Vector3(0.0, 0.048, 0.0)
			holder.add_child(heart)

		_pond_bob_nodes.append(holder)
		_pond_bob_base_y.append(p.y)
		_pond_bob_phases.append(float(sp["phase"]))


func _load_bg_texture(fname: String) -> Texture2D:
	if _tex_cache.has(fname):
		return _tex_cache[fname] as Texture2D
	var path: String = STAGES_ART_DIR.path_join(fname)
	var tex: Texture2D = ResourceLoader.load(path) as Texture2D if ResourceLoader.exists(path) else null
	_tex_cache[fname] = tex
	return tex


func attach_screen_crease_pass(cam: Camera3D) -> void:
	if cam == null:
		return
	if _crease_quad != null and is_instance_valid(_crease_quad):
		if _crease_quad.get_parent() != cam:
			_crease_quad.reparent(cam)
		return
	if not ResourceLoader.exists(CREASE_SHADER_PATH):
		return
	var crease_sh: Shader = ResourceLoader.load(CREASE_SHADER_PATH) as Shader
	if crease_sh == null:
		return
	_crease_mat = ShaderMaterial.new()
	_crease_mat.shader = crease_sh
	_crease_mat.set_shader_parameter("line_opacity", 0.78 if active_is_twilight else 0.55)
	_crease_mat.set_shader_parameter("min_world_y", _floor_y + 0.035)
	_crease_mat.set_shader_parameter("max_subject_depth", 7.2)
	_crease_mat.set_shader_parameter("exclude_sphere_ws", Vector3(0.0, -99.0, 0.0))
	_crease_mat.set_shader_parameter("exclude_radius", 0.0)

	var qm: QuadMesh = QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	_crease_quad = MeshInstance3D.new()
	_crease_quad.name = "AnimeScreenCreaseQuad"
	_crease_quad.mesh = qm
	_crease_quad.material_override = _crease_mat
	_crease_quad.extra_cull_margin = 16384.0
	_crease_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cam.add_child(_crease_quad)


func apply_world(world_id: String, world_env: WorldEnvironment, key_light: DirectionalLight3D, rim_light: OmniLight3D, subject: Node3D = null) -> Dictionary:
	_ensure_built()
	var idx: int = find_preset_index(world_id)
	active_world_index = idx
	var p: Dictionary = WORLD_PRESETS[idx]
	active_world_id = String(p["id"])
	active_is_twilight = bool(p.get("is_twilight_cinema", false))

	# 1. Backdrop Texture / Fallback Sky Gradient
	var bg_tex: Texture2D = _load_bg_texture(String(p["bg"]))
	var bg_bright: float = float(p.get("bg_brightness", 0.72 if bool(p["is_water"]) else 0.68))
	if _backdrop_mat != null:
		_backdrop_mat.set_shader_parameter("has_tex", bg_tex != null)
		if bg_tex != null:
			_backdrop_mat.set_shader_parameter("bg_tex", bg_tex)
		_backdrop_mat.set_shader_parameter("fallback_top", p["sky_top"] as Color)
		_backdrop_mat.set_shader_parameter("fallback_hor", p["sky_hor"] as Color)
		_backdrop_mat.set_shader_parameter("brightness", bg_bright)

	# 2. 3D Floor Shader vs Real-Time Moonlit Water Shader + Floating Pond Props
	var is_water: bool = bool(p["is_water"])
	if _floor_mesh != null:
		if is_water and _water_mat != null:
			_floor_mesh.material_override = _water_mat
		elif _floor_mat != null:
			_floor_mat.set_shader_parameter("floor_tint", p["floor_tint"] as Color)
			_floor_mat.set_shader_parameter("accent_tint", p["accent_tint"] as Color)
			_floor_mesh.material_override = _floor_mat
	if _pond_props_root != null:
		_pond_props_root.visible = is_water

	# 3. Komorebi Sunbeams & Biome Particles
	var beam_col: Color = p["beam"] as Color
	var beam_tilt: float = float(p["beam_tilt"])
	for i: int in range(_beam_mats.size()):
		_beam_mats[i].albedo_color = beam_col
		_beam_nodes[i].rotation_degrees.z = beam_tilt

	if _particles != null and _particle_mat != null:
		var use_petal: bool = String(p["part_shape"]) == "petal"
		var rise: bool = bool(p["part_rise"])
		_particle_mat.albedo_texture = _petal_tex if use_petal else _orb_tex
		_particle_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX if use_petal else BaseMaterial3D.BLEND_MODE_ADD
		_particle_mat.albedo_color = p["part_col"] as Color
		_particles.direction = Vector3(0.08, 0.36, 0.04) if rise else Vector3(-0.32, -0.24, 0.08)
		_particles.gravity = Vector3(0.0, 0.03, 0.0) if rise else Vector3(0.0, -0.04, 0.0)

	# 4. WorldEnvironment, KeyLight (Crisp Soft-High Shadows), Legacy Rim Disable & Subject Sync
	var sun_col: Color = p["sun"] as Color
	var shadow_col: Color = p["shadow"] as Color
	var rim_col: Color = p["rim_col"] as Color
	var amb_col: Color = p["amb"] as Color
	var hemi_sky: Color = p["sky_top"] as Color
	var hemi_ground: Color = p["floor_tint"] as Color

	var gm: Node = get_node_or_null("/root/GraphicsManager")
	var shadows_on: bool = true
	if gm != null and gm.has_method("are_directional_shadows_enabled"):
		shadows_on = bool(gm.call("are_directional_shadows_enabled"))
	else:
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	if key_light != null:
		key_light.rotation_degrees = Vector3(-float(p["pitch"]), float(p["yaw"]), 0.0)
		key_light.light_color = sun_col
		key_light.light_energy = float(p["key_e"])
		key_light.shadow_enabled = shadows_on
		key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		key_light.directional_shadow_max_distance = 14.0
		key_light.shadow_bias = 0.025
		key_light.shadow_normal_bias = 1.8
		key_light.shadow_blur = 0.45
	if rim_light != null:
		rim_light.visible = false
		rim_light.light_energy = 0.0

	if world_env != null and world_env.environment != null:
		var env: Environment = world_env.environment
		env.ambient_light_color = amb_col
		env.ambient_light_energy = float(p["amb_e"])
		if gm != null and gm.has_method("apply_bloom_to_environment"):
			gm.call("apply_bloom_to_environment", env, float(p["bloom"]))
		else:
			env.glow_enabled = float(p["bloom"]) > 0.02
			env.glow_intensity = 0.18 + float(p["bloom"]) * 0.32
			env.glow_bloom = 0.03 + float(p["bloom"]) * 0.06
		env.fog_enabled = false

	if _crease_mat != null:
		_crease_mat.set_shader_parameter("line_opacity", 0.78 if active_is_twilight else 0.55)

	if subject != null:
		if subject.has_method("apply_atmosphere_params"):
			subject.call(
				"apply_atmosphere_params",
				float(p["rim"]),
				rim_col,
				float(p["shade"]),
				shadow_col,
				float(p["dapple"]),
				0.0,
				active_is_twilight,
				hemi_sky,
				hemi_ground
			)
		if key_light != null and subject.has_method("set_sun_direction"):
			subject.call("set_sun_direction", -key_light.global_transform.basis.z)

	return p


func update_camera_framing(cam: Camera3D, cam_dist: float, focus_y: float, turntable_yaw_deg: float, face_excl: Vector4 = Vector4(0.0, -99.0, 0.0, 0.0)) -> void:
	if cam == null or _backdrop_mesh == null:
		return
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var vp_sz: Vector2 = vp.get_visible_rect().size
	if vp_sz.x < 16.0 or vp_sz.y < 16.0:
		return

	# Place painted vista cleanly behind the 3D stage at depth D = max(10.0, cam_dist + 6.0)
	var depth: float = maxf(10.5, cam_dist + 6.2)
	var p_center: Vector3 = cam.project_position(vp_sz * 0.5, depth)
	var p_right: Vector3 = cam.project_position(Vector2(vp_sz.x, vp_sz.y * 0.5), depth)
	var p_top: Vector3 = cam.project_position(Vector2(vp_sz.x * 0.5, 0.0), depth)

	var w_exact: float = maxf(0.1, p_center.distance_to(p_right) * 2.0)
	var h_exact: float = maxf(0.1, p_center.distance_to(p_top) * 2.0)

	# Keep the backdrop facing the camera cleanly and covering 100% of the viewport edge-to-edge
	_backdrop_mesh.global_position = p_center
	_backdrop_mesh.global_basis = cam.global_basis
	_backdrop_mesh.scale = Vector3(w_exact * 1.02, h_exact * 1.02, 1.0)

	# Gentle 0.18x 2.5D parallax shift clamped inside the 1.14x overscan margin + macro softness on close-up
	if _backdrop_mat != null:
		var yaw_rad: float = deg_to_rad(turntable_yaw_deg - 180.0)
		var par_x: float = clampf(sin(yaw_rad) * 0.048, -0.055, 0.055)
		var par_y: float = clampf((focus_y - 0.94) * -0.045, -0.050, 0.050)
		var zoom_t: float = clampf((1.25 - cam_dist) / 0.75, 0.0, 1.0)
		_backdrop_mat.set_shader_parameter("uv_scale", lerpf(0.88, 0.80, zoom_t))
		_backdrop_mat.set_shader_parameter("uv_offset", Vector2(par_x, par_y))
		_backdrop_mat.set_shader_parameter("macro_blur", zoom_t * 0.95)

	# Keep seamless radial-feathered stage floor proportional to camera distance on wide-wingspan flyers (zero change for cam_dist <= 5.4m!)
	var floor_sc: float = maxf(1.0, cam_dist / 5.2)
	if _floor_mesh != null:
		_floor_mesh.scale = Vector3(floor_sc, 1.0, floor_sc)
	for sm: ShaderMaterial in [_floor_mat, _water_mat]:
		if sm != null:
			sm.set_shader_parameter("feather_inner_radius", 1.85 * floor_sc)
			sm.set_shader_parameter("feather_outer_radius", 3.55 * floor_sc)

	if _crease_mat != null:
		_crease_mat.set_shader_parameter("max_subject_depth", maxf(6.8, cam_dist + 3.4))
		_crease_mat.set_shader_parameter("min_world_y", _floor_y + 0.035)
		_crease_mat.set_shader_parameter("line_opacity", 0.78 if active_is_twilight else 0.55)
		_crease_mat.set_shader_parameter("exclude_sphere_ws", Vector3(face_excl.x, face_excl.y, face_excl.z))
		_crease_mat.set_shader_parameter("exclude_radius", face_excl.w)
