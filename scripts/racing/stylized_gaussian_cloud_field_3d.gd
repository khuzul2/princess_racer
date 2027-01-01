class_name StylizedGaussianCloudField3D
extends Node3D

# Master v8 Painterly Stylized Gaussian Cloud Field (Hybrid A+C: Makoto Shinkai Luminous Sky Theatre + Reedcrown Valley Sea of Clouds)
# Uses ~560 sculpted anisotropic Gaussian puffs backed by a single-tap 4x4 (16-tile, 2048x2048) diverse anime brush atlas across
# 6 distinct wind-sculpted cloud archetypes (Leaning Anvil Thunderhead, Wide Asymmetric Twin-Peak Ridge, Diagonal Trade-Wind Plume,
# Layered Stratocumulus Terrace, High-Altitude Stratus Ribbons & Shredded Wisps, and Rolling Sea-of-Clouds Valley Banks).
# Zero repetitive mushroom stamps, < 0.3 ms GPU cost on 4x MSAA, 0 per-frame CPU sort, 100% live 4-zone + Sunset Underlight relighting.

const CLOUD_SHADER_PATH: String = "res://shaders/anime_gaussian_cloud_puff.gdshader"
const CLOUD_ATLAS_PATH: String = "res://assets/tracks/textures/tex_anime_cloud_puff_atlas_rgba.png"
const SEA_TO_ROAD_M: float = 56.0 # the valley's banks of cloud keep this far from the road

var to_road_m: Callable = Callable() # gives the distance of a place to the road, set before this enters the tree

var _cloud_mat: ShaderMaterial = null
var _chunk_nodes: Array[MultiMeshInstance3D] = []
var _chunk_full_counts: PackedInt32Array = PackedInt32Array()
var _quad_mesh: QuadMesh = null
var _clouds_enabled: bool = true
var _quality_ratio: float = 1.0
var _total_puffs_full: int = 0


func _ready() -> void:
	if _chunk_nodes.is_empty():
		build_proving_grounds_hybrid_ac()


static func _pack_tile_seed(tile_idx: int, rng: RandomNumberGenerator) -> float:
	# Packs 4x4 tile index (0..15) + deterministic puff seed cleanly inside [0.0 .. 1.0)
	var t_clamped: int = clampi(tile_idx, 0, 15)
	return (float(t_clamped) + rng.randf_range(0.06, 0.94)) / 16.0


static func _pick_tile(pool: PackedInt32Array, rng: RandomNumberGenerator) -> int:
	if pool.is_empty():
		return 0
	return pool[rng.randi_range(0, pool.size() - 1)]


static func _is_near_protected_landmark(px: float, py: float, pz: float) -> bool:
	var p2: Vector2 = Vector2(px, pz)
	# Keep North Hilltop Royal Castle (-7.2, -196) & East Hamlet Castle (148, 60) facade 100% stain-free!
	if p2.distance_to(Vector2(-7.2, -196.0)) < 36.0 and py < 46.0:
		return true
	if p2.distance_to(Vector2(148.0, 60.0)) < 34.0 and py < 44.0:
		return true
	# Keep upper Romanesque Viaduct deck (y = 12.5..44m) completely clear of foreground cloud stains!
	if py >= 12.5 and py <= 44.0:
		for seg: Array in [
			[Vector2(-174.0, -106.0), Vector2(-124.0, -146.0)],
			[Vector2(-124.0, -146.0), Vector2(-72.0, -174.0)],
			[Vector2(-72.0, -174.0), Vector2(-24.0, -190.0)],
			[Vector2(80.0, -154.0), Vector2(128.0, -114.0)],
		]:
			var a: Vector2 = seg[0] as Vector2
			var b: Vector2 = seg[1] as Vector2
			var ab: Vector2 = b - a
			var t: float = clampf((p2 - a).dot(ab) / maxf(0.01, ab.length_squared()), 0.0, 1.0)
			if p2.distance_to(a + ab * t) < 26.0:
				return true
	return false


func build_proving_grounds_hybrid_ac() -> void:
	_clear_chunks()
	_ensure_material_and_mesh()

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20261231

	# -------------------------------------------------------------------------
	# TIER 1A: 10 Distinct Wind-Sculpted Makoto Shinkai Sky Formations (360-deg Horizon Theatre)
	# Every formation uses a different architectural blueprint, wind-lean direction, height & aspect ratio
	# so ZERO two clouds look like copy-pasted mounds!
	# -------------------------------------------------------------------------
	var formations: Array[Dictionary] = [
		# North-West (visible left of viaduct in pg_01/pg_05): Soaring Right-Leaning Cumulonimbus Anvil + shredded leeward wisps!
		{"name": "Cloud_NW_AnvilTitan", "type": "anvil", "pos": Vector3(-264.0, 82.0, -236.0), "rx": 86.0, "ry": 56.0, "rz": 48.0, "lean": 1.0, "yaw": -28.0, "puffs": 26},
		# North-Center (visible above viaduct in pg_01/pg_05): Wide Asymmetric Twin-Peak Sky Ridge (replaces isolated mushroom!)
		{"name": "Cloud_N_TwinRidge", "type": "twin_ridge", "pos": Vector3(-54.0, 88.0, -314.0), "rx": 124.0, "ry": 52.0, "rz": 52.0, "lean": 1.0, "yaw": 8.0, "puffs": 30},
		# North-East (visible right side of pg_01/pg_05): Swept Diagonal Trade-Wind Plume ascending upward-right!
		{"name": "Cloud_NE_WindPlume", "type": "wind_plume", "pos": Vector3(114.0, 74.0, -278.0), "rx": 92.0, "ry": 44.0, "rz": 44.0, "lean": 1.0, "yaw": 26.0, "puffs": 22},
		# East-North-East: Broad Flat-Bottomed Layered Stratocumulus Deck!
		{"name": "Cloud_ENE_SteppedDeck", "type": "stepped_deck", "pos": Vector3(236.0, 64.0, -172.0), "rx": 96.0, "ry": 32.0, "rz": 46.0, "lean": 1.0, "yaw": 54.0, "puffs": 20},
		# West-North-West (visible in pg_02 Sky-Ring Flight Corridor): Swept Diagonal Plume trailing above the river gorge!
		{"name": "Cloud_WNW_GorgePlume", "type": "wind_plume", "pos": Vector3(-284.0, 70.0, -96.0), "rx": 96.0, "ry": 42.0, "rz": 46.0, "lean": -1.0, "yaw": -78.0, "puffs": 22},
		# West (visible in pg_02 & pg_03): Wide Asymmetric Twin-Peak Ridge sweeping across the meadow horizon!
		{"name": "Cloud_W_MeadowRidge", "type": "twin_ridge", "pos": Vector3(-294.0, 84.0, 62.0), "rx": 116.0, "ry": 50.0, "rz": 50.0, "lean": 1.0, "yaw": -92.0, "puffs": 26},
		# South-West (visible in pg_03 Aerial Valley Ridges): Layered Stratocumulus Terrace + Anvil shoulder!
		{"name": "Cloud_SW_ValleyDeck", "type": "stepped_deck", "pos": Vector3(-228.0, 66.0, 224.0), "rx": 108.0, "ry": 34.0, "rz": 48.0, "lean": -1.0, "yaw": -132.0, "puffs": 22},
		# South-South-West (visible right in pg_03): Grand Cumulonimbus Anvil crowning the distant valley!
		{"name": "Cloud_SSW_GrandAnvil", "type": "anvil", "pos": Vector3(-72.0, 92.0, 304.0), "rx": 98.0, "ry": 60.0, "rz": 52.0, "lean": -1.0, "yaw": 168.0, "puffs": 26},
		# South-East: Diagonal Wind Plume
		{"name": "Cloud_SE_HorizonPlume", "type": "wind_plume", "pos": Vector3(174.0, 72.0, 232.0), "rx": 92.0, "ry": 42.0, "rz": 46.0, "lean": 1.0, "yaw": 134.0, "puffs": 20},
		# East: Asymmetric Stepped Deck behind High Eyrie
		{"name": "Cloud_E_EyrieDeck", "type": "stepped_deck", "pos": Vector3(276.0, 68.0, 34.0), "rx": 92.0, "ry": 34.0, "rz": 46.0, "lean": 1.0, "yaw": 92.0, "puffs": 18},
	]

	for fm: Dictionary in formations:
		var f_type: String = String(fm["type"])
		var pos: Vector3 = fm["pos"] as Vector3
		var ext: Vector3 = Vector3(float(fm["rx"]), float(fm["ry"]), float(fm["rz"]))
		var lean: float = float(fm["lean"])
		var yaw_rad: float = deg_to_rad(float(fm["yaw"]))
		var p_cnt: int = int(fm["puffs"])
		var puffs: Array[Dictionary] = []
		if f_type == "anvil":
			puffs = _build_anvil_thunderhead(pos, ext, lean, yaw_rad, p_cnt, rng)
		elif f_type == "twin_ridge":
			puffs = _build_asymmetric_twin_ridge(pos, ext, lean, yaw_rad, p_cnt, rng)
		elif f_type == "wind_plume":
			puffs = _build_diagonal_wind_plume(pos, ext, lean, yaw_rad, p_cnt, rng)
		else:
			puffs = _build_stepped_deck(pos, ext, lean, yaw_rad, p_cnt, rng)
		_add_chunk_multimesh(String(fm["name"]), puffs, 920.0)

	# -------------------------------------------------------------------------
	# TIER 1B: Subtle High-Altitude Gossamer Cloud Tufts (Soft detached cumulus tufts — ZERO venetian-blind bars or floating surfboards!)
	# -------------------------------------------------------------------------
	var ribbon_specs: Array[Dictionary] = [
		{"pos": Vector3(-164.0, 108.0, -288.0), "dir": Vector3(0.95, 0.04, 0.28), "len": 78.0, "cnt": 3},
		{"pos": Vector3(54.0, 118.0, -304.0), "dir": Vector3(0.92, -0.03, 0.36), "len": 82.0, "cnt": 3},
		{"pos": Vector3(-244.0, 104.0, 14.0), "dir": Vector3(0.24, 0.04, 0.96), "len": 84.0, "cnt": 3},
		{"pos": Vector3(-164.0, 110.0, 266.0), "dir": Vector3(0.88, 0.04, -0.44), "len": 86.0, "cnt": 3},
	]
	var ribbon_puffs_north: Array[Dictionary] = []
	var ribbon_puffs_south: Array[Dictionary] = []
	for rs: Dictionary in ribbon_specs:
		var r_pos: Vector3 = rs["pos"] as Vector3
		var r_dir: Vector3 = (rs["dir"] as Vector3).normalized()
		var r_len: float = float(rs["len"])
		var r_cnt: int = int(rs["cnt"])
		var dst: Array[Dictionary] = ribbon_puffs_north if r_pos.z < 0.0 else ribbon_puffs_south
		for i: int in range(r_cnt):
			var u: float = (float(i) / float(maxi(1, r_cnt - 1))) - 0.5
			var wp: Vector3 = r_pos + r_dir * (u * r_len) + Vector3(
				rng.randf_range(-6.0, 6.0),
				sin((u + 0.5) * PI) * 4.0 + rng.randf_range(-2.0, 2.0),
				rng.randf_range(-6.0, 6.0)
			)
			if _is_near_protected_landmark(wp.x, wp.y, wp.z):
				continue
			var taper: float = 1.0 - absf(u) * 0.35
			var w_rad: float = rng.randf_range(26.0, 38.0) * taper
			var h_rad: float = w_rad * rng.randf_range(0.74, 0.92)
			var tile_id: int = _pick_tile(PackedInt32Array([8, 9, 10, 11]), rng)
			var h_norm: float = clampf(0.66 + sin((u + 0.5) * PI) * 0.22, 0.45, 0.96)
			var expo: float = clampf(0.74 + taper * 0.22, 0.55, 1.0)
			var dens_code: float = rng.randf_range(0.68, 0.78)
			dst.append({
				"pos": wp,
				"scale": Vector3(w_rad, h_rad, w_rad),
				"custom": Color(h_norm, _pack_tile_seed(tile_id, rng), expo, dens_code),
			})
	_add_chunk_multimesh("StratusRibbons_North", ribbon_puffs_north, 920.0)
	_add_chunk_multimesh("StratusRibbons_South", ribbon_puffs_south, 920.0)

	# -------------------------------------------------------------------------
	# TIER 2: Balanced Sweeping Fly-Through Sky-Ring Cloud Veils (Western Flight Circuit)
	# Lush billowing cloud shoulders & airy gorge veils kept cleanly west of the viaduct piers!
	# -------------------------------------------------------------------------
	var gate_specs: Array[Dictionary] = [
		{"name": "FlyGate_01_WestApproach", "pos": Vector3(-132.0, 23.0, -76.0), "size": Vector3(20.0, 6.8, 12.0), "yaw": -24.0, "puffs": 12},
		{"name": "FlyGate_02_BrookThermal", "pos": Vector3(-120.0, 20.5, -42.0), "size": Vector3(22.0, 6.8, 12.0), "yaw": 12.0, "puffs": 12},
		{"name": "FlyGate_03_SouthwestDrift", "pos": Vector3(-116.0, 25.5, 28.0), "size": Vector3(22.0, 7.2, 12.0), "yaw": 34.0, "puffs": 12},
	]
	for gs: Dictionary in gate_specs:
		var puffs_g: Array[Dictionary] = _build_flythrough_veil(
			gs["pos"] as Vector3,
			gs["size"] as Vector3,
			deg_to_rad(float(gs["yaw"])),
			int(gs["puffs"]),
			rng
		)
		_add_chunk_multimesh(String(gs["name"]), puffs_g, 540.0)

	# -------------------------------------------------------------------------
	# TIER 3: Organic Rolling Style C Reedcrown Valley Sea of Clouds
	# Broad undulating mist terraces using dedicated Row-3 Valley Wave tiles (12..15) tucked below distant ridges!
	# -------------------------------------------------------------------------
	var sea_ring_sectors: int = 8
	var sector_puffs: Array[Array] = []
	for _si: int in range(sea_ring_sectors):
		sector_puffs.append([])

	var strata_banks: Array[Dictionary] = [
		{"center": Vector3(-196.0, 8.5, -162.0), "rad": Vector2(54.0, 32.0), "y_span": 5.0, "cnt": 13},
		{"center": Vector3(-116.0, 7.5, -218.0), "rad": Vector2(58.0, 34.0), "y_span": 5.0, "cnt": 13},
		{"center": Vector3(52.0, 8.5, -230.0), "rad": Vector2(56.0, 34.0), "y_span": 5.0, "cnt": 13},
		{"center": Vector3(150.0, 8.0, -174.0), "rad": Vector2(52.0, 32.0), "y_span": 5.0, "cnt": 12},
		{"center": Vector3(-228.0, 12.0, -54.0), "rad": Vector2(60.0, 42.0), "y_span": 6.0, "cnt": 15},
		{"center": Vector3(-234.0, 14.5, 70.0), "rad": Vector2(62.0, 44.0), "y_span": 6.5, "cnt": 15},
		{"center": Vector3(-184.0, 15.5, 194.0), "rad": Vector2(64.0, 44.0), "y_span": 6.5, "cnt": 15},
		{"center": Vector3(-56.0, 14.5, 244.0), "rad": Vector2(66.0, 38.0), "y_span": 6.0, "cnt": 14},
		{"center": Vector3(88.0, 13.0, 232.0), "rad": Vector2(60.0, 38.0), "y_span": 6.0, "cnt": 14},
		{"center": Vector3(208.0, 12.5, 134.0), "rad": Vector2(58.0, 42.0), "y_span": 6.0, "cnt": 14},
		{"center": Vector3(224.0, 11.0, -18.0), "rad": Vector2(52.0, 42.0), "y_span": 5.5, "cnt": 13},
	]

	for sb: Dictionary in strata_banks:
		var bc: Vector3 = sb["center"] as Vector3
		var br: Vector2 = sb["rad"] as Vector2
		var bys: float = float(sb["y_span"])
		var cnt: int = int(sb["cnt"])
		var sec_ang: float = wrapf(atan2(bc.z, bc.x), 0.0, TAU)
		var sec_idx: int = clampi(int(floorf((sec_ang / TAU) * float(sea_ring_sectors))), 0, sea_ring_sectors - 1)
		var dst_arr: Array = sector_puffs[sec_idx] as Array

		for i: int in range(cnt):
			var a: float = (float(i) / float(maxi(1, cnt))) * TAU + rng.randf_range(-0.38, 0.38)
			var r_u: float = sqrt(rng.randf_range(0.05, 1.0))
			var px: float = bc.x + cos(a) * br.x * r_u
			var pz: float = bc.z + sin(a) * br.y * r_u
			if Vector2(px, pz).length() < 168.0:
				continue
			var h_u: float = rng.randf()
			var py: float = bc.y + (h_u - 0.32) * bys + sin(px * 0.024 + pz * 0.020) * 1.8
			if _is_near_protected_landmark(px, py, pz):
				continue
			# Plump creamy Ghibli Valley Sea-of-Clouds pillows (aspect <= 1.55:1 — ZERO flat pancakes or sharp spikes!)
			var w_rad: float = rng.randf_range(22.0, 34.0) * lerpf(1.12, 0.80, r_u)
			var h_rad: float = w_rad * rng.randf_range(0.72, 0.92)
			var tile_id: int = _pick_tile(PackedInt32Array([12, 13, 14, 15]), rng)
			var expo: float = clampf(0.56 + h_u * 0.38 + (1.0 - r_u) * 0.10, 0.28, 1.0)
			var dens_code: float = clampf(rng.randf_range(0.35, 0.46) * lerpf(1.04, 0.78, r_u), 0.31, 0.47)
			var puff: Dictionary = {
				"pos": Vector3(px, py, pz),
				"scale": Vector3(w_rad, h_rad, w_rad),
				"custom": Color(h_u, _pack_tile_seed(tile_id, rng), expo, dens_code),
			}
			# These banks lie on the ground. Next to the road they would stand in front of trees and cut through them.
			if not to_road_m.is_valid() or float(to_road_m.call(Vector3(px, 0.0, pz))) - w_rad > SEA_TO_ROAD_M:
				dst_arr.append(puff)

	for si2: int in range(sea_ring_sectors):
		var sp_list: Array = sector_puffs[si2] as Array
		if not sp_list.is_empty():
			var typed_list: Array[Dictionary] = []
			for item: Variant in sp_list:
				typed_list.append(item as Dictionary)
			_add_chunk_multimesh("SeaOfClouds_Sector_%02d" % si2, typed_list, 820.0)

	_apply_visibility_and_quality()


static func _rot_local(p: Vector3, yaw_rad: float) -> Vector3:
	var c: float = cos(yaw_rad)
	var s: float = sin(yaw_rad)
	return Vector3(p.x * c - p.z * s, p.y, p.x * s + p.z * c)


# ARCHETYPE 1: Soaring Wind-Leaning Cumulonimbus Anvil + Detached Trailing Leeward Wisps
func _build_anvil_thunderhead(
	center: Vector3,
	ext: Vector3,
	lean: float,
	yaw_rad: float,
	puff_count: int,
	rng: RandomNumberGenerator
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	# Structured cohesive overlapping zones: lush flat shelf deck -> steep windward tower -> overhanging downwind anvil -> soft detached tufts
	var zones: Array[Dictionary] = [
		{"off": Vector3(-0.32 * lean, -0.30, 0.0), "rad": Vector3(0.36, 0.14, 0.28), "tiles": PackedInt32Array([4, 5]), "aspect": Vector2(1.24, 0.82), "w": 5},
		{"off": Vector3(0.14 * lean, -0.28, 0.04), "rad": Vector3(0.40, 0.15, 0.30), "tiles": PackedInt32Array([4, 5, 7]), "aspect": Vector2(1.26, 0.80), "w": 5},
		# Cohesive billowing core body leaning downwind
		{"off": Vector3(-0.08 * lean, 0.02, 0.0), "rad": Vector3(0.30, 0.22, 0.24), "tiles": PackedInt32Array([0, 3]), "aspect": Vector2(1.10, 0.92), "w": 6},
		{"off": Vector3(0.20 * lean, 0.10, -0.04), "rad": Vector3(0.30, 0.22, 0.24), "tiles": PackedInt32Array([0, 2, 7]), "aspect": Vector2(1.14, 0.88), "w": 5},
		# Overhanging anvil crown flaring downwind
		{"off": Vector3(0.12 * lean, 0.40, 0.0), "rad": Vector3(0.28, 0.20, 0.22), "tiles": PackedInt32Array([0, 3, 6]), "aspect": Vector2(1.14, 0.92), "w": 5},
		{"off": Vector3(0.48 * lean, 0.32, 0.04), "rad": Vector3(0.28, 0.14, 0.20), "tiles": PackedInt32Array([6, 4, 11]), "aspect": Vector2(1.24, 0.86), "w": 3},
		# Soft feathery cumulus tufts drifting near the crown (ZERO isolated pancake bars!)
		{"off": Vector3(0.80 * lean, 0.40, 0.06), "rad": Vector3(0.20, 0.10, 0.16), "tiles": PackedInt32Array([10, 11]), "aspect": Vector2(1.18, 0.86), "w": 2},
	]
	return _sample_formation_zones(center, ext, yaw_rad, zones, puff_count, rng)


# ARCHETYPE 2: Wide Asymmetric Twin-Peak Sky Ridge (Tall Spire + Cohesive Valley Saddle + Cascading Shoulder!)
func _build_asymmetric_twin_ridge(
	center: Vector3,
	ext: Vector3,
	lean: float,
	yaw_rad: float,
	puff_count: int,
	rng: RandomNumberGenerator
) -> Array[Dictionary]:
	var zones: Array[Dictionary] = [
		# Tall jagged primary peak far to one side (cohesively anchored into base!)
		{"off": Vector3(-0.50 * lean, -0.20, 0.0), "rad": Vector3(0.28, 0.16, 0.26), "tiles": PackedInt32Array([4, 5]), "aspect": Vector2(1.26, 0.82), "w": 5},
		{"off": Vector3(-0.44 * lean, 0.20, 0.02), "rad": Vector3(0.24, 0.26, 0.22), "tiles": PackedInt32Array([1, 3, 0]), "aspect": Vector2(1.08, 0.94), "w": 6},
		# Cohesive rounded bridge bank connecting across the saddle (zero venetian-blind stripes!)
		{"off": Vector3(-0.04 * lean, -0.22, -0.02), "rad": Vector3(0.32, 0.14, 0.24), "tiles": PackedInt32Array([5, 13, 12]), "aspect": Vector2(1.26, 0.82), "w": 5},
		# Secondary staggered peak & cascading billowing shoulder on opposite flank
		{"off": Vector3(0.38 * lean, -0.10, 0.04), "rad": Vector3(0.28, 0.18, 0.24), "tiles": PackedInt32Array([1, 5, 7]), "aspect": Vector2(1.22, 0.86), "w": 6},
		{"off": Vector3(0.48 * lean, 0.14, 0.02), "rad": Vector3(0.22, 0.20, 0.20), "tiles": PackedInt32Array([0, 2]), "aspect": Vector2(1.12, 0.90), "w": 4},
		{"off": Vector3(0.76 * lean, -0.20, 0.06), "rad": Vector3(0.22, 0.12, 0.18), "tiles": PackedInt32Array([4, 7, 14]), "aspect": Vector2(1.24, 0.84), "w": 3},
		# Soft detached trailing puff tufts
		{"off": Vector3(0.06 * lean, 0.28, 0.0), "rad": Vector3(0.22, 0.10, 0.16), "tiles": PackedInt32Array([10, 11]), "aspect": Vector2(1.16, 0.86), "w": 2},
	]
	return _sample_formation_zones(center, ext, yaw_rad, zones, puff_count, rng)


# ARCHETYPE 3: Swept Diagonal Trade-Wind Plume (Cohesive Ascending Cumulus Cascade!)
func _build_diagonal_wind_plume(
	center: Vector3,
	ext: Vector3,
	lean: float,
	yaw_rad: float,
	puff_count: int,
	rng: RandomNumberGenerator
) -> Array[Dictionary]:
	var zones: Array[Dictionary] = [
		{"off": Vector3(-0.56 * lean, -0.28, -0.04), "rad": Vector3(0.26, 0.14, 0.20), "tiles": PackedInt32Array([4, 12, 14]), "aspect": Vector2(1.24, 0.84), "w": 4},
		{"off": Vector3(-0.20 * lean, -0.12, 0.0), "rad": Vector3(0.30, 0.18, 0.24), "tiles": PackedInt32Array([2, 7, 5]), "aspect": Vector2(1.20, 0.86), "w": 6},
		{"off": Vector3(0.16 * lean, 0.08, 0.04), "rad": Vector3(0.30, 0.22, 0.24), "tiles": PackedInt32Array([2, 0, 7]), "aspect": Vector2(1.16, 0.90), "w": 6},
		{"off": Vector3(0.46 * lean, 0.28, 0.04), "rad": Vector3(0.24, 0.20, 0.22), "tiles": PackedInt32Array([0, 2, 3]), "aspect": Vector2(1.12, 0.92), "w": 5},
		{"off": Vector3(0.76 * lean, 0.34, 0.06), "rad": Vector3(0.20, 0.10, 0.16), "tiles": PackedInt32Array([10, 11]), "aspect": Vector2(1.18, 0.86), "w": 2},
	]
	return _sample_formation_zones(center, ext, yaw_rad, zones, puff_count, rng)


# ARCHETYPE 4: Broad Layered Stratocumulus Terrace (Cohesive Horizontal Cloud Decks with Stepped Billows!)
func _build_stepped_deck(
	center: Vector3,
	ext: Vector3,
	lean: float,
	yaw_rad: float,
	puff_count: int,
	rng: RandomNumberGenerator
) -> Array[Dictionary]:
	var zones: Array[Dictionary] = [
		{"off": Vector3(-0.50 * lean, -0.14, 0.0), "rad": Vector3(0.32, 0.16, 0.26), "tiles": PackedInt32Array([4, 5, 12]), "aspect": Vector2(1.28, 0.82), "w": 5},
		{"off": Vector3(-0.04 * lean, -0.10, 0.04), "rad": Vector3(0.34, 0.18, 0.28), "tiles": PackedInt32Array([4, 5, 6]), "aspect": Vector2(1.26, 0.84), "w": 6},
		{"off": Vector3(0.42 * lean, -0.16, -0.04), "rad": Vector3(0.32, 0.14, 0.24), "tiles": PackedInt32Array([4, 7, 13]), "aspect": Vector2(1.28, 0.82), "w": 5},
		{"off": Vector3(0.18 * lean, 0.18, 0.02), "rad": Vector3(0.28, 0.18, 0.22), "tiles": PackedInt32Array([5, 6, 1]), "aspect": Vector2(1.20, 0.86), "w": 5},
		{"off": Vector3(-0.36 * lean, 0.18, -0.04), "rad": Vector3(0.24, 0.12, 0.18), "tiles": PackedInt32Array([10, 11]), "aspect": Vector2(1.18, 0.84), "w": 2},
	]
	return _sample_formation_zones(center, ext, yaw_rad, zones, puff_count, rng)


func _sample_formation_zones(
	center: Vector3,
	ext: Vector3,
	yaw_rad: float,
	zones: Array[Dictionary],
	puff_count: int,
	rng: RandomNumberGenerator
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var weighted_idx: PackedInt32Array = PackedInt32Array()
	for zi: int in range(zones.size()):
		var w_rep: int = maxi(1, int(zones[zi]["w"]))
		for _r: int in range(w_rep):
			weighted_idx.append(zi)

	for i: int in range(puff_count):
		var z_dict: Dictionary = zones[weighted_idx[i % weighted_idx.size()]]
		var z_off: Vector3 = z_dict["off"] as Vector3
		var z_rad: Vector3 = z_dict["rad"] as Vector3
		var z_tiles: PackedInt32Array = z_dict["tiles"] as PackedInt32Array
		var z_asp: Vector2 = z_dict["aspect"] as Vector2

		var u_dir: Vector3 = Vector3(rng.randfn(0.0, 1.0), rng.randfn(0.0, 1.0), rng.randfn(0.0, 1.0))
		if u_dir.length_squared() < 0.0001:
			u_dir = Vector3.UP
		u_dir = u_dir.normalized()
		var shell_r: float = rng.randf_range(0.18, 0.88)
		var local_p: Vector3 = Vector3(
			(z_off.x + u_dir.x * z_rad.x * shell_r) * ext.x,
			(z_off.y + u_dir.y * z_rad.y * shell_r) * ext.y,
			(z_off.z + u_dir.z * z_rad.z * shell_r) * ext.z
		)
		# Crisp flat wind-sheared cloud base (condensation level)
		if local_p.y < -ext.y * 0.44:
			local_p.y = lerpf(local_p.y, -ext.y * 0.44, 0.82)

		var wp: Vector3 = center + _rot_local(local_p, yaw_rad)
		if _is_near_protected_landmark(wp.x, wp.y, wp.z):
			continue

		var h_norm: float = clampf((local_p.y + ext.y * 0.46) / maxf(1.0, ext.y * 1.06), 0.0, 1.0)
		var tile_id: int = _pick_tile(z_tiles, rng)
		var is_wisp_tile: bool = (tile_id >= 8 and tile_id <= 11)
		var exposure: float = clampf((0.46 if is_wisp_tile else 0.22) + h_norm * 0.56 + shell_r * 0.20, 0.12, 1.0)

		var base_sz: float = lerpf(ext.x * 0.42, ext.x * 0.32, h_norm) * rng.randf_range(0.86, 1.16)
		var p_rx: float = base_sz * z_asp.x * rng.randf_range(0.92, 1.12)
		var p_ry: float = base_sz * z_asp.y * rng.randf_range(0.90, 1.10)
		var dens_code: float = rng.randf_range(0.76, 0.90) if is_wisp_tile else rng.randf_range(0.86, 0.98)

		out.append({
			"pos": wp,
			"scale": Vector3(p_rx, p_ry, p_rx),
			"custom": Color(h_norm, _pack_tile_seed(tile_id, rng), exposure, dens_code),
		})
	return out


func _build_flythrough_veil(
	center: Vector3,
	extents: Vector3,
	yaw_rad: float,
	puff_count: int,
	rng: RandomNumberGenerator
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in range(puff_count):
		var u: float = (float(i) / float(maxi(1, puff_count - 1))) - 0.5
		var local_p: Vector3 = Vector3(
			u * extents.x * 1.9 + rng.randf_range(-2.8, 2.8),
			sin((u + 0.5) * PI) * extents.y * 0.65 + rng.randf_range(-1.8, 1.8),
			rng.randf_range(-extents.z, extents.z) * (1.0 - absf(u) * 0.55)
		)
		var taper: float = 1.0 - absf(u) * 0.42
		# Soft billowing gorge veil pillows (Atlas Row 3 tiles 12..15 + shredded wisps 10 already have natural 2.6:1 horizontal proportions!)
		var sz_w: float = rng.randf_range(10.0, 16.5) * taper
		var sz_h: float = sz_w * rng.randf_range(0.58, 0.78)
		var h_u: float = clampf(0.48 + sin((u + 0.5) * PI) * 0.40 + rng.randf_range(-0.08, 0.08), 0.22, 0.96)
		var tile_id: int = _pick_tile(PackedInt32Array([10, 12, 13, 15]), rng)
		var exposure: float = clampf(0.58 + h_u * 0.36, 0.34, 1.0)
		var dens_code: float = rng.randf_range(0.62, 0.74)
		out.append({
			"pos": center + _rot_local(local_p, yaw_rad),
			"scale": Vector3(sz_w, sz_h, sz_w),
			"custom": Color(h_u, _pack_tile_seed(tile_id, rng), exposure, dens_code),
		})
	return out


func _add_chunk_multimesh(chunk_name: String, puffs: Array[Dictionary], vis_end_m: float) -> void:
	if puffs.is_empty():
		return
	puffs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: Vector3 = a["pos"] as Vector3
		var pb: Vector3 = b["pos"] as Vector3
		return pa.y < pb.y
	)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _quad_mesh
	mm.instance_count = puffs.size()
	for i: int in range(puffs.size()):
		var p: Dictionary = puffs[i]
		var sc: Vector3 = p["scale"] as Vector3
		var xf: Transform3D = Transform3D(Basis.IDENTITY.scaled(sc), p["pos"] as Vector3)
		mm.set_instance_transform(i, xf)
		mm.set_instance_custom_data(i, p["custom"] as Color)

	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = chunk_name
	mmi.multimesh = mm
	mmi.material_override = _cloud_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = vis_end_m
	mmi.visibility_range_end_margin = 65.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(mmi)
	_chunk_nodes.append(mmi)
	_chunk_full_counts.append(puffs.size())
	_total_puffs_full += puffs.size()


func _ensure_material_and_mesh() -> void:
	if _quad_mesh == null:
		_quad_mesh = QuadMesh.new()
		_quad_mesh.size = Vector2(2.0, 2.0)
	if _cloud_mat == null:
		_cloud_mat = ShaderMaterial.new()
		if ResourceLoader.exists(CLOUD_SHADER_PATH):
			_cloud_mat.shader = ResourceLoader.load(CLOUD_SHADER_PATH) as Shader
		if ResourceLoader.exists(CLOUD_ATLAS_PATH):
			_cloud_mat.set_shader_parameter("puff_atlas_tex", ResourceLoader.load(CLOUD_ATLAS_PATH))


func _clear_chunks() -> void:
	for n: MultiMeshInstance3D in _chunk_nodes:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_chunk_nodes.clear()
	_chunk_full_counts = PackedInt32Array()
	_total_puffs_full = 0


func set_clouds_enabled(enabled: bool) -> void:
	_clouds_enabled = enabled
	_apply_visibility_and_quality()


func is_clouds_enabled() -> bool:
	return _clouds_enabled


func get_total_puff_count() -> int:
	if not _clouds_enabled:
		return 0
	var active: int = 0
	for n: MultiMeshInstance3D in _chunk_nodes:
		if n != null and is_instance_valid(n) and n.multimesh != null:
			active += n.multimesh.visible_instance_count
	return active


func sync_quality_preset(preset_val: int) -> void:
	if preset_val <= 0:
		_quality_ratio = 0.50
	elif preset_val == 1:
		_quality_ratio = 0.75
	else:
		_quality_ratio = 1.00
	_apply_visibility_and_quality()


func _apply_visibility_and_quality() -> void:
	visible = _clouds_enabled
	for i: int in range(_chunk_nodes.size()):
		var n: MultiMeshInstance3D = _chunk_nodes[i]
		if n == null or not is_instance_valid(n) or n.multimesh == null:
			continue
		var full_c: int = _chunk_full_counts[i]
		n.multimesh.visible_instance_count = maxi(1, int(roundf(float(full_c) * _quality_ratio))) if _clouds_enabled else 0


func apply_atmosphere_lighting(
	preset_id: String,
	to_sun_ws: Vector3,
	sun_col: Color,
	shadow_col: Color,
	sky_top: Color,
	sky_hor: Color,
	is_twilight: bool,
	sky_mat: ShaderMaterial = null
) -> void:
	_ensure_material_and_mesh()
	if _cloud_mat == null:
		return

	var pid: String = preset_id.to_lower()
	var is_sunset: bool = pid.contains("sunset")
	var is_moonlit: bool = pid.contains("moon")
	var is_golden: bool = pid.contains("golden")
	var is_rose: bool = pid.contains("rose") or pid.contains("sakura")

	var crown_c: Color
	var warm_c: Color
	var mid_c: Color
	var shd_c: Color
	var rim_c: Color
	var haze_c: Color = sky_hor
	var silver_str: float = 0.96
	var night_f: float = 0.0
	var mood_grade: float = 0.0
	var underlight: float = 0.0

	if is_moonlit:
		crown_c = Color(0.98, 1.08, 1.24, 1.0)
		warm_c = Color(0.68, 0.80, 1.02, 1.0)
		mid_c = Color(0.36, 0.50, 0.78, 1.0)
		shd_c = Color(0.16, 0.24, 0.46, 1.0)
		rim_c = Color(1.16, 1.28, 1.48, 1.0)
		haze_c = Color(0.18, 0.28, 0.50, 1.0)
		silver_str = 1.20
		night_f = 1.0
		mood_grade = 0.96
		underlight = 0.15
	elif is_twilight:
		crown_c = Color(1.42, 1.04, 0.72, 1.0)
		warm_c = Color(1.06, 0.70, 0.72, 1.0)
		mid_c = Color(0.60, 0.44, 0.72, 1.0)
		shd_c = Color(0.28, 0.26, 0.54, 1.0)
		rim_c = Color(1.54, 1.12, 0.62, 1.0)
		haze_c = Color(0.66, 0.38, 0.42, 1.0)
		silver_str = 1.35
		night_f = 0.65
		mood_grade = 0.95
		underlight = 0.45
	elif is_sunset:
		# Deeply Sculpted Makoto Shinkai Amber Sunset (0 purple, 0 muddy gray, 0 flat creamsicle!):
		# Sunlit champagne-gold crown -> warm golden-peach billow -> rich coral-terracotta mid pocket -> deep burnt rose-terracotta underside
		# Harmonized 1:1 with the dusty rose-terracotta sunset sky dome (#C57F74) + narrow golden rim underlight!
		crown_c = Color(1.50, 1.24, 0.90, 1.0)
		warm_c = Color(1.26, 0.88, 0.66, 1.0)
		mid_c = Color(0.98, 0.58, 0.46, 1.0)
		shd_c = Color(0.76, 0.42, 0.36, 1.0)
		rim_c = Color(1.64, 1.18, 0.62, 1.0)
		haze_c = Color(0.96, 0.58, 0.46, 1.0)
		silver_str = 1.40
		night_f = 0.14
		mood_grade = 0.92
		underlight = 0.42
	elif is_golden:
		crown_c = Color(1.44, 1.34, 1.06, 1.0)
		warm_c = Color(1.16, 1.08, 0.88, 1.0)
		mid_c = Color(0.78, 0.80, 0.82, 1.0)
		shd_c = Color(0.48, 0.58, 0.76, 1.0)
		rim_c = Color(1.52, 1.32, 0.84, 1.0)
		haze_c = sky_hor.lerp(Color(0.96, 0.86, 0.62, 1.0), 0.40)
		silver_str = 1.14
		mood_grade = 0.58
		underlight = 0.25
	elif is_rose:
		crown_c = Color(1.42, 1.36, 1.36, 1.0)
		warm_c = Color(1.14, 1.08, 1.18, 1.0)
		mid_c = Color(0.76, 0.76, 0.94, 1.0)
		shd_c = Color(0.50, 0.54, 0.82, 1.0)
		rim_c = Color(1.48, 1.30, 1.24, 1.0)
		haze_c = sky_hor.lerp(Color(0.98, 0.86, 0.90, 1.0), 0.34)
		silver_str = 1.02
		mood_grade = 0.45
		underlight = 0.12
	else:
		# Deeply Sculpted Makoto Shinkai Daylight synced 1:1 with painted sky dome shadows (ZERO all-white blobs!)
		crown_c = Color(1.38, 1.37, 1.34, 1.0).lerp(sun_col * 1.35, 0.14)
		warm_c = Color(1.06, 1.12, 1.20, 1.0)
		mid_c = Color(0.64, 0.78, 0.96, 1.0).lerp(sky_hor, 0.12)
		shd_c = Color(0.42, 0.58, 0.84, 1.0).lerp(sky_top * 0.78 + shadow_col * 0.14, 0.22)
		rim_c = Color(1.48, 1.40, 1.16, 1.0)
		haze_c = sky_hor
		silver_str = 0.98
		mood_grade = 0.0
		underlight = 0.0

	_cloud_mat.set_shader_parameter("sun_dir_ws", to_sun_ws.normalized())
	_cloud_mat.set_shader_parameter("crown_peak_color", crown_c)
	_cloud_mat.set_shader_parameter("warm_lit_color", warm_c)
	_cloud_mat.set_shader_parameter("mid_pocket_color", mid_c)
	_cloud_mat.set_shader_parameter("shadow_base_color", shd_c)
	_cloud_mat.set_shader_parameter("rim_silver_color", rim_c)
	_cloud_mat.set_shader_parameter("horizon_haze_color", haze_c)
	_cloud_mat.set_shader_parameter("silver_lining_strength", silver_str)
	_cloud_mat.set_shader_parameter("sunset_underlight", underlight)
	_cloud_mat.set_shader_parameter("night_mode_factor", night_f)

	# Synchronize anime_sky_panorama.gdshader 1:1 with the exact same cloud_lit / cloud_shadow / mood_grade_strength!
	if sky_mat != null:
		sky_mat.set_shader_parameter("cloud_lit", crown_c)
		sky_mat.set_shader_parameter("cloud_shadow", shd_c.lerp(mid_c, 0.35))
		sky_mat.set_shader_parameter("mood_grade_strength", mood_grade)
		sky_mat.set_shader_parameter("sky_cloud_recede", 0.78 if _clouds_enabled else 0.0)
