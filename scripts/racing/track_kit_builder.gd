class_name TrackKitBuilder
extends RefCounted

# Shared Reusable Sculpted 3D .glb Track & Village Kit Factory (Royal Proving Grounds V3 & Tracks G1-G3 / S1-S3).
# Binds 100% of world architecture, cottages, stalls, bridges, arches, retaining walls, floral streetlamps,
# pedestal urns, boulders, and trees to stylized_pbr_environment.gdshader (Infinity Nikki Stylized Disney-PBR:
# full Forward+ SSAO/SSIL/ReflectionProbe/VolumetricFog GI + 2K triplanar stone/timber micro-detail normals + ZERO cartoon world outlines!).

const ENV_PBR_SHADER_PATH: String = "res://shaders/stylized_pbr_environment.gdshader"
const UBER_SHADER_PATH: String = "res://shaders/anime_toon_uber.gdshader"
const OUTLINE_SHADER_PATH: String = "res://shaders/anime_toon_outline.gdshader"
const FOLIAGE_SHADER_PATH: String = "res://shaders/anime_foliage_wind.gdshader"

const TEX_DETAIL_STONE_NRM: String = "res://assets/tracks/textures/tex_detail_stone_plaster_normal.png"
const TEX_DETAIL_STONE_ORM: String = "res://assets/tracks/textures/tex_detail_stone_plaster_orm.png"
const TEX_DETAIL_WOOD_NRM: String = "res://assets/tracks/textures/tex_detail_wood_tile_normal.png"
const TEX_DETAIL_WOOD_ORM: String = "res://assets/tracks/textures/tex_detail_wood_tile_orm.png"
const TEX_KOMOREBI_GOBO: String = "res://assets/tracks/textures/tex_komorebi_canopy_gobo.png"
const TEX_CANOPY_ATLAS: String = "res://assets/tracks/textures/tex_canopy_foliage_atlas_rgba.png"
const TEX_CANOPY_NORMAL: String = "res://assets/tracks/textures/tex_canopy_foliage_normal.png"
const TEX_PH_FOLIAGE_ATLAS: String = "res://assets/tracks/textures/tex_ph_foliage_meadow_atlas_rgba.png"
const TEX_PH_MOSS_LIMESTONE_ALB: String = "res://assets/tracks/textures/tex_ph_moss_limestone_albedo.png"
const TEX_PH_MOSS_LIMESTONE_NRM: String = "res://assets/tracks/textures/tex_ph_moss_limestone_normal.png"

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
const KIT_RIVER_BOULDERS_GLB: String = "res://assets/tracks/kit/kit_mossy_river_boulders.glb" # for the menus
const RIVER_BOULDERS: Array[String] = [ # for the brook
	"res://assets/tracks/kit/kit_river_boulders_1.glb",
	"res://assets/tracks/kit/kit_river_boulders_2.glb",
	"res://assets/tracks/kit/kit_river_boulders_3.glb",
]
const RIVER_BOULDER_TOPS: Array[float] = [1.42, 0.98, 0.99] # how high they rise above their origin; they reach 0.5 m below it
const KIT_ROYAL_VIADUCT_GLB: String = "res://assets/tracks/kit/kit_royal_viaduct_arch.glb"
const KIT_ROYAL_VIADUCT_TOWER_GLB: String = "res://assets/tracks/kit/kit_royal_viaduct_tower.glb"
const KIT_CELESTIAL_SPIRE_GLB: String = "res://assets/tracks/kit/kit_celestial_sky_spire.glb"
const KIT_CLIFF_BUTTRESS_GLB: String = "res://assets/tracks/kit/kit_cliff_rock_buttress.glb"
const KIT_EYRIE_CLIFF_GLB: String = "res://assets/tracks/kit/kit_eyrie_cliff.glb"
const KIT_EYRIE_TERRACE_GLB: String = "res://assets/tracks/kit/kit_eyrie_terrace.glb"
const KIT_COURTYARD_FOUNTAIN_GLB: String = "res://assets/tracks/kit/kit_courtyard_floral_fountain.glb"
const KIT_FLORAL_PERGOLA_GLB: String = "res://assets/tracks/kit/kit_floral_pergola_arch.glb"
const KIT_PH_CLOVER_PATCH_GLB: String = "res://assets/tracks/kit/kit_ph_clover_meadow_patch.glb"
const KIT_PH_MOSS_BOULDER_A_GLB: String = "res://assets/tracks/kit/kit_ph_moss_limestone_boulder_a.glb"
const KIT_PH_MOSS_BOULDER_B_GLB: String = "res://assets/tracks/kit/kit_ph_moss_limestone_boulder_b.glb"
const DUMMY_SCARECROW_GLB: String = "res://assets/mobs_and_obstacles/dummy_scarecrow_knight.glb"
const PROP_BULLSEYE_GLB: String = "res://assets/mobs_and_obstacles/prop_bullseye_barricade.glb"
const KIT_ARMORY_RACK_GLB: String = "res://assets/tracks/kit/kit_royal_wooden_armory_rack.glb"
const KIT_ARCHERY_BULLSEYE_GLB: String = "res://assets/tracks/kit/kit_royal_archery_bullseye.glb"

# Canonical Royal Equestrian Estate Palette Accents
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
static var _sightline_focus: Vector3 = Vector3.INF
static var _world_pbr_mats: Array[ShaderMaterial] = []
static var painted_landscape: PaintedLandscape = null # plants its own trees and hedges instead of those of the kit


static func clear_caches() -> void:
	_mat_cache.clear()
	_scene_cache.clear()
	_collider_cache.clear()
	_sightline_mats.clear()
	_sightline_focus = Vector3.INF
	_world_pbr_mats.clear()
	painted_landscape = null
	PaintedLook.forget_all()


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
	var stand_in: Node3D = painted_landscape.stand_in_for(glb_path) if painted_landscape != null else null
	if stand_in != null:
		stand_in.position = pos
		stand_in.rotation_degrees = rot_deg
		stand_in.scale = scale_vec
		if parent != null:
			parent.add_child(stand_in, true) # with a name that a check can read
		return stand_in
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
	var painted: ShaderMaterial = PaintedLook.stone_of(key, albedo_tex) if painted_landscape != null else null
	if painted != null:
		return painted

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
	if painted_landscape != null:
		return PaintedLook.vines()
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
	var sm: ShaderMaterial = PaintedLook.make_ground("anime_track_road.gdshader", {"is_bridge_cobble_deck": true})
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
	var leaf_shadows: float = 0.06 if is_twilight else clampf(dapple * 0.52 + 0.10, 0.14, 0.36)
	if painted_landscape != null:
		leaf_shadows = 0.0 # the picture of leaf shadows makes blotches on painted stone, and the painted trees cast real ones
	for i: int in range(_world_pbr_mats.size() - 1, -1, -1):
		var sm: ShaderMaterial = _world_pbr_mats[i]
		if sm == null or not is_instance_valid(sm):
			_world_pbr_mats.remove_at(i)
			continue
		sm.set_shader_parameter("shadow_chroma_floor", shadow_col)
		sm.set_shader_parameter("komorebi_strength", leaf_shadows)
		sm.set_shader_parameter("sun_dir_ws", sun_fwd_ws)
		sm.set_shader_parameter("aerial_mist_color", mist_c)
		if sm.has_meta("base_lantern_glow"):
			var blg: float = float(sm.get_meta("base_lantern_glow"))
			sm.set_shader_parameter("emissive_lantern_boost", blg * (1.75 if is_twilight else 0.85))
		if sm.has_meta("aerial_mist_blend"):
			var mb: float = float(sm.get_meta("aerial_mist_blend"))
			sm.set_shader_parameter("aerial_mist_amount", mb * 0.46)


static func apply_aerial_perspective_to_hierarchy(root: Node, mist_blend: float = 0.36) -> void:
	if root is MeshInstance3D:
		var mi: MeshInstance3D = root as MeshInstance3D
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_surface_override_material(s)
				if mat is ShaderMaterial and not PaintedLook.owns(mat): # painted stone takes the haze of the landscape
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
	if player_focus_ws.is_equal_approx(_sightline_focus):
		return
	_sightline_focus = player_focus_ws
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
	parent.add_child(body, true)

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
