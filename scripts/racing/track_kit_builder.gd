class_name TrackKitBuilder
extends RefCounted

# Shared Reusable Sculpted 3D .glb Track & Village Kit Factory (Royal Proving Grounds V3 & Tracks G1-G3 / S1-S3).
# Binds 100% of world architecture, cottages, stalls, bridges, arches, retaining walls, floral streetlamps,
# pedestal urns, boulders, and trees to stylized_pbr_environment.gdshader (Infinity Nikki Stylized Disney-PBR:
# full Forward+ SSAO/SSIL/ReflectionProbe/VolumetricFog GI + 2K triplanar stone/timber micro-detail normals + ZERO cartoon world outlines!).

const ENV_PBR_SHADER_PATH: String = "res://shaders/stylized_pbr_environment.gdshader"
const ROAD_SHADER_PATH: String = "res://shaders/anime_track_road.gdshader"
const UBER_SHADER_PATH: String = "res://shaders/anime_toon_uber.gdshader"
const OUTLINE_SHADER_PATH: String = "res://shaders/anime_toon_outline.gdshader"
const FOLIAGE_SHADER_PATH: String = "res://shaders/anime_foliage_wind.gdshader"
const IMPOSTOR_SHADER_PATH: String = "res://shaders/anime_impostor_octahedral.gdshader"
const IMPOSTOR_META_PATH: String = "res://assets/tracks/impostors/impostors_meta.json"

const TEX_DETAIL_STONE_NRM: String = "res://assets/tracks/textures/tex_detail_stone_plaster_normal.png"
const TEX_DETAIL_STONE_ORM: String = "res://assets/tracks/textures/tex_detail_stone_plaster_orm.png"
const TEX_DETAIL_WOOD_NRM: String = "res://assets/tracks/textures/tex_detail_wood_tile_normal.png"
const TEX_DETAIL_WOOD_ORM: String = "res://assets/tracks/textures/tex_detail_wood_tile_orm.png"
const TEX_KOMOREBI_GOBO: String = "res://assets/tracks/textures/tex_komorebi_canopy_gobo.png"
const TEX_CANOPY_ATLAS: String = "res://assets/tracks/textures/tex_canopy_foliage_atlas_rgba.png"
const TEX_CANOPY_NORMAL: String = "res://assets/tracks/textures/tex_canopy_foliage_normal.png"
const TEX_COBBLE_ALB: String = "res://assets/tracks/textures/tex_cobble_village_road_albedo.png"
const TEX_COBBLE_NRM: String = "res://assets/tracks/textures/tex_cobble_village_road_normal.png"
const TEX_COBBLE_HAO: String = "res://assets/tracks/textures/tex_cobble_village_road_height_ao.png"
const TEX_BRIDGE_ASHLAR_ALB: String = "res://assets/tracks/textures/tex_bridge_ashlar_limestone_albedo.png"
const TEX_BRIDGE_ASHLAR_NRM: String = "res://assets/tracks/textures/tex_bridge_ashlar_limestone_normal.png"
const TEX_BRIDGE_ASHLAR_HAO: String = "res://assets/tracks/textures/tex_bridge_ashlar_limestone_height_ao.png"
const TEX_PH_FOLIAGE_ATLAS: String = "res://assets/tracks/textures/tex_ph_foliage_meadow_atlas_rgba.png"
const TEX_PH_FOLIAGE_NORMAL: String = "res://assets/tracks/textures/tex_ph_foliage_meadow_normal.png"
const TEX_PH_GAZANIA_RGBA: String = "res://assets/tracks/textures/tex_ph_gazania_gouache_rgba.png"
const TEX_PH_MOSS_LIMESTONE_ALB: String = "res://assets/tracks/textures/tex_ph_moss_limestone_albedo.png"
const TEX_PH_MOSS_LIMESTONE_NRM: String = "res://assets/tracks/textures/tex_ph_moss_limestone_normal.png"
const TEX_DIRT_ALB: String = "res://assets/tracks/textures/tex_golden_dirt_track_albedo.png"
const TEX_DIRT_NRM: String = "res://assets/tracks/textures/tex_golden_dirt_track_normal.png"
const TEX_DIRT_HAO: String = "res://assets/tracks/textures/tex_golden_dirt_track_height_ao.png"
const TEX_TURF_ALB: String = "res://assets/tracks/textures/tex_meadow_clover_turf_albedo.png"
const TEX_TURF_NRM: String = "res://assets/tracks/textures/tex_meadow_clover_turf_normal.png"
const TEX_TURF_HAO: String = "res://assets/tracks/textures/tex_meadow_clover_turf_height_ao.png"

const KIT_STALL_GLB: String = "res://assets/tracks/kit/kit_equestrian_pavilion_stall.glb"
const KIT_COTTAGE_A_GLB: String = "res://assets/tracks/kit/kit_tudor_cottage_a.glb"
const KIT_COTTAGE_B_GLB: String = "res://assets/tracks/kit/kit_tudor_cottage_b.glb"
const KIT_WATERMILL_GLB: String = "res://assets/tracks/kit/kit_watermill_house.glb"
const KIT_BRIDGE_GLB: String = "res://assets/tracks/kit/kit_stone_arch_bridge.glb"
const KIT_RAMP_GLB: String = "res://assets/tracks/kit/kit_carved_jump_ramp.glb"
const KIT_ROSE_ARCH_GLB: String = "res://assets/tracks/kit/kit_rose_triumphal_arch.glb"
const KIT_COLONNADE_GLB: String = "res://assets/tracks/kit/kit_eyrie_colonnade.glb"
const KIT_BALUSTRADE_GLB: String = "res://assets/tracks/kit/kit_stone_balustrade.glb"
const KIT_ASTROLABE_RING_GLB: String = "res://assets/tracks/kit/kit_astrolabe_wind_bell_ring.glb"
const KIT_OAK_TREE_GLB: String = "res://assets/tracks/kit/kit_ghibli_oak_tree.glb"
const KIT_ROSE_HEDGEROW_GLB: String = "res://assets/tracks/kit/kit_rose_hedgerow.glb"
const KIT_TRACKSIDE_CLUSTER_GLB: String = "res://assets/tracks/kit/kit_trackside_cluster.glb"
const KIT_SPLIT_RAIL_FENCE_GLB: String = "res://assets/tracks/kit/kit_split_rail_fence.glb"
const KIT_ROYAL_CASTLE_GLB: String = "res://assets/tracks/kit/kit_royal_castle_citadel.glb"
const KIT_EYRIE_ROTUNDA_GLB: String = "res://assets/tracks/kit/kit_eyrie_astrolabe_rotunda.glb"
const KIT_WINDMILL_GLB: String = "res://assets/tracks/kit/kit_countryside_windmill.glb"
const KIT_FLOWER_URN_GLB: String = "res://assets/tracks/kit/kit_pedestal_flower_urn.glb"
const KIT_STREETLAMP_GLB: String = "res://assets/tracks/kit/kit_floral_streetlamp.glb"
const KIT_RETAINING_WALL_GLB: String = "res://assets/tracks/kit/kit_stone_retaining_wall.glb"
const KIT_SAKURA_TREE_GLB: String = "res://assets/tracks/kit/kit_sakura_canopy_tree.glb"
const KIT_RIVER_BOULDERS_GLB: String = "res://assets/tracks/kit/kit_mossy_river_boulders.glb"
const KIT_ROYAL_VIADUCT_GLB: String = "res://assets/tracks/kit/kit_royal_viaduct_arch.glb"
const KIT_CELESTIAL_SPIRE_GLB: String = "res://assets/tracks/kit/kit_celestial_sky_spire.glb"
const KIT_CLIFF_BUTTRESS_GLB: String = "res://assets/tracks/kit/kit_cliff_rock_buttress.glb"
const KIT_COURTYARD_FOUNTAIN_GLB: String = "res://assets/tracks/kit/kit_courtyard_floral_fountain.glb"
const KIT_FLORAL_PERGOLA_GLB: String = "res://assets/tracks/kit/kit_floral_pergola_arch.glb"
const KIT_PH_CLOVER_PATCH_GLB: String = "res://assets/tracks/kit/kit_ph_clover_meadow_patch.glb"
const KIT_PH_SHRUB_CUSHION_GLB: String = "res://assets/tracks/kit/kit_ph_meadow_shrub_cushion.glb"
const KIT_PH_GAZANIA_CLUSTER_GLB: String = "res://assets/tracks/kit/kit_ph_blooming_gazania_cluster.glb"
const KIT_PH_MOSS_BOULDER_A_GLB: String = "res://assets/tracks/kit/kit_ph_moss_limestone_boulder_a.glb"
const KIT_PH_MOSS_BOULDER_B_GLB: String = "res://assets/tracks/kit/kit_ph_moss_limestone_boulder_b.glb"
const DUMMY_SCARECROW_GLB: String = "res://assets/mobs_and_obstacles/dummy_scarecrow_knight.glb"
const PROP_BULLSEYE_GLB: String = "res://assets/mobs_and_obstacles/prop_bullseye_barricade.glb"
const KIT_ARMORY_RACK_GLB: String = "res://assets/tracks/kit/kit_royal_wooden_armory_rack.glb"
const KIT_ARCHERY_BULLSEYE_GLB: String = "res://assets/tracks/kit/kit_royal_archery_bullseye.glb"

# Canonical Royal Equestrian Estate Palette Accents
const COL_HONEY_LIMESTONE: Color = Color(0.89, 0.85, 0.78, 1.0)
const COL_LIMESTONE_TRIM: Color = Color(0.78, 0.73, 0.65, 1.0)
const COL_DARK_OAK: Color = Color(0.39, 0.25, 0.16, 1.0)
const COL_WARM_TIMBER: Color = Color(0.58, 0.39, 0.23, 1.0)
const COL_SLATE_ROOF: Color = Color(0.36, 0.27, 0.24, 1.0)
const COL_ROYAL_CRIMSON: Color = Color(0.72, 0.22, 0.28, 1.0)
const COL_SKY_AZURE: Color = Color(0.24, 0.54, 0.86, 1.0)
const COL_CHAMPAGNE_GOLD: Color = Color(0.95, 0.82, 0.46, 1.0)
const COL_EQUESTRIAN_IVORY: Color = Color(0.96, 0.94, 0.90, 1.0)
const COL_ROSE_FOLIAGE: Color = Color(0.26, 0.50, 0.25, 1.0)
const COL_ROSE_BLOSSOM: Color = Color(0.92, 0.42, 0.56, 1.0)

static var _mat_cache: Dictionary = {}
static var _scene_cache: Dictionary = {}
static var _collider_cache: Dictionary = {}
static var _sightline_mats: Array[ShaderMaterial] = []
static var _world_pbr_mats: Array[ShaderMaterial] = []
static var _impostor_mats: Array[ShaderMaterial] = []
static var _forest_lod_mats: Array[ShaderMaterial] = []
static var _impostor_meta_cache: Dictionary = {}


static func clear_caches() -> void:
	_mat_cache.clear()
	_scene_cache.clear()
	_collider_cache.clear()
	_sightline_mats.clear()
	_world_pbr_mats.clear()
	_impostor_mats.clear()
	_forest_lod_mats.clear()
	_impostor_meta_cache.clear()


static func load_cached_glb(glb_path: String) -> PackedScene:
	if _scene_cache.has(glb_path):
		var cached: Variant = _scene_cache[glb_path]
		if cached is PackedScene and is_instance_valid(cached):
			return cached as PackedScene
	if not ResourceLoader.exists(glb_path):
		push_warning("[TrackKitBuilder] Missing .glb asset: %s" % glb_path)
		return null
	var ps: PackedScene = ResourceLoader.load(glb_path) as PackedScene
	if ps != null:
		_scene_cache[glb_path] = ps
	return ps


static func instantiate_glb_prop(
	parent: Node3D,
	glb_path: String,
	pos: Vector3 = Vector3.ZERO,
	rot_deg: Vector3 = Vector3.ZERO,
	scale_vec: Vector3 = Vector3.ONE,
	_legacy_outline_width: float = 0.0,
	is_gold_accent: bool = false,
	cast_shadows: bool = true,
	lod_end_m: float = 290.0,
	add_collision: bool = true
) -> Node3D:
	var ps: PackedScene = load_cached_glb(glb_path)
	if ps == null:
		return null
	var inst: Node3D = ps.instantiate() as Node3D
	if inst == null:
		return null
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.scale = scale_vec
	var stem: String = glb_path.get_file().get_basename()
	var lantern_glow: float = 1.65 if (stem.contains("streetlamp") or stem.contains("cottage") or stem.contains("watermill")) else 0.0
	bind_hierarchy_to_stylized_pbr(inst, stem, is_gold_accent, cast_shadows, lod_end_m, lantern_glow)
	if add_collision and not (parent is PhysicsBody3D):
		_attach_cached_glb_collider(inst, glb_path, stem)
	if parent != null:
		parent.add_child(inst)
	return inst


static func _attach_cached_glb_collider(inst: Node3D, glb_path: String, stem: String) -> void:
	# Skip fly-through sky rings (owned by WindBellRing3D rim colliders), jump ramp (owned by TrackJumpRamp3D), and micro-foliage patches.
	# V12 Flight Collision Lock: Keep royal_castle_citadel, royal_viaduct_arch (hollow arch trimesh!), and cliff boulders 100% SOLID!
	if (
		stem.contains("wind_bell_ring")
		or stem.contains("carved_jump_ramp")
		or stem.contains("clover_meadow_patch")
		or stem.contains("meadow_shrub_cushion")
		or stem.contains("blooming_gazania")
	):
		return

	var shape_entries: Array[Dictionary] = []
	if _collider_cache.has(glb_path):
		shape_entries = _collider_cache[glb_path] as Array[Dictionary]
	else:
		if stem.contains("sakura_canopy_tree") or stem.contains("ghibli_oak_tree"):
			# V12 Solid Ground + Flying Tree Collider: BoxShape3D supports arbitrary tilted/non-uniform Sakura scale
			# in Jolt Physics with ZERO scale warnings while keeping trunks & canopies 100% solid!
			var trunk_box: BoxShape3D = BoxShape3D.new()
			var tr_w: float = 1.15 if stem.contains("sakura") else 1.02
			trunk_box.size = Vector3(tr_w, 6.2, tr_w)
			shape_entries.append({
				"shape": trunk_box,
				"xf": Transform3D(Basis.IDENTITY, Vector3(0.0, 3.1, 0.0)),
			})
			var canopy_box: BoxShape3D = BoxShape3D.new()
			var cn_w: float = 4.9 if stem.contains("sakura") else 4.5
			canopy_box.size = Vector3(cn_w, 4.0, cn_w)
			shape_entries.append({
				"shape": canopy_box,
				"xf": Transform3D(Basis.IDENTITY, Vector3(0.0, 6.25 if stem.contains("sakura") else 6.45, 0.0)),
			})
		else:
			var mesh_entries: Array[Dictionary] = []
			if inst is MeshInstance3D and (inst as MeshInstance3D).mesh != null:
				mesh_entries.append({"mesh_inst": inst as MeshInstance3D, "xf": Transform3D.IDENTITY})
			for ch_inst: Node in inst.get_children():
				_collect_glb_mesh_surfaces(ch_inst, Transform3D.IDENTITY, mesh_entries)
			for me: Dictionary in mesh_entries:
				var mi: MeshInstance3D = me["mesh_inst"] as MeshInstance3D
				if mi == null or mi.mesh == null:
					continue
				if mi.name.contains("Crown") or mi.name.contains("BridgeCobblestoneDeck"):
					continue
				var tri_shape: ConcavePolygonShape3D = mi.mesh.create_trimesh_shape()
				if tri_shape != null:
					tri_shape.backface_collision = true
					shape_entries.append({
						"shape": tri_shape,
						"xf": me["xf"] as Transform3D,
					})
		_collider_cache[glb_path] = shape_entries

	if shape_entries.is_empty():
		return

	var sb: StaticBody3D = StaticBody3D.new()
	sb.name = "PropJoltStaticBody3D"
	for idx_s: int in range(shape_entries.size()):
		var entry: Dictionary = shape_entries[idx_s]
		var cs: CollisionShape3D = CollisionShape3D.new()
		cs.name = "PropCollider_%02d" % idx_s
		cs.shape = entry["shape"] as Shape3D
		cs.transform = entry["xf"] as Transform3D
		sb.add_child(cs)
	inst.add_child(sb)


static func bind_hierarchy_to_stylized_pbr(
	root: Node,
	cache_prefix: String,
	is_gold_accent: bool = false,
	cast_shadows: bool = true,
	lod_end_m: float = 290.0,
	lantern_glow: float = 0.0
) -> void:
	if root is MeshInstance3D:
		var mi: MeshInstance3D = root as MeshInstance3D
		if not cast_shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if lod_end_m > 0.0:
			mi.visibility_range_end = lod_end_m
			mi.visibility_range_end_margin = 0.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		if mi.mesh != null:
			var is_bridge_deck_node: bool = mi.name.contains("BridgeCobblestoneDeck")
			var is_sakura_crown_node: bool = mi.name.contains("SakuraBlossomCrown")
			var is_wisteria_crown_node: bool = mi.name.contains("PergolaWisteriaCrown")
			var sc: int = mi.mesh.get_surface_count()
			for s: int in range(sc):
				var orig_mat: Material = mi.get_active_material(s)
				var is_bridge_deck: bool = is_bridge_deck_node or (orig_mat != null and orig_mat.resource_name.contains("BridgeCobblestoneDeck"))
				if is_bridge_deck:
					mi.set_surface_override_material(s, get_bridge_cobblestone_deck_material())
					continue
				var is_wisteria_crown: bool = is_wisteria_crown_node or (orig_mat != null and orig_mat.resource_name.contains("PergolaWisteriaCrown"))
				if is_wisteria_crown:
					mi.set_surface_override_material(s, get_pergola_wisteria_garland_material())
					continue
				var is_sakura_crown: bool = is_sakura_crown_node or (orig_mat != null and orig_mat.resource_name.contains("SakuraBlossomCrown"))
				if is_sakura_crown:
					mi.set_surface_override_material(s, get_sakura_blossom_crown_material())
					continue
				var alb_tex: Texture2D = null
				var nrm_tex: Texture2D = null
				var orm_tex: Texture2D = null
				var alb_col: Color = Color.WHITE
				if orig_mat is BaseMaterial3D:
					var bm: BaseMaterial3D = orig_mat as BaseMaterial3D
					alb_tex = bm.albedo_texture
					alb_col = bm.albedo_color
					if bm.normal_enabled and bm.normal_texture != null:
						nrm_tex = bm.normal_texture
					if bm is ORMMaterial3D and (bm as ORMMaterial3D).orm_texture != null:
						orm_tex = (bm as ORMMaterial3D).orm_texture
					elif bm.roughness_texture != null:
						orm_tex = bm.roughness_texture
				var tex_id: int = alb_tex.get_rid().get_id() if alb_tex != null else 0
				var col_hex: String = alb_col.to_html(false)
				var key: String = "%s_pbr_s%d_t%d_c%s_g%d_l%.1f" % [cache_prefix, s, tex_id, col_hex, 1 if is_gold_accent else 0, lantern_glow]
				var pbr_mat: ShaderMaterial = get_stylized_pbr_kit_material(key, alb_tex, alb_col, is_gold_accent, nrm_tex, orm_tex, lantern_glow)
				mi.set_surface_override_material(s, pbr_mat)
	for ch: Node in root.get_children():
		bind_hierarchy_to_stylized_pbr(ch, cache_prefix, is_gold_accent, cast_shadows, lod_end_m, lantern_glow)


static func bind_hierarchy_to_anime_toon(
	root: Node,
	cache_prefix: String,
	_outline_width: float = 0.0,
	is_gold_accent: bool = false,
	cast_shadows: bool = true,
	lod_end_m: float = 290.0
) -> void:
	bind_hierarchy_to_stylized_pbr(root, cache_prefix, is_gold_accent, cast_shadows, lod_end_m, 0.0)


static func get_stylized_pbr_kit_material(
	key: String,
	albedo_tex: Texture2D,
	tint: Color = Color.WHITE,
	is_metallic_gold: bool = false,
	base_nrm_tex: Texture2D = null,
	base_orm_tex: Texture2D = null,
	lantern_glow: float = 0.0
) -> ShaderMaterial:
	if _mat_cache.has(key):
		var cached: Variant = _mat_cache[key]
		if cached is ShaderMaterial and is_instance_valid(cached):
			return cached as ShaderMaterial

	var sh: Shader = ResourceLoader.load(ENV_PBR_SHADER_PATH) as Shader
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = sh
	if key.contains("cliff_rock_buttress"):
		# Use pure world-space triplanar 2K chiseled limestone normals/ORM instead of stretched decimated Voronoi UVs!
		albedo_tex = null
		base_nrm_tex = null
		base_orm_tex = null
	elif key.contains("ph_moss_limestone_boulder"):
		if albedo_tex == null and ResourceLoader.exists(TEX_PH_MOSS_LIMESTONE_ALB):
			albedo_tex = ResourceLoader.load(TEX_PH_MOSS_LIMESTONE_ALB) as Texture2D
		if base_nrm_tex == null and ResourceLoader.exists(TEX_PH_MOSS_LIMESTONE_NRM):
			base_nrm_tex = ResourceLoader.load(TEX_PH_MOSS_LIMESTONE_NRM) as Texture2D
	if albedo_tex != null:
		sm.set_shader_parameter("albedo_tex", albedo_tex)
	if base_nrm_tex != null:
		sm.set_shader_parameter("has_base_normal", true)
		sm.set_shader_parameter("base_normal_tex", base_nrm_tex)
	if base_orm_tex != null:
		sm.set_shader_parameter("has_base_orm", true)
		sm.set_shader_parameter("base_orm_tex", base_orm_tex)

	sm.set_shader_parameter("base_tint", tint)
	sm.set_shader_parameter("is_metallic_accent", is_metallic_gold)
	sm.set_shader_parameter("emissive_lantern_boost", lantern_glow)
	if key.contains("tree"):
		sm.set_shader_parameter("detail_material_mode", 2)
		sm.set_shader_parameter("detail_scale_wood", 2.45)
		sm.set_shader_parameter("detail_normal_strength", 0.98)
	elif key.contains("cliff_rock_buttress") or key.contains("river_boulders") or key.contains("ph_moss_limestone_boulder"):
		sm.set_shader_parameter("detail_material_mode", 4)
		sm.set_shader_parameter("detail_scale_stone", 0.85)
		sm.set_shader_parameter("detail_normal_strength", 1.15)
	elif albedo_tex == null and tint.r > 0.65 and not is_metallic_gold:
		sm.set_shader_parameter("detail_material_mode", 1)
		sm.set_shader_parameter("detail_scale_stone", 1.65)
		sm.set_shader_parameter("detail_normal_strength", 0.88)
	if lantern_glow > 0.01:
		sm.set_meta("base_lantern_glow", lantern_glow)

	if ResourceLoader.exists(TEX_DETAIL_STONE_NRM):
		sm.set_shader_parameter("detail_stone_normal_tex", ResourceLoader.load(TEX_DETAIL_STONE_NRM))
		sm.set_shader_parameter("detail_stone_orm_tex", ResourceLoader.load(TEX_DETAIL_STONE_ORM))
	if ResourceLoader.exists(TEX_DETAIL_WOOD_NRM):
		sm.set_shader_parameter("detail_wood_normal_tex", ResourceLoader.load(TEX_DETAIL_WOOD_NRM))
		sm.set_shader_parameter("detail_wood_orm_tex", ResourceLoader.load(TEX_DETAIL_WOOD_ORM))
	if ResourceLoader.exists(TEX_KOMOREBI_GOBO):
		sm.set_shader_parameter("use_komorebi_gobo", true)
		sm.set_shader_parameter("komorebi_gobo_tex", ResourceLoader.load(TEX_KOMOREBI_GOBO))

	_mat_cache[key] = sm
	_world_pbr_mats.append(sm)
	return sm


static func get_sakura_blossom_crown_material() -> ShaderMaterial:
	var key: String = "sakura_blossom_crown_2k_cutout"
	if _mat_cache.has(key):
		var cached: Variant = _mat_cache[key]
		if cached is ShaderMaterial and is_instance_valid(cached):
			return cached as ShaderMaterial
	var sh: Shader = ResourceLoader.load(FOLIAGE_SHADER_PATH) as Shader
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("use_botanical_atlas", true)
	sm.set_shader_parameter("is_canopy_foliage", true)
	if ResourceLoader.exists(TEX_CANOPY_ATLAS):
		sm.set_shader_parameter("botanical_atlas_tex", ResourceLoader.load(TEX_CANOPY_ATLAS))
	if ResourceLoader.exists(TEX_CANOPY_NORMAL):
		sm.set_shader_parameter("has_foliage_normal", true)
		sm.set_shader_parameter("foliage_normal_tex", ResourceLoader.load(TEX_CANOPY_NORMAL))
	sm.set_shader_parameter("alpha_scissor", 0.35)
	sm.set_shader_parameter("sss_strength", 0.88)
	sm.set_shader_parameter("wind_sway_amp", 0.14)
	_mat_cache[key] = sm
	_sightline_mats.append(sm)
	return sm


static func get_pergola_wisteria_garland_material() -> ShaderMaterial:
	var key: String = "pergola_wisteria_garland_2k_cutout"
	if _mat_cache.has(key):
		var cached: Variant = _mat_cache[key]
		if cached is ShaderMaterial and is_instance_valid(cached):
			return cached as ShaderMaterial
	var sh: Shader = ResourceLoader.load(FOLIAGE_SHADER_PATH) as Shader
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("use_botanical_atlas", true)
	sm.set_shader_parameter("is_hanging_vine", true)
	sm.set_shader_parameter("forced_atlas_quadrant", 3)
	if ResourceLoader.exists(TEX_CANOPY_ATLAS):
		sm.set_shader_parameter("botanical_atlas_tex", ResourceLoader.load(TEX_CANOPY_ATLAS))
	if ResourceLoader.exists(TEX_CANOPY_NORMAL):
		sm.set_shader_parameter("has_foliage_normal", true)
		sm.set_shader_parameter("foliage_normal_tex", ResourceLoader.load(TEX_CANOPY_NORMAL))
	sm.set_shader_parameter("alpha_scissor", 0.34)
	sm.set_shader_parameter("sss_strength", 0.78)
	sm.set_shader_parameter("wind_sway_amp", 0.08)
	_mat_cache[key] = sm
	return sm


static func get_bridge_cobblestone_deck_material() -> ShaderMaterial:
	var key: String = "bridge_cobble_deck_2k_pom"
	if _mat_cache.has(key):
		var cached: Variant = _mat_cache[key]
		if cached is ShaderMaterial and is_instance_valid(cached):
			return cached as ShaderMaterial
	var sh: Shader = ResourceLoader.load(ROAD_SHADER_PATH) as Shader
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("is_bridge_cobble_deck", true)
	sm.set_shader_parameter("pom_depth_scale", 0.0)
	# Option R1: Pave Stone Arch Bridge in Screenshot 3's warm cream-honey ashlar limestone flagstones matching the bridge's own carved stone parapets!
	var b_alb: String = TEX_BRIDGE_ASHLAR_ALB if ResourceLoader.exists(TEX_BRIDGE_ASHLAR_ALB) else TEX_COBBLE_ALB
	var b_nrm: String = TEX_BRIDGE_ASHLAR_NRM if ResourceLoader.exists(TEX_BRIDGE_ASHLAR_NRM) else TEX_COBBLE_NRM
	var b_hao: String = TEX_BRIDGE_ASHLAR_HAO if ResourceLoader.exists(TEX_BRIDGE_ASHLAR_HAO) else TEX_COBBLE_HAO
	if ResourceLoader.exists(b_alb):
		sm.set_shader_parameter("cobble_albedo_tex", ResourceLoader.load(b_alb))
		sm.set_shader_parameter("cobble_normal_tex", ResourceLoader.load(b_nrm))
		sm.set_shader_parameter("cobble_hao_tex", ResourceLoader.load(b_hao))
		sm.set_shader_parameter("dirt_albedo_tex", ResourceLoader.load(TEX_DIRT_ALB))
		sm.set_shader_parameter("dirt_normal_tex", ResourceLoader.load(TEX_DIRT_NRM))
		sm.set_shader_parameter("dirt_hao_tex", ResourceLoader.load(TEX_DIRT_HAO))
		sm.set_shader_parameter("turf_albedo_tex", ResourceLoader.load(TEX_TURF_ALB))
		sm.set_shader_parameter("turf_normal_tex", ResourceLoader.load(TEX_TURF_NRM))
		sm.set_shader_parameter("turf_hao_tex", ResourceLoader.load(TEX_TURF_HAO))
	if ResourceLoader.exists(TEX_DETAIL_STONE_NRM):
		sm.set_shader_parameter("detail_stone_normal_tex", ResourceLoader.load(TEX_DETAIL_STONE_NRM))
	if ResourceLoader.exists(TEX_KOMOREBI_GOBO):
		sm.set_shader_parameter("use_komorebi_gobo", true)
		sm.set_shader_parameter("komorebi_gobo_tex", ResourceLoader.load(TEX_KOMOREBI_GOBO))
	_mat_cache[key] = sm
	return sm


static func get_textured_toon_kit_material(
	key: String,
	albedo_tex: Texture2D,
	tint: Color = Color.WHITE,
	_outline_width: float = 0.0,
	is_metallic_gold: bool = false
) -> ShaderMaterial:
	return get_stylized_pbr_kit_material(key, albedo_tex, tint, is_metallic_gold)


static func get_toon_prop_material(
	key: String,
	albedo: Color,
	is_metallic_gold: bool = false,
	_with_iro_outline: bool = false
) -> ShaderMaterial:
	return get_stylized_pbr_kit_material(key, null, albedo, is_metallic_gold)


static func apply_atmosphere_to_all_props(
	shadow_col: Color,
	_rim_col: Color,
	_rim_int: float,
	hemi_sky: Color,
	_hemi_ground: Color,
	dapple: float,
	is_twilight: bool,
	sun_fwd_ws: Vector3 = Vector3(-0.42, -0.56, -0.71)
) -> void:
	var mist_c: Color = hemi_sky.lerp(Color(0.80, 0.89, 0.98, 1.0), 0.65)
	for i: int in range(_world_pbr_mats.size() - 1, -1, -1):
		var sm: ShaderMaterial = _world_pbr_mats[i]
		if sm == null or not is_instance_valid(sm):
			_world_pbr_mats.remove_at(i)
			continue
		sm.set_shader_parameter("shadow_chroma_floor", shadow_col)
		sm.set_shader_parameter("komorebi_strength", 0.06 if is_twilight else clampf(dapple * 0.52 + 0.10, 0.14, 0.36))
		sm.set_shader_parameter("sun_dir_ws", sun_fwd_ws)
		sm.set_shader_parameter("aerial_mist_color", mist_c)
		if sm.has_meta("base_lantern_glow"):
			var blg: float = float(sm.get_meta("base_lantern_glow"))
			sm.set_shader_parameter("emissive_lantern_boost", blg * (1.75 if is_twilight else 0.85))
		if sm.has_meta("aerial_mist_blend"):
			var mb: float = float(sm.get_meta("aerial_mist_blend"))
			sm.set_shader_parameter("aerial_mist_amount", mb * 0.46)
	for i_imp: int in range(_impostor_mats.size() - 1, -1, -1):
		var ism: ShaderMaterial = _impostor_mats[i_imp]
		if ism == null or not is_instance_valid(ism):
			_impostor_mats.remove_at(i_imp)
			continue
		ism.set_shader_parameter("aerial_mist_color", mist_c)
	if _mat_cache.has("bridge_cobble_deck_2k_pom"):
		var b_mat: Variant = _mat_cache["bridge_cobble_deck_2k_pom"]
		if b_mat is ShaderMaterial and is_instance_valid(b_mat):
			var b_sm: ShaderMaterial = b_mat as ShaderMaterial
			var komo_b: float = 0.06 if is_twilight else clampf(dapple * 0.52 + 0.10, 0.14, 0.36)
			b_sm.set_shader_parameter("shadow_tint", shadow_col)
			b_sm.set_shader_parameter("horizon_haze_color", mist_c)
			b_sm.set_shader_parameter("komorebi_strength", komo_b)
			b_sm.set_shader_parameter("sun_dir_ws", sun_fwd_ws)


static func apply_aerial_perspective_to_hierarchy(root: Node, mist_blend: float = 0.36) -> void:
	if root is MeshInstance3D:
		var mi: MeshInstance3D = root as MeshInstance3D
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_surface_override_material(s)
				if mat is ShaderMaterial:
					var dup: ShaderMaterial = (mat as ShaderMaterial).duplicate(true) as ShaderMaterial
					dup.set_meta("aerial_mist_blend", mist_blend)
					dup.set_shader_parameter("aerial_mist_amount", mist_blend * 0.46)
					mi.set_surface_override_material(s, dup)
					_world_pbr_mats.append(dup)
	for ch: Node in root.get_children():
		apply_aerial_perspective_to_hierarchy(ch, mist_blend)


static func get_emissive_gold_material(key: String, col: Color, energy: float = 1.35) -> StandardMaterial3D:
	if _mat_cache.has(key):
		var cached: Variant = _mat_cache[key]
		if cached is StandardMaterial3D and is_instance_valid(cached):
			return cached as StandardMaterial3D
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.24
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.disable_fog = true
	_mat_cache[key] = m
	return m


static func update_sightline_focus(player_focus_ws: Vector3) -> void:
	for i: int in range(_sightline_mats.size() - 1, -1, -1):
		var sm: ShaderMaterial = _sightline_mats[i]
		if sm == null or not is_instance_valid(sm):
			_sightline_mats.remove_at(i)
			continue
		sm.set_shader_parameter("sightline_focus_ws", player_focus_ws)


static func add_torus(parent: Node3D, r_in: float, r_out: float, pos: Vector3, rot_deg: Vector3, mat: Material, rings: int = 36) -> MeshInstance3D:
	var tm: TorusMesh = TorusMesh.new()
	tm.inner_radius = r_in
	tm.outer_radius = r_out
	tm.rings = rings
	tm.ring_segments = 12
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = tm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func add_countryside_tree(parent: Node3D, pos: Vector3, scale_f: float, variant: int = 0, use_sakura: bool = false) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "SakuraCanopyTree" if use_sakura else "BroadleafOakTree"
	body.position = pos
	parent.add_child(body)

	var yaw_deg: float = float((variant * 67) % 360)
	var glb_p: String = KIT_SAKURA_TREE_GLB if (use_sakura and ResourceLoader.exists(KIT_SAKURA_TREE_GLB)) else KIT_OAK_TREE_GLB
	instantiate_glb_prop(
		body,
		glb_p,
		Vector3.ZERO,
		Vector3(0.0, yaw_deg, 0.0),
		Vector3.ONE * scale_f,
		0.0,
		false,
		true,
		340.0
	)

	var col_shape: CollisionShape3D = CollisionShape3D.new()
	var cyl: CylinderShape3D = CylinderShape3D.new()
	cyl.radius = 0.50 * scale_f
	cyl.height = 6.2 * scale_f
	col_shape.shape = cyl
	col_shape.position = Vector3(0.0, 3.1 * scale_f, 0.0)
	body.add_child(col_shape)

	var canopy_col: CollisionShape3D = CollisionShape3D.new()
	var canopy_sph: SphereShape3D = SphereShape3D.new()
	canopy_sph.radius = (2.65 if use_sakura else 2.45) * scale_f
	canopy_col.shape = canopy_sph
	canopy_col.position = Vector3(0.0, 6.2 * scale_f, 0.0)
	body.add_child(canopy_col)
	return body


static func _collect_glb_mesh_surfaces(node: Node, acc_xf: Transform3D, out_list: Array[Dictionary]) -> void:
	var cur_xf: Transform3D = acc_xf
	if node is Node3D:
		cur_xf = acc_xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			out_list.append({"mesh_inst": mi, "xf": cur_xf})
	for ch: Node in node.get_children():
		_collect_glb_mesh_surfaces(ch, cur_xf, out_list)


static func build_multimesh_glb_forest(
	parent: Node3D,
	glb_path: String,
	transforms: Array[Transform3D],
	_legacy_outline_width: float = 0.0,
	lod_end_m: float = 440.0
) -> Node3D:
	var ps: PackedScene = load_cached_glb(glb_path)
	if ps == null or transforms.is_empty():
		return null
	var temp_inst: Node3D = ps.instantiate() as Node3D
	if temp_inst == null:
		return null
	bind_hierarchy_to_stylized_pbr(temp_inst, glb_path.get_file().get_basename() + "_mm", false, false, 0.0, 0.0)
	var entries: Array[Dictionary] = []
	_collect_glb_mesh_surfaces(temp_inst, Transform3D.IDENTITY, entries)

	var holder: Node3D = Node3D.new()
	holder.name = "MultiMeshForest_" + glb_path.get_file().get_basename()
	parent.add_child(holder)

	# Partition into an 8x8 spatial chunk grid (~85m cells) so hardware frustum & LOD0 distance culling
	# drops 100% of distant .glb tree triangles right past the 130m octahedral impostor handoff!
	const GRID_SIDE: int = 8
	const GRID_HALF_SPAN: float = 340.0
	const CELL_SPAN: float = (GRID_HALF_SPAN * 2.0) / float(GRID_SIDE)
	var chunk_buckets: Array[Array] = []
	for _cb: int in range(GRID_SIDE * GRID_SIDE):
		var empty_arr: Array[Transform3D] = []
		chunk_buckets.append(empty_arr)
	for xf_item: Transform3D in transforms:
		var gx: int = clampi(int(floorf((xf_item.origin.x + GRID_HALF_SPAN) / CELL_SPAN)), 0, GRID_SIDE - 1)
		var gz: int = clampi(int(floorf((xf_item.origin.z + GRID_HALF_SPAN) / CELL_SPAN)), 0, GRID_SIDE - 1)
		(chunk_buckets[gz * GRID_SIDE + gx] as Array[Transform3D]).append(xf_item)

	for e_idx: int in range(entries.size()):
		var mi_src: MeshInstance3D = entries[e_idx]["mesh_inst"] as MeshInstance3D
		var local_xf: Transform3D = entries[e_idx]["xf"] as Transform3D
		var dup_mesh: Mesh = mi_src.mesh.duplicate() as Mesh
		for s: int in range(dup_mesh.get_surface_count()):
			var smat: Material = mi_src.get_surface_override_material(s)
			if smat == null:
				smat = mi_src.get_active_material(s)
			if smat is ShaderMaterial:
				# Duplicate forest material instance so LOD cross-fade uniform affects ONLY MultiMesh forest trees, never hero courtyard/village props!
				var f_mat: ShaderMaterial = (smat as ShaderMaterial).duplicate() as ShaderMaterial
				dup_mesh.surface_set_material(s, f_mat)
				_forest_lod_mats.append(f_mat)
				if f_mat.shader != null and f_mat.shader.resource_path == ENV_PBR_SHADER_PATH:
					_world_pbr_mats.append(f_mat)
				elif f_mat.shader != null and f_mat.shader.resource_path == FOLIAGE_SHADER_PATH:
					_sightline_mats.append(f_mat)
			elif smat != null:
				dup_mesh.surface_set_material(s, smat)

		for q_idx: int in range(GRID_SIDE * GRID_SIDE):
			var bucket: Array[Transform3D] = chunk_buckets[q_idx] as Array[Transform3D]
			if bucket.is_empty():
				continue
			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = dup_mesh
			mm.instance_count = bucket.size()
			for i: int in range(bucket.size()):
				mm.set_instance_transform(i, bucket[i] * local_xf)

			var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			mmi.name = "ForestBatch_%02d_C%02d" % [e_idx, q_idx]
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if lod_end_m > 0.0:
				mmi.visibility_range_end = lod_end_m
				mmi.visibility_range_end_margin = 0.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			holder.add_child(mmi)

	# V12 Batched Jolt Compound StaticBody3D for MultiMesh Forest Trees (0 extra draw calls, 100% solid trunks & canopies when flying!)
	var is_sak_mm: bool = glb_path.contains("sakura")
	var trunk_unit_shape: CylinderShape3D = CylinderShape3D.new()
	trunk_unit_shape.radius = 0.58 if is_sak_mm else 0.52
	trunk_unit_shape.height = 6.2
	var crown_unit_shape: SphereShape3D = SphereShape3D.new()
	crown_unit_shape.radius = 2.45 if is_sak_mm else 2.30
	var forest_sb: StaticBody3D = StaticBody3D.new()
	forest_sb.name = "ForestJoltCompoundBody"
	var col_idx: int = 0
	for xf_t: Transform3D in transforms:
		# Cover every tree inside the playable 258 m world boundary (plus margin)
		if Vector2(xf_t.origin.x, xf_t.origin.z).length() > 258.0:
			continue
		var sx_f: float = maxf(0.45, xf_t.basis.x.length())
		var sy_f: float = maxf(0.45, xf_t.basis.y.length())
		var sz_f: float = maxf(0.45, xf_t.basis.z.length())
		var s_uni: float = clampf((sx_f + sz_f) * 0.5, 0.55, 2.8)
		var cs_tr: CollisionShape3D = CollisionShape3D.new()
		cs_tr.name = "Tr_%03d" % col_idx
		cs_tr.shape = trunk_unit_shape
		cs_tr.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(s_uni, sy_f, s_uni)), xf_t.origin + Vector3(0.0, 3.1 * sy_f, 0.0))
		forest_sb.add_child(cs_tr)
		var cs_cr: CollisionShape3D = CollisionShape3D.new()
		cs_cr.name = "Cr_%03d" % col_idx
		cs_cr.shape = crown_unit_shape
		cs_cr.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(s_uni, s_uni, s_uni)), xf_t.origin + Vector3(0.0, 6.15 * sy_f, 0.0))
		forest_sb.add_child(cs_cr)
		col_idx += 1
	if col_idx > 0:
		holder.add_child(forest_sb)

	temp_inst.free()
	return holder


static func build_multimesh_glb_understory_shrubs(
	parent: Node3D,
	transforms: Array[Transform3D],
	lod_end_m: float = 460.0
) -> Node3D:
	var ps: PackedScene = load_cached_glb(KIT_OAK_TREE_GLB)
	if ps == null or transforms.is_empty():
		return null
	var temp_inst: Node3D = ps.instantiate() as Node3D
	if temp_inst == null:
		return null
	bind_hierarchy_to_stylized_pbr(temp_inst, "kit_ghibli_oak_shrub_mm", false, false, 0.0, 0.0)
	var entries: Array[Dictionary] = []
	_collect_glb_mesh_surfaces(temp_inst, Transform3D.IDENTITY, entries)

	var holder: Node3D = Node3D.new()
	holder.name = "MultiMeshForest_ghibli_understory_shrubs"
	parent.add_child(holder)

	const GRID_SIDE_S: int = 8
	const GRID_HALF_S: float = 340.0
	const CELL_SPAN_S: float = (GRID_HALF_S * 2.0) / float(GRID_SIDE_S)
	var shrub_buckets: Array[Array] = []
	for _sb: int in range(GRID_SIDE_S * GRID_SIDE_S):
		var empty_s: Array[Transform3D] = []
		shrub_buckets.append(empty_s)
	for xf_item: Transform3D in transforms:
		var gx_s: int = clampi(int(floorf((xf_item.origin.x + GRID_HALF_S) / CELL_SPAN_S)), 0, GRID_SIDE_S - 1)
		var gz_s: int = clampi(int(floorf((xf_item.origin.z + GRID_HALF_S) / CELL_SPAN_S)), 0, GRID_SIDE_S - 1)
		(shrub_buckets[gz_s * GRID_SIDE_S + gx_s] as Array[Transform3D]).append(xf_item)

	for e_idx: int in range(entries.size()):
		var mi_src: MeshInstance3D = entries[e_idx]["mesh_inst"] as MeshInstance3D
		var local_xf: Transform3D = entries[e_idx]["xf"] as Transform3D
		var dup_mesh: Mesh = mi_src.mesh.duplicate() as Mesh
		var aabb: AABB = dup_mesh.get_aabb()
		var crown_floor_y: float = aabb.position.y + aabb.size.y * 0.40
		var shrub_local: Transform3D = Transform3D(
			Basis.IDENTITY.scaled(Vector3(0.68, 0.46, 0.68)),
			Vector3(0.0, -crown_floor_y * 0.46, 0.0)
		) * local_xf
		for s: int in range(dup_mesh.get_surface_count()):
			var smat: Material = mi_src.get_surface_override_material(s)
			if smat == null:
				smat = mi_src.get_active_material(s)
			if smat is ShaderMaterial:
				var f_smat: ShaderMaterial = (smat as ShaderMaterial).duplicate() as ShaderMaterial
				dup_mesh.surface_set_material(s, f_smat)
				_forest_lod_mats.append(f_smat)
				_world_pbr_mats.append(f_smat)
			elif smat != null:
				dup_mesh.surface_set_material(s, smat)

		for q_idx: int in range(GRID_SIDE_S * GRID_SIDE_S):
			var bucket: Array[Transform3D] = shrub_buckets[q_idx] as Array[Transform3D]
			if bucket.is_empty():
				continue
			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = dup_mesh
			mm.instance_count = bucket.size()
			for i: int in range(bucket.size()):
				mm.set_instance_transform(i, bucket[i] * shrub_local)

			var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			mmi.name = "UnderstoryShrubBatch_%02d_C%02d" % [e_idx, q_idx]
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if lod_end_m > 0.0:
				mmi.visibility_range_end = lod_end_m
				mmi.visibility_range_end_margin = 0.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			holder.add_child(mmi)

	temp_inst.free()
	return holder


static func set_forest_glb_lod_cutoff(near_m: float, far_m: float, glb_holders: Array[Node3D], full_vis_end_m: float = 620.0) -> void:
	var use_impostor_lod: bool = (far_m > near_m + 0.5)
	for i: int in range(_forest_lod_mats.size() - 1, -1, -1):
		var sm: ShaderMaterial = _forest_lod_mats[i]
		if sm == null or not is_instance_valid(sm):
			_forest_lod_mats.remove_at(i)
			continue
		sm.set_shader_parameter("impostor_lod_fade_near_m", near_m if use_impostor_lod else 0.0)
		sm.set_shader_parameter("impostor_lod_fade_far_m", far_m if use_impostor_lod else 0.0)

	# When octahedral impostors handle far trees, hardware-cull distant .glb MultiMesh chunks strictly beyond far_m + chunk_half_diag (~66m)
	# with FADE_DISABLED so chunk-center visibility fade NEVER prematurely Bayer-stipples a closer foreground tree before impostors fade in!
	# Exact per-tree handoff is performed per-pixel by impostor_lod_fade_near_m/far_m (122->130m) overlapping solid impostors (114->124m).
	var chunk_end: float = (far_m + 66.0) if use_impostor_lod else full_vis_end_m
	for h: Node3D in glb_holders:
		if h == null or not is_instance_valid(h):
			continue
		for ch: Node in h.get_children():
			if ch is MultiMeshInstance3D:
				var mmi: MultiMeshInstance3D = ch as MultiMeshInstance3D
				mmi.visibility_range_end = chunk_end
				mmi.visibility_range_end_margin = 0.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


static func _load_impostor_meta() -> Dictionary:
	if not _impostor_meta_cache.is_empty():
		return _impostor_meta_cache
	if not FileAccess.file_exists(IMPOSTOR_META_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(IMPOSTOR_META_PATH))
	if parsed is Dictionary:
		_impostor_meta_cache = parsed as Dictionary
	return _impostor_meta_cache


static func build_multimesh_octahedral_impostor_forest(
	parent: Node3D,
	impostor_id: String,
	transforms: Array[Transform3D],
	fade_in_near_m: float = 114.0,
	fade_in_far_m: float = 134.0,
	vis_end_m: float = 720.0,
	always_visible: bool = false,
	aerial_mist: float = 0.0
) -> Node3D:
	if transforms.is_empty() or not ResourceLoader.exists(IMPOSTOR_SHADER_PATH):
		return null
	var meta: Dictionary = _load_impostor_meta()
	var assets_d: Dictionary = meta.get("assets", {}) as Dictionary
	if not assets_d.has(impostor_id):
		return null
	var info: Dictionary = assets_d[impostor_id] as Dictionary
	var alb_path: String = String(info.get("albedo", ""))
	var nrm_path: String = String(info.get("normal", ""))
	if not ResourceLoader.exists(alb_path) or not ResourceLoader.exists(nrm_path):
		return null

	var c_arr: Array = info.get("center", [0.0, 2.5, 0.0]) as Array
	var center_ls: Vector3 = Vector3(float(c_arr[0]), float(c_arr[1]), float(c_arr[2]))
	var rad: float = float(info.get("radius", 3.2))
	var grid_n: float = float(meta.get("grid_n", 8.0))

	var sh: Shader = ResourceLoader.load(IMPOSTOR_SHADER_PATH) as Shader
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("impostor_albedo_tex", ResourceLoader.load(alb_path))
	sm.set_shader_parameter("impostor_normal_tex", ResourceLoader.load(nrm_path))
	sm.set_shader_parameter("grid_n", grid_n)
	sm.set_shader_parameter("impostor_center_ls", center_ls)
	sm.set_shader_parameter("impostor_radius", rad)
	sm.set_shader_parameter("is_sakura_species", impostor_id.contains("sakura"))
	sm.set_shader_parameter("fade_in_near_m", fade_in_near_m)
	sm.set_shader_parameter("fade_in_far_m", fade_in_far_m)
	sm.set_shader_parameter("always_visible_mode", always_visible)
	sm.set_shader_parameter("aerial_mist_amount", aerial_mist)
	_impostor_mats.append(sm)

	var qm: QuadMesh = QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	# Expand QuadMesh local AABB to full bounding sphere so Forward+ hardware frustum culling NEVER pops edge impostors!
	qm.custom_aabb = AABB(center_ls - Vector3.ONE * rad, Vector3.ONE * (rad * 2.0))

	var holder: Node3D = Node3D.new()
	holder.name = "OctahedralImpostors_" + impostor_id + ("_Extra" if always_visible else "")
	parent.add_child(holder)

	# Partition into 4 spatial quadrants for clean frustum culling with tiny draw-call count (<= 4 draws per species!)
	var quad_buckets: Array[Array] = [[], [], [], []]
	for xf: Transform3D in transforms:
		var qx: int = 1 if xf.origin.x >= 0.0 else 0
		var qz: int = 1 if xf.origin.z >= 0.0 else 0
		(quad_buckets[qz * 2 + qx] as Array).append(xf)

	for qi: int in range(4):
		var b_arr: Array = quad_buckets[qi] as Array
		if b_arr.is_empty():
			continue
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = qm
		mm.instance_count = b_arr.size()
		for i: int in range(b_arr.size()):
			mm.set_instance_transform(i, b_arr[i] as Transform3D)

		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.name = "ImpostorBatch_%s_Q%d" % [impostor_id, qi]
		mmi.multimesh = mm
		mmi.material_override = sm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = vis_end_m
		mmi.visibility_range_end_margin = 0.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		holder.add_child(mmi)

	return holder


static var _radial_glow_tex: ImageTexture = null


static func get_radial_glow_particle_texture() -> ImageTexture:
	if _radial_glow_tex != null:
		return _radial_glow_tex
	var sz: int = 64
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half: float = float(sz - 1) * 0.5
	for y: int in range(sz):
		for x: int in range(sz):
			var dx: float = (float(x) - half) / half
			var dy: float = (float(y) - half) / half
			var d: float = sqrt(dx * dx + dy * dy)
			# Strictly 0.0 alpha past r >= 0.92 so 0 rectangular QuadMesh border pixels ever render!
			var core: float = clampf(1.0 - smoothstep(0.08, 0.92, d), 0.0, 1.0)
			var soft_a: float = core * core
			var star_cross: float = exp(-absf(dx) * 8.0) * exp(-absf(dy) * 2.6) + exp(-absf(dy) * 8.0) * exp(-absf(dx) * 2.6)
			var mask_r: float = clampf(1.0 - smoothstep(0.65, 0.92, d), 0.0, 1.0)
			var a: float = clampf((soft_a + star_cross * 0.30) * mask_r, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_radial_glow_tex = ImageTexture.create_from_image(img)
	return _radial_glow_tex


static func make_soft_glow_particle_material(
	col: Color,
	additive: bool = true,
	billboard_particles: bool = true
) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES if billboard_particles else BaseMaterial3D.BILLBOARD_ENABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 1.2
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 1.2
	mat.distance_fade_max_distance = 2.8
	mat.albedo_texture = get_radial_glow_particle_texture()
	mat.albedo_color = col
	return mat
