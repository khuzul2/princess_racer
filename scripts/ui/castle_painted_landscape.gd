class_name CastlePaintedLandscape
extends Node3D

## Builds the living English countryside around the Castle Cottage using the exact
## painted landscape system of the Royal Proving Grounds (PaintedLook, PaintedFlora,
## painted_grass.gdshader, painted_marks.gdshader, painted_mountains.gdshader),
## plus ploughed rows, a gently swaying golden wheat field, hedgerows, dirt lane,
## and reserved open grassy rectangles inside & outside the walls for future animals.

const COMPOUND_CX: float = 0.0
const COMPOUND_CY_BL: float = -0.5 # Blender Y -> Godot Z = +0.5
const WALL_RX: float = 14.5
const WALL_RY: float = 13.0

const TERRAIN_HALF_M: float = 265.0
const TERRAIN_GRID_N: int = 180
const MAP_SIDE: int = 256
const GRASS_FIELD_M: float = 20.0
const GRASS_TO_M: float = 64.0
const MARKS_FIELD_M: float = 55.0

const DAY_AIR: Vector3 = Vector3(0.319, 0.571, 0.888)

## Reserved obstacle-free grassy rectangles (Godot world XZ: Rect2(x_min, z_min, width_x, depth_z))
## where goats, sheep and hens can later wander cleanly without hitting walls, plots, trees or bushes.
const ANIMAL_ZONES: Array[Dictionary] = [
	{"id": "inner_west_lawn", "side": "inside", "rect": Rect2(-6.8, 2.8, 4.2, 3.4), "animals": "hens"},
	{"id": "inner_east_lawn", "side": "inside", "rect": Rect2(3.2, 2.8, 3.3, 3.2), "animals": "hens"},
	{"id": "inner_south_east_green", "side": "inside", "rect": Rect2(7.5, 6.2, 2.7, 2.4), "animals": "hens / goats"},
	{"id": "outer_east_pasture", "side": "outside", "rect": Rect2(15.8, -1.5, 9.2, 13.0), "animals": "sheep / goats"},
	{"id": "outer_front_right_meadow", "side": "outside", "rect": Rect2(4.5, 15.2, 12.0, 7.3), "animals": "sheep / goats"},
	{"id": "outer_front_left_meadow", "side": "outside", "rect": Rect2(-16.0, 15.2, 10.5, 6.8), "animals": "goats / sheep / hens"},
	{"id": "outer_west_paddock", "side": "outside", "rect": Rect2(-24.5, -11.5, 7.7, 7.5), "animals": "goats / sheep"},
]

## Palette tints for painted landscape across all 9 lighting moods.
## Tuned so Sunset keeps crisp cool-blue shadows while Moonlit Night stays readable & silver-lit!
const CASTLE_MOOD_TINTS: Dictionary = {
	"meadowbrook_pavilion": [Vector3(1.0, 1.0, 1.0), Vector3(1.0, 1.0, 1.0)],
	"celestial_eyrie": [Vector3(0.97, 1.00, 1.06), Vector3(0.92, 0.98, 1.12)],
	"royal_rose_garden": [Vector3(1.05, 0.97, 0.95), Vector3(1.04, 0.92, 1.05)],
	"sakura_komorebi": [Vector3(1.04, 0.96, 1.01), Vector3(1.00, 0.90, 1.12)],
	"royal_atelier": [Vector3(1.04, 0.94, 0.92), Vector3(0.94, 0.86, 0.98)],
	"golden_forest": [Vector3(1.10, 0.98, 0.72), Vector3(0.86, 0.84, 0.90)],
	"sunset_terrace": [Vector3(1.20, 0.83, 0.54), Vector3(0.32, 0.44, 0.92)],
	"twilight_cinema": [Vector3(0.92, 0.66, 0.62), Vector3(0.32, 0.38, 0.82)],
	"moonlit_pond": [Vector3(0.24, 0.31, 0.88), Vector3(0.16, 0.25, 0.60)],
}

const PETAL_PAIRS: Array[Vector2i] = [
	Vector2i(15, 14), Vector2i(15, 13), Vector2i(14, 15),
	Vector2i(15, 9), Vector2i(13, 15), Vector2i(12, 15),
]

const BUSH_CELL_M: float = 4.0

const FENCE_SEGMENTS: PackedVector2Array = [
	Vector2(-44.0, 2.5), Vector2(-30.0, 0.5),
	Vector2(-30.0, 0.5), Vector2(-21.8, -1.0),
	Vector2(-21.8, -1.0), Vector2(-15.8, -3.2),
	Vector2(14.8, -3.6), Vector2(21.5, -4.8),
	Vector2(21.5, -4.8), Vector2(30.5, -6.4),
	Vector2(30.5, -6.4), Vector2(41.0, -8.2),
	Vector2(41.0, -8.2), Vector2(54.0, -10.8),
	Vector2(4.8, -4.8), Vector2(6.4, -4.8),
]

const PLOT_FOOTPRINTS: Array[Vector4] = [
	Vector4(-5.55, 8.05, 2.15, 1.75),
	Vector4(-9.25, 4.15, 2.45, 1.70),
	Vector4(4.65, 7.95, 2.45, 1.75),
	Vector4(9.05, 4.15, 2.45, 1.70),
]

var _flora: PaintedFlora = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _tree_crowns: Array[Vector3] = [] # (x, z, radius)
var _bush_footprints: Array[Vector3] = [] # (x, z, radius)
var _bush_grid: Dictionary = {} # Vector2i -> PackedInt32Array
var _bush_max_r: float = 0.0
var _tuft_map: PackedByteArray = PackedByteArray()
var _mark_fields: Dictionary[Vector2i, PackedFloat32Array] = {}
var _terrain_mesh: MeshInstance3D = null
var _wheat_mmi: MultiMeshInstance3D = null


# =============================================================================
# Analytic Height & Field Regions (1:1 synchronized with build_castle_cottage.py)
# =============================================================================
static func _fbm2(x: float, y: float, seed_v: float = 0.0) -> float:
	var v: float = 0.0
	var amp: float = 0.52
	var freq: float = 1.0
	for i: int in range(4):
		var p: float = x * freq + seed_v * (1.7 + float(i) * 2.3)
		var q: float = y * freq - seed_v * (2.1 - float(i) * 1.3)
		v += amp * (sin(p * 1.13 + cos(q * 0.87 + float(i))) * cos(q * 1.07 - sin(p * 0.79 - float(i))))
		freq *= 2.07
		amp *= 0.48
	return clampf(v, -1.0, 1.0)


static func dirt_lane_center_x_at_z(z: float) -> float:
	var bl_y: float = -z
	return -24.5 - 0.28 * (bl_y - 5.0) + 4.8 * sin((bl_y - 5.0) * 0.088)


static func terrain_height_at(x: float, z: float) -> float:
	var bl_y: float = -z
	var ex: float = (x - COMPOUND_CX) / (WALL_RX + 1.8)
	var ey: float = (bl_y - COMPOUND_CY_BL) / (WALL_RY + 1.8)
	var r_ell: float = sqrt(ex * ex + ey * ey)
	if r_ell <= 1.0:
		return 0.0

	var blend: float = smoothstep(1.0, 1.62, r_ell)
	var dist: float = sqrt((x - COMPOUND_CX) * (x - COMPOUND_CX) + (bl_y - COMPOUND_CY_BL) * (bl_y - COMPOUND_CY_BL))

	var h: float = (
		0.55 * sin(x * 0.042 + 0.6) * cos(bl_y * 0.038 - 0.3)
		+ 0.35 * _fbm2(x * 0.030, bl_y * 0.030, 3.1)
	)

	if x < -11.0 and bl_y > -16.0:
		var lx: float = smoothstep(-14.0, -76.0, x)
		var ly: float = smoothstep(-16.0, 20.0, bl_y) * (1.0 - 0.52 * smoothstep(68.0, 165.0, bl_y))
		h += (7.4 * lx * ly) * (0.86 + 0.22 * sin(bl_y * 0.048 + 0.5))

	if x > 11.0 and bl_y > -16.0:
		var rx: float = smoothstep(14.0, 78.0, x)
		var ry: float = smoothstep(-16.0, 22.0, bl_y) * (1.0 - 0.50 * smoothstep(72.0, 170.0, bl_y))
		h += (8.2 * rx * ry) * (0.86 + 0.20 * cos(bl_y * 0.044 - 0.4))

	var back_mid: float = smoothstep(38.0, 118.0, bl_y) * (1.0 - 0.55 * smoothstep(148.0, 240.0, bl_y))
	var flank_lift: float = 0.28 + 0.85 * smoothstep(14.0, 82.0, absf(x))
	var ridge1: float = (2.8 + 2.4 * sin(x * 0.032 + 0.9) + 1.4 * cos(x * 0.062 - 0.6)) * back_mid * flank_lift

	var far_taper: float = smoothstep(168.0, 275.0, dist) * (-3.2 + 1.4 * sin(atan2(bl_y, x) * 3.0 + 0.7))
	var fg_dip: float = smoothstep(-18.0, -58.0, bl_y) * (-1.35) * (1.0 - smoothstep(48.0, 115.0, absf(x)))

	return blend * (h + ridge1 + far_taper + fg_dip)


static func terrain_normal_at(x: float, z: float) -> Vector3:
	var h_x: float = terrain_height_at(x + 0.5, z) - terrain_height_at(x - 0.5, z)
	var h_z: float = terrain_height_at(x, z + 0.5) - terrain_height_at(x, z - 0.5)
	return Vector3(-h_x, 1.0, -h_z).normalized()


static func wall_ellipse_r(x: float, z: float) -> float:
	var ex: float = (x - COMPOUND_CX) / WALL_RX
	var ez: float = (z - (-COMPOUND_CY_BL)) / WALL_RY
	return sqrt(ex * ex + ez * ez)


static func _rounded_rect_mask(p: Vector2, center: Vector2, half_size: Vector2, angle_rad: float, feather: float) -> float:
	var d: Vector2 = p - center
	var ca: float = cos(-angle_rad)
	var sa: float = sin(-angle_rad)
	var lp: Vector2 = Vector2(d.x * ca - d.y * sa, d.x * sa + d.y * ca)
	var q: Vector2 = Vector2(absf(lp.x), absf(lp.y)) - (half_size - Vector2(feather, feather))
	var sdf: float = Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - feather
	return 1.0 - smoothstep(-feather * 0.65, feather * 0.65, sdf)


static func dirt_lane_weight(x: float, z: float) -> float:
	var bl_y: float = -z
	if bl_y < 2.5 or bl_y > 78.0 or x > -14.0:
		return 0.0
	var lane_x: float = dirt_lane_center_x_at_z(z)
	var half_w: float = 1.65 + 0.48 * smoothstep(8.0, 52.0, bl_y)
	var d: float = absf(x - lane_x)
	var across: float = 1.0 - smoothstep(half_w * 0.55, half_w * 1.40, d)
	var along: float = smoothstep(2.5, 9.5, bl_y) * (1.0 - smoothstep(58.0, 78.0, bl_y))
	return across * along


static func ploughed_field_weight(x: float, z: float) -> float:
	# Primary sunlit left-midground ploughed field cleanly east of the winding dirt lane
	var w1: float = _rounded_rect_mask(Vector2(x, z), Vector2(-17.8, -21.2), Vector2(6.2, 6.2), deg_to_rad(-12.0), 1.35)
	# Keep a clean grass verge beside the winding dirt lane
	var lane_clear: float = 1.0 - smoothstep(0.05, 0.35, dirt_lane_weight(x, z))
	w1 *= lane_clear
	# Secondary distant ploughed field on right-far hillside for countryside patchwork depth
	var w2: float = _rounded_rect_mask(Vector2(x, z), Vector2(49.0, -32.0), Vector2(8.8, 7.6), deg_to_rad(14.0), 1.8)
	return clampf(maxf(w1, w2), 0.0, 1.0)


static func wheat_field_weight(x: float, z: float) -> float:
	# Sweeping golden wheat field on the sunlit right hillside behind the wooden fence
	var w: float = _rounded_rect_mask(Vector2(x, z), Vector2(26.2, -19.8), Vector2(11.4, 8.8), deg_to_rad(10.0), 1.50)
	# Stay cleanly north of the right rail fence line: z_fence(x) ≈ -3.6 - 0.184 * (x - 14.8)
	var z_fence: float = -3.6 - 0.184 * maxf(0.0, x - 14.8)
	var north_of_fence: float = smoothstep(z_fence - 1.0, z_fence - 3.2, z)
	return clampf(w * north_of_fence, 0.0, 1.0)


static func vegetable_patch_weight(x: float, z: float) -> float:
	return _rounded_rect_mask(Vector2(x, z), Vector2(-16.2, 9.0), Vector2(3.15, 2.95), deg_to_rad(32.0), 0.75)


static func is_in_animal_zone(x: float, z: float, margin: float = 0.0) -> bool:
	var p: Vector2 = Vector2(x, z)
	for zdef: Dictionary in ANIMAL_ZONES:
		var r: Rect2 = (zdef["rect"] as Rect2).grow(margin)
		if r.has_point(p):
			return true
	return false


static func get_animal_zone_by_id(zone_id: String) -> Dictionary:
	for zdef: Dictionary in ANIMAL_ZONES:
		if String(zdef.get("id", "")) == zone_id:
			return zdef
	return {}


func is_animal_blocked(x: float, z: float, radius: float, mount_positions: Array[Vector3] = []) -> bool:
	var p: Vector2 = Vector2(x, z)
	# 1. Dry-stone perimeter wall ring (walls have ~0.45 m half-thickness)
	var r_w: float = wall_ellipse_r(x, z)
	if absf(r_w - 1.0) < (0.55 + radius) / 13.0:
		return true

	# 2. Wooden post-and-rail fences (1:1 synced with build_castle_cottage.py, Godot z = -bl_y)
	var fence_clear: float = 0.35 + radius
	var fence_clear_sq: float = fence_clear * fence_clear
	for i: int in range(0, FENCE_SEGMENTS.size(), 2):
		if _seg_dist_sq_2d(p, FENCE_SEGMENTS[i], FENCE_SEGMENTS[i + 1]) < fence_clear_sq:
			return true

	# 3. Buildings, plots (incl. plank stacks & stone heaps), mirror, notice board & kitchen garden
	var c_rel: Vector2 = p - Vector2(-0.3, -4.4)
	if absf(c_rel.x) < 5.6 + radius and absf(c_rel.y) < 4.5 + radius:
		return true
	var r_stables: float = 3.65 + radius
	if p.distance_squared_to(Vector2(8.85, -2.55)) < r_stables * r_stables:
		return true
	var r_eyrie: float = 2.95 + radius
	if p.distance_squared_to(Vector2(-9.65, -1.35)) < r_eyrie * r_eyrie:
		return true
	var r_mirror: float = 1.15 + radius
	if p.distance_squared_to(Vector2(2.95, -0.65)) < r_mirror * r_mirror:
		return true
	var r_board: float = 1.25 + radius
	if p.distance_squared_to(Vector2(1.26, 14.01)) < r_board * r_board:
		return true
	if vegetable_patch_weight(x, z) > 0.12:
		return true

	for pl: Vector4 in PLOT_FOOTPRINTS:
		if absf(p.x - pl.x) < pl.z + radius and absf(p.y - pl.y) < pl.w + radius:
			return true

	# 4. Placed trees & bushes
	if _in_bush(x, z, radius + 0.15):
		return true

	# 5. Live princess mounts
	var r_mount: float = 1.60 + radius
	var r_mount_sq: float = r_mount * r_mount
	for mp: Vector3 in mount_positions:
		var dx: float = p.x - mp.x
		var dz: float = p.y - mp.z
		if dx * dx + dz * dz < r_mount_sq:
			return true

	return false


static func _seg_dist_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))


static func _seg_dist_sq_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, a, b))


static func _is_on_cobbled_path_or_structure(x: float, z: float) -> bool:
	var p: Vector2 = Vector2(x, z)
	# Main entry path & inner spine (Blender Y -> Godot Z = -Y)
	var main_pts: Array[Vector2] = [
		Vector2(-3.8, 26.5), Vector2(-2.6, 19.0), Vector2(-1.89, 14.2),
		Vector2(-1.74, 12.2), Vector2(-1.15, 8.8), Vector2(-0.50, 5.5), Vector2(0.35, 1.75),
	]
	for i: int in range(main_pts.size() - 1):
		if _seg_dist_2d(p, main_pts[i], main_pts[i + 1]) < 1.85:
			return true
	# Eyrie spur path
	if _seg_dist_2d(p, Vector2(-0.85, 1.65), Vector2(-8.2, 0.4)) < 1.35:
		return true
	# Stables spur path
	if _seg_dist_2d(p, Vector2(1.75, 1.55), Vector2(7.8, -0.65)) < 1.45:
		return true
	# Central cobbled plaza
	var dp: Vector2 = (p - Vector2(0.35, 1.20)) / Vector2(3.85, 2.75)
	if dp.length_squared() < 1.0:
		return true
	# Stone wall ring footprint
	var r_w: float = wall_ellipse_r(x, z)
	if absf(r_w - 1.0) < 0.068:
		return true
	# Cottage + turret + porch footprint
	var c_rel: Vector2 = (p - Vector2(-0.3, -4.4))
	if absf(c_rel.x) < 5.6 and absf(c_rel.y) < 4.5:
		return true
	# Stables
	if p.distance_to(Vector2(8.85, -2.55)) < 3.65:
		return true
	# Eyrie boulders & stairs
	if p.distance_to(Vector2(-9.65, -1.35)) < 2.95:
		return true
	# Standing mirror
	if p.distance_to(Vector2(2.95, -0.65)) < 1.25:
		return true
	# Notice board
	if p.distance_to(Vector2(1.26, 14.01)) < 1.35:
		return true
	# Four roped plots (with plank & stone piles)
	for pl: Array in [
		[Vector2(-5.55, 8.05), 2.25, 1.85],
		[Vector2(-9.25, 4.15), 2.55, 1.80],
		[Vector2(4.65, 7.95), 2.55, 1.85],
		[Vector2(9.05, 4.15), 2.55, 1.80],
	]:
		var pc: Vector2 = pl[0] as Vector2
		if absf(p.x - pc.x) < float(pl[1]) and absf(p.y - pc.y) < float(pl[2]):
			return true
	return false


# =============================================================================
# Build Entrypoint
# =============================================================================
func build_all(cottage_root: Node3D) -> void:
	name = "CastlePaintedLandscape"
	_rng.seed = 20270415
	_tree_crowns.clear()
	_bush_footprints.clear()
	_bush_grid.clear()
	_bush_max_r = 0.0
	_mark_fields.clear()
	_tuft_map.resize(MAP_SIDE * MAP_SIDE * 2)
	_tuft_map.fill(0)

	# Hide the coarse vertex-colored fallback meadow mesh from the GLB so our crisp painted terrain replaces it 1:1
	if cottage_root != null:
		_hide_glb_meadow_meshes(cottage_root)

	_build_terrain()
	_build_painted_flora()
	_bake_canopy_shadow_mask()
	_build_wheat_field()
	_build_meadow_strokes_and_tuft_map()
	_build_near_grass_blades()
	_build_painted_mountains()


func _hide_glb_meadow_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.name.contains("mat_meadow"):
			mi.visible = false
	for ch: Node in node.get_children():
		_hide_glb_meadow_meshes(ch)


# =============================================================================
# 1. Painted Terrain Mesh (uses castle_painted_terrain.gdshader + PaintedLook)
# =============================================================================
func _build_terrain() -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var grid_v: Array[PackedVector3Array] = []
	var grid_n: Array[PackedVector3Array] = []
	var grid_c: Array[PackedColorArray] = []

	for gz: int in range(TERRAIN_GRID_N + 1):
		var uz: float = (float(gz) / float(TERRAIN_GRID_N)) * 2.0 - 1.0
		# Higher resolution near the compound, kitchen garden, dirt lane, ploughed rows & wheat field
		var z: float = TERRAIN_HALF_M * uz * (0.24 + 0.76 * uz * uz)
		var row_v: PackedVector3Array = PackedVector3Array()
		var row_n: PackedVector3Array = PackedVector3Array()
		var row_c: PackedColorArray = PackedColorArray()
		row_v.resize(TERRAIN_GRID_N + 1)
		row_n.resize(TERRAIN_GRID_N + 1)
		row_c.resize(TERRAIN_GRID_N + 1)
		for gx: int in range(TERRAIN_GRID_N + 1):
			var ux: float = (float(gx) / float(TERRAIN_GRID_N)) * 2.0 - 1.0
			var x: float = TERRAIN_HALF_M * ux * (0.24 + 0.76 * ux * ux)
			var y: float = terrain_height_at(x, z)
			row_v[gx] = Vector3(x, y, z)
			row_n[gx] = terrain_normal_at(x, z)

			var w_dirt: float = dirt_lane_weight(x, z)
			# Subtle warm trodden earth beside the arched gate threshold
			var gate_d: float = Vector2(x + 1.89, z - 13.6).length()
			w_dirt = maxf(w_dirt, (1.0 - smoothstep(1.2, 2.5, gate_d)) * 0.42)

			var w_plough: float = ploughed_field_weight(x, z)
			var w_wheat: float = wheat_field_weight(x, z)
			var w_garden: float = vegetable_patch_weight(x, z)
			var w_crop: float = maxf(w_wheat, w_garden)

			var ch_a: float = 0.0
			if w_garden > 0.05:
				ch_a = 1.0 # garden loam flag
			elif w_crop < 0.05:
				# Distant rolling Cotswold hillside pasture patchwork variation
				var dist_w: float = smoothstep(28.0, 68.0, Vector2(x, z).length())
				var patch_n: float = 0.5 + 0.5 * sin(x * 0.036 + 0.8 * sin(z * 0.028)) * cos(z * 0.033 - 0.5)
				ch_a = dist_w * smoothstep(0.32, 0.74, patch_n)

			row_c[gx] = Color(w_dirt, w_plough, w_crop, ch_a)
		grid_v.append(row_v)
		grid_n.append(row_n)
		grid_c.append(row_c)

	for gz2: int in range(TERRAIN_GRID_N):
		for gx2: int in range(TERRAIN_GRID_N):
			var v00: Vector3 = grid_v[gz2][gx2]
			var v10: Vector3 = grid_v[gz2][gx2 + 1]
			var v11: Vector3 = grid_v[gz2 + 1][gx2 + 1]
			var v01: Vector3 = grid_v[gz2 + 1][gx2]

			var n00: Vector3 = grid_n[gz2][gx2]
			var n10: Vector3 = grid_n[gz2][gx2 + 1]
			var n11: Vector3 = grid_n[gz2 + 1][gx2 + 1]
			var n01: Vector3 = grid_n[gz2 + 1][gx2]

			var c00: Color = grid_c[gz2][gx2]
			var c10: Color = grid_c[gz2][gx2 + 1]
			var c11: Color = grid_c[gz2 + 1][gx2 + 1]
			var c01: Color = grid_c[gz2 + 1][gx2]

			st.set_normal(n00); st.set_color(c00); st.set_uv(Vector2(v00.x, v00.z) * 0.1); st.add_vertex(v00)
			st.set_normal(n10); st.set_color(c10); st.set_uv(Vector2(v10.x, v10.z) * 0.1); st.add_vertex(v10)
			st.set_normal(n11); st.set_color(c11); st.set_uv(Vector2(v11.x, v11.z) * 0.1); st.add_vertex(v11)

			st.set_normal(n00); st.set_color(c00); st.set_uv(Vector2(v00.x, v00.z) * 0.1); st.add_vertex(v00)
			st.set_normal(n11); st.set_color(c11); st.set_uv(Vector2(v11.x, v11.z) * 0.1); st.add_vertex(v11)
			st.set_normal(n01); st.set_color(c01); st.set_uv(Vector2(v01.x, v01.z) * 0.1); st.add_vertex(v01)

	var mat: ShaderMaterial = PaintedLook.make_ground("castle_painted_terrain.gdshader")
	_terrain_mesh = MeshInstance3D.new()
	_terrain_mesh.name = "CastlePaintedTerrainMesh"
	_terrain_mesh.mesh = st.commit()
	_terrain_mesh.material_override = mat
	_terrain_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_terrain_mesh)


# =============================================================================
# 2. Painted Trees, Bushes, Hedgerows, Cottage Garden & Meadow Wildflowers
# =============================================================================
func _add_tree(kind: String, x: float, z: float, size: float, squash: float = 1.0, add_understory: bool = true) -> void:
	var y: float = terrain_height_at(x, z) - 0.10
	_flora.add(kind, Vector3(x, y, z), size, _rng.randf(), squash)
	var wide: float = float(PaintedFlora.KINDS[kind]["wide"])
	_tree_crowns.append(Vector3(x, z, clampf(wide * size * 1.15, 2.2, 8.2)))
	_register_bush_footprint(x, z, 0.7 * size)
	if add_understory:
		for k: int in range(8):
			var ang: float = float(k) * 2.4 + _rng.randf() * 0.6
			var dist: float = size * _rng.randf_range(0.65, 1.85)
			var px: float = x + cos(ang) * dist
			var pz: float = z + sin(ang) * dist
			if not is_in_animal_zone(px, pz, 0.3) and not _is_on_cobbled_path_or_structure(px, pz):
				if ploughed_field_weight(px, pz) < 0.15 and wheat_field_weight(px, pz) < 0.15 and dirt_lane_weight(px, pz) < 0.15:
					var skind: String = "fern" if k % 3 == 0 else "grass_tuft"
					_flora.add(skind, Vector3(px, terrain_height_at(px, pz) - 0.03, pz), _rng.randf_range(0.75, 1.20), _rng.randf())


func _add_bush(kind: String, x: float, z: float, size: float, petal: float = -1.0, y_lift: float = -0.04) -> void:
	var pt: float = _rng.randf() if petal < 0.0 else petal
	var y: float = terrain_height_at(x, z) + y_lift
	_flora.add(kind, Vector3(x, y, z), size, pt, _rng.randf_range(0.92, 1.08))
	var wide: float = float(PaintedFlora.KINDS[kind]["wide"])
	_register_bush_footprint(x, z, wide * size * 0.85)


func _add_hedgerow_line(points: Array[Vector2], scale_base: float, flowering_chance: float, seed_petal: float) -> void:
	for i: int in range(points.size() - 1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var seg_len: float = a.distance_to(b)
		var count: int = maxi(2, roundi(seg_len / (1.55 * scale_base)))
		for s: int in range(count):
			var t: float = (float(s) + 0.5) / float(count)
			var p: Vector2 = a.lerp(b, t) + Vector2(_rng.randf_range(-0.42, 0.42), _rng.randf_range(-0.42, 0.42))
			if is_in_animal_zone(p.x, p.y, 0.5) or dirt_lane_weight(p.x, p.y) > 0.25:
				continue
			var kind: String = "bush_round"
			var roll: float = _rng.randf()
			if roll < flowering_chance * 0.55:
				kind = "rose_wide" if _rng.randf() < 0.5 else "rose_bush"
			elif roll < flowering_chance:
				kind = "rose_low" if _rng.randf() < 0.65 else "hydrangea"
			var sz: float = scale_base * _rng.randf_range(0.88, 1.38)
			_add_bush(kind, p.x, p.y, sz, clampf(seed_petal + _rng.randf_range(-0.14, 0.14), 0.02, 0.98))


func _build_painted_flora() -> void:
	_flora = PaintedFlora.new(2027)
	_flora.name = "CastlePaintedFlora"
	add_child(_flora)

	# -------------------------------------------------------------------------
	# A. Hero Groves Framing the Cottage, Turret, Eyrie & Stables (echoing concept.jpg!)
	#    Natural asymmetric clusters keeping the rolling hills & sky open behind the roof & spire!
	# -------------------------------------------------------------------------
	var hero_trees: Array[Array] = [
		# Left behind cottage & eyrie (iconic lush tree left of thatched gable)
		["tree_linden", -8.4, -8.9, 0.86, 0.98],
		["tree_apple", -12.8, -10.4, 0.88, 1.00],
		# Right behind turret & between cottage and stables (iconic tree right of turret)
		["tree_linden", 5.6, -9.5, 0.94, 1.00],
		["tree_apple", 13.8, -8.6, 0.82, 0.96],
	]
	for t: Array in hero_trees:
		_add_tree(String(t[0]), float(t[1]), float(t[2]), float(t[3]), float(t[4]), true)

	# -------------------------------------------------------------------------
	# B. Midground & Distant Countryside Groves (asymmetric English copses, 8 species!)
	#    Leaves sweeping open sunlit pastures & clear vista around the cottage spire & dirt lane!
	# -------------------------------------------------------------------------
	var countryside_trees: Array[Array] = [
		# Left sunlit hillside oak/birch copse (echoing concept.jpg left midground hill, cleanly left of lane!)
		["tree_linden", -38.5, -33.5, 1.20, 1.00],
		["tree_birch", -44.0, -29.0, 1.00, 1.05],
		["tree_linden", -50.5, -25.5, 1.06, 0.95],
		["tree_willow", -33.0, -17.5, 0.84, 0.94], # graceful willow beside the outer bend of the dirt lane!
		["tree_poplar", -54.5, -36.5, 0.86, 1.04],
		["tree_linden", -60.0, -40.5, 1.22, 1.00],
		["tree_fir", -66.0, -47.5, 1.10, 1.02],
		["tree_apple", -22.5, -29.5, 0.90, 0.96], # orchard tree anchoring ploughed field corner!

		# Right sweeping hillside grove framing the golden wheat field (echoing concept.jpg right hill!)
		["tree_linden", 40.5, -34.5, 1.24, 1.00],
		["tree_birch", 47.0, -30.5, 1.04, 1.05],
		["tree_apple", 33.5, -31.8, 0.98, 0.96],
		["tree_linden", 43.5, -15.5, 1.04, 0.98],
		["tree_sakura_young", 51.5, -21.0, 0.92, 1.00], # subtle pastel spring blossom accent on right hillside!
		["tree_poplar", 56.0, -29.5, 0.90, 1.04],
		["tree_linden", 61.0, -43.5, 1.28, 0.96],
		["tree_fir", 67.5, -49.0, 1.12, 1.02],

		# Mid-far flanking valley copses (keep x = -22..+22 airy & open so rolling hills + mountains shine!)
		["tree_linden", -28.0, -56.0, 1.14, 0.98],
		["tree_birch", -34.5, -59.0, 0.98, 1.04],
		["tree_linden", -47.0, -61.0, 1.26, 1.00],
		["tree_fir", -57.0, -67.0, 1.16, 1.00],
		["tree_linden", 26.5, -56.0, 1.14, 0.98],
		["tree_sakura", 33.0, -59.5, 0.94, 1.00],
		["tree_linden", 46.5, -62.5, 1.26, 0.98],
		["tree_fir", 58.0, -68.0, 1.18, 1.02],

		# Far ridge flank accents (z = -84..-112)
		["tree_linden", -66.0, -88.0, 1.34, 1.00],
		["tree_fir", -48.0, -92.0, 1.22, 1.02],
		["tree_linden", -28.0, -90.0, 1.16, 0.96],
		["tree_linden", 28.0, -92.0, 1.16, 0.98],
		["tree_fir", 48.0, -88.0, 1.24, 1.00],
		["tree_linden", 68.0, -84.0, 1.32, 0.98],

		# Side flank framing trees (visible from close-up place cameras!)
		["tree_linden", -34.0, 4.0, 1.06, 0.98],
		["tree_apple", -29.5, 11.5, 0.92, 1.00],
		["tree_birch", 34.5, 6.0, 1.02, 1.04],
		["tree_linden", 38.0, -2.5, 1.10, 0.96],
	]
	for t2: Array in countryside_trees:
		_add_tree(String(t2[0]), float(t2[1]), float(t2[2]), float(t2[3]), float(t2[4]), float(t2[2]) > -55.0)

	# -------------------------------------------------------------------------
	# C. English Countryside Hedgerows Framing the Ploughed Field, Wheat Field & Hills
	# -------------------------------------------------------------------------
	# Hedgerow along back & west edge of the ploughed field (beside the dirt lane)
	_add_hedgerow_line([Vector2(-24.2, -15.4), Vector2(-24.6, -27.4), Vector2(-11.4, -28.2)], 1.04, 0.34, 0.22)
	# Hedgerow framing the north & east borders of the swaying golden wheat field
	_add_hedgerow_line([Vector2(14.5, -29.2), Vector2(27.0, -30.2), Vector2(38.4, -27.6), Vector2(38.8, -11.4)], 1.12, 0.42, 0.72)
	# Distant Cotswold hillside hedgerows dividing rolling pastures
	_add_hedgerow_line([Vector2(-56.0, -27.5), Vector2(-41.0, -32.0), Vector2(-31.0, -31.5)], 1.26, 0.22, 0.15)
	_add_hedgerow_line([Vector2(38.0, -36.5), Vector2(49.0, -35.0), Vector2(59.0, -31.5)], 1.26, 0.24, 0.65)
	_add_hedgerow_line([Vector2(-48.0, -55.0), Vector2(-26.0, -52.0)], 1.32, 0.15, 0.40)
	_add_hedgerow_line([Vector2(24.0, -54.0), Vector2(48.0, -57.0)], 1.32, 0.15, 0.80)
	# Cozy low flowering border behind the kitchen vegetable patch
	_add_hedgerow_line([Vector2(-19.2, 6.2), Vector2(-15.5, 5.2)], 0.70, 0.68, 0.30)

	# -------------------------------------------------------------------------
	# D. Cottage Garden Beds & Stone Wall Floral Drifts (replaces old blobby bushes!)
	# -------------------------------------------------------------------------
	# Cottage base garden beds (transformed from cottage local space: pos=(-1.15, 4.45 bl_y), yaw=30 deg)
	var cottage_garden: Array[Array] = [
		# Lush purple-blue lupines & cottage roses left of porch (echoing concept.jpg!)
		["lupine", -2.25, -1.65, 1.18, 0.35],
		["lupine", -2.55, -1.90, 1.05, 0.55],
		["lupine", -1.95, -1.55, 0.96, 0.20],
		["rose_low", -1.35, -1.30, 0.82, 0.18],
		["rose_low", -3.35, -1.85, 0.86, 0.76],
		["hydrangea", -4.45, -2.55, 0.88, 0.42],
		["bush_round", -5.25, -3.50, 0.78, 0.50],
		["fern", -4.85, -2.95, 1.05, 0.0],
		["fern", -2.85, -1.75, 0.95, 0.0],
		["daisy", -3.85, -2.10, 1.05, 0.50],
		["cosmos", -1.65, -1.15, 0.95, 0.28],
		# Soft flowering accents tucked beside turret & right porch bench
		["rose_low", 1.85, -2.10, 0.74, 0.12],
		["fern", 4.30, -3.40, 1.00, 0.0],
		["hydrangea", 4.65, -4.15, 0.86, 0.60],
		# Back of cottage foliage cushion
		["bush_round", -5.80, -6.20, 0.96, 0.40],
		["bush_round", 5.20, -6.80, 0.92, 0.30],
	]
	for cg: Array in cottage_garden:
		var k: String = String(cg[0])
		if String(PaintedFlora.KINDS[k]["sort"]) == "small":
			_flora.add(k, Vector3(float(cg[1]), terrain_height_at(float(cg[1]), float(cg[2])) - 0.02, float(cg[2])), float(cg[3]), float(cg[4]))
		else:
			_add_bush(k, float(cg[1]), float(cg[2]), float(cg[3]), float(cg[4]))

	# Stone wall floral clusters (matching concept.jpg: pink roses left of gate, lupines right of board, roses on front-right wall!)
	var wall_clusters: Array[Array] = [
		# (angle_deg_bl, r_off, kind, size, petal)
		[-112.0, 0.95, "rose_low", 0.92, 0.16],
		[-116.0, 1.15, "rose_bush", 0.80, 0.22],
		[-126.0, 0.95, "hydrangea", 0.76, 0.45],
		[-75.5, 0.98, "lupine", 1.16, 0.35],
		[-73.5, 1.12, "lupine", 1.02, 0.58],
		[-67.5, 0.96, "rose_low", 0.84, 0.72],
		[-57.5, -0.78, "rose_bush", 0.88, 0.18], # climbing pink roses inside front-right wall
		[-55.0, 0.88, "rose_wide", 0.82, 0.24],  # roses outside front-right wall
		[-44.0, 0.95, "hydrangea", 0.80, 0.55],
		[-24.0, -0.78, "rose_low", 0.76, 0.65],
		[-153.0, -0.80, "rose_low", 0.78, 0.20],
		[162.0, -0.85, "bush_round", 0.78, 0.50],
		[18.0, -0.82, "bush_round", 0.76, 0.40],
	]
	for wc: Array in wall_clusters:
		var th: float = deg_to_rad(float(wc[0]))
		var roff: float = float(wc[1])
		var wx: float = COMPOUND_CX + cos(th) * (WALL_RX + roff)
		var bl_y: float = COMPOUND_CY_BL + sin(th) * (WALL_RY + roff)
		var wz: float = -bl_y
		var wk: String = String(wc[2])
		if String(PaintedFlora.KINDS[wk]["sort"]) == "small":
			for sub: int in range(3):
				var sx: float = wx + _rng.randf_range(-0.42, 0.42)
				var sz: float = wz + _rng.randf_range(-0.42, 0.42)
				_flora.add(wk, Vector3(sx, terrain_height_at(sx, sz) - 0.02, sz), float(wc[3]) * _rng.randf_range(0.86, 1.14), float(wc[4]))
		else:
			_add_bush(wk, wx, wz, float(wc[3]), float(wc[4]))
		# Add delicate daisies & ferns tucked at the foot of each wall cluster
		for k2: int in range(4):
			var da: float = _rng.randf() * TAU
			var dr: float = _rng.randf_range(0.45, 1.15)
			var fx: float = wx + cos(da) * dr
			var fz: float = wz + sin(da) * dr
			if not _is_on_cobbled_path_or_structure(fx, fz):
				var fk: String = "daisy" if k2 < 2 else ("cosmos" if k2 == 2 else "fern")
				_flora.add(fk, Vector3(fx, terrain_height_at(fx, fz) - 0.02, fz), _rng.randf_range(0.82, 1.12), float(wc[4]))

	# -------------------------------------------------------------------------
	# E. Natural Foreground & Flank Wildflower Drifts (grouped calmly like Proving Grounds!)
	# -------------------------------------------------------------------------
	var meadow_beds: Array[Vector2] = [
		# Foreground left & right (echoing concept.jpg's wildflower-strewn green foreground!)
		Vector2(-21.5, 16.5), Vector2(-17.8, 19.2), Vector2(-13.5, 22.8), Vector2(-8.8, 23.6),
		Vector2(-5.4, 18.2), Vector2(-11.2, 14.4), Vector2(-19.2, 12.2), Vector2(-24.0, 9.8),
		Vector2(-6.6, 26.8), Vector2(-14.5, 27.5), Vector2(-21.0, 24.5),
		Vector2(2.6, 17.6), Vector2(5.8, 23.6), Vector2(10.8, 24.2), Vector2(15.5, 23.2),
		Vector2(19.2, 18.4), Vector2(21.4, 14.2), Vector2(17.8, 13.0), Vector2(11.5, 27.2),
		Vector2(4.2, 26.5), Vector2(17.5, 27.0), Vector2(23.2, 21.5),
		# Along the dirt lane verges
		Vector2(-24.2, -7.8), Vector2(-29.2, -12.0), Vector2(-25.0, -14.0), Vector2(-31.5, -21.5),
		# Along the right pasture fence edge
		Vector2(18.5, -5.8), Vector2(26.2, -7.4), Vector2(34.5, -8.8),
		# Subtle wildflowers inside the courtyard corners (outside animal rectangles & plots)
		Vector2(-11.8, 0.8), Vector2(-11.2, 6.8), Vector2(11.4, 1.0), Vector2(11.0, 6.8),
	]
	for bi: int in range(meadow_beds.size()):
		var c: Vector2 = meadow_beds[bi]
		var petal: float = _rng.randf()
		var turn: float = _rng.randf() * TAU
		var kinds: PackedStringArray = ["daisy", "cosmos"] if (bi % 2 == 0) else ["cosmos", "daisy"]
		var wide: float = _rng.randf_range(1.6, 2.8)
		var n_pts: int = _rng.randi_range(9, 15)
		for k: int in range(n_pts):
			var spiral: float = float(k) * 2.4
			var away: float = wide * sqrt(fposmod(float(k) * 0.618 + 0.19, 1.0))
			var off: Vector2 = Vector2(cos(spiral) * away * 1.25, sin(spiral) * away * 0.85).rotated(turn)
			var px: float = c.x + off.x
			var pz: float = c.y + off.y
			if _is_on_cobbled_path_or_structure(px, pz) or _in_bush(px, pz, 0.65):
				continue
			if ploughed_field_weight(px, pz) > 0.15 or wheat_field_weight(px, pz) > 0.15 or vegetable_patch_weight(px, pz) > 0.25 or dirt_lane_weight(px, pz) > 0.20:
				continue
			var sk: String = kinds[0] if k % 3 != 2 else (kinds[1] if k % 2 == 0 else "grass_tuft")
			var sz: float = _rng.randf_range(0.78, 1.18)
			_flora.add(sk, Vector3(px, terrain_height_at(px, pz) - 0.02, pz), sz, clampf(petal + _rng.randf_range(-0.10, 0.10), 0.02, 0.98))

	_flora.build()
	# Keep full painted soft-edge models crisp across the entire diorama & midground hills
	_flora.set_reach(1.45, 92.0)


func _register_bush_footprint(x: float, z: float, r: float) -> void:
	var idx: int = _bush_footprints.size()
	_bush_footprints.append(Vector3(x, z, r))
	_bush_max_r = maxf(_bush_max_r, r)
	var cell: Vector2i = Vector2i(floori(x / BUSH_CELL_M), floori(z / BUSH_CELL_M))
	var bucket: PackedInt32Array = _bush_grid.get(cell, PackedInt32Array()) as PackedInt32Array
	bucket.append(idx)
	_bush_grid[cell] = bucket


func _in_bush(x: float, z: float, own_r: float) -> bool:
	if _bush_footprints.is_empty():
		return false
	var reach: float = _bush_max_r + own_r
	var cx0: int = floori((x - reach) / BUSH_CELL_M)
	var cx1: int = floori((x + reach) / BUSH_CELL_M)
	var cz0: int = floori((z - reach) / BUSH_CELL_M)
	var cz1: int = floori((z + reach) / BUSH_CELL_M)
	for cz: int in range(cz0, cz1 + 1):
		for cx: int in range(cx0, cx1 + 1):
			var key: Vector2i = Vector2i(cx, cz)
			if not _bush_grid.has(key):
				continue
			var bucket: PackedInt32Array = _bush_grid[key] as PackedInt32Array
			for idx: int in bucket:
				var b: Vector3 = _bush_footprints[idx]
				var dx: float = b.x - x
				var dz: float = b.y - z
				var lim: float = b.z + own_r
				if dx * dx + dz * dz < lim * lim:
					return true
	return false


# =============================================================================
# 3. Real Canopy Shadow Mask (dappled sun_dots & cool shade beneath trees)
# =============================================================================
func _bake_canopy_shadow_mask() -> void:
	var data: PackedByteArray = PackedByteArray()
	data.resize(MAP_SIDE * MAP_SIDE)
	data.fill(0)
	var half_m: float = 220.0 # matches painted_ground.gdshaderinc 440 x 440 m mapping
	var per_m: float = float(MAP_SIDE) / (half_m * 2.0)
	for cr: Vector3 in _tree_crowns:
		var mx: float = (cr.x + half_m) * per_m - 0.5
		var mz: float = (cr.y + half_m) * per_m - 0.5
		var rad: float = cr.z * per_m + 0.8
		for gz: int in range(maxi(0, ceili(mz - rad)), mini(MAP_SIDE - 1, floori(mz + rad)) + 1):
			for gx: int in range(maxi(0, ceili(mx - rad)), mini(MAP_SIDE - 1, floori(mx + rad)) + 1):
				var d: float = Vector2(float(gx) - mx, float(gz) - mz).length() / maxf(0.1, rad)
				if d < 1.0:
					var w: int = int(smoothstep(1.0, 0.18, d) * 235.0)
					var idx: int = gz * MAP_SIDE + gx
					data[idx] = maxi(data[idx], w)
	var img: Image = Image.create_from_data(MAP_SIDE, MAP_SIDE, false, Image.FORMAT_R8, data)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	PaintedLook.share(&"has_real_canopy_mask", true)
	PaintedLook.share(&"real_canopy_mask_tex", tex)


# =============================================================================
# 4. Swaying Golden Wheat Field (Single Opaque MultiMesh, < 0.2 ms GPU)
# =============================================================================
func _build_wheat_tuft_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 5 gracefully arched wheat stalks fanning outward, each with tapered stem + plump golden grain ear
	var stalk_specs: Array[Array] = [
		[0.0, 0.0, 0.0, 0.96, 0.14, 0.85],
		[0.14, 0.06, 0.9, 0.88, 0.22, 0.45],
		[-0.13, 0.08, 2.2, 0.92, 0.20, 0.72],
		[0.05, -0.14, 3.6, 0.84, 0.24, 0.30],
		[-0.08, -0.11, 5.0, 0.90, 0.19, 0.60],
	]
	for sp: Array in stalk_specs:
		var bx: float = float(sp[0])
		var bz: float = float(sp[1])
		var ang: float = float(sp[2])
		var h: float = float(sp[3])
		var lean: float = float(sp[4])
		var var_b: float = float(sp[5])

		var dir_x: float = cos(ang)
		var dir_z: float = sin(ang)
		var perp_x: float = -dir_z
		var perp_z: float = dir_x

		# Build two crossed ribbon profiles per stalk (stem + broader golden grain head near top)
		var segs: Array[Array] = [
			# (t_h, half_width, droop_out, head_mask)
			[0.00, 0.022, 0.00, 0.0],
			[0.52, 0.020, lean * 0.32, 0.0],
			[0.64, 0.044, lean * 0.56, 0.85],
			[0.86, 0.048, lean * 0.92, 1.0],
			[1.00, 0.012, lean * 1.18, 1.0],
		]
		for plane_i: int in range(2):
			var px: float = perp_x if plane_i == 0 else dir_x
			var pz: float = perp_z if plane_i == 0 else dir_z
			for si: int in range(segs.size() - 1):
				var s0: Array = segs[si]
				var s1: Array = segs[si + 1]
				var t0: float = float(s0[0])
				var t1: float = float(s1[0])
				var w0: float = float(s0[1])
				var w1: float = float(s1[1])
				var o0: float = float(s0[2])
				var o1: float = float(s1[2])
				var c0: Color = Color(t0, float(s0[3]), var_b, 1.0)
				var c1: Color = Color(t1, float(s1[3]), var_b, 1.0)

				var m0: Vector3 = Vector3(bx + dir_x * o0, t0 * h, bz + dir_z * o0)
				var m1: Vector3 = Vector3(bx + dir_x * o1, t1 * h, bz + dir_z * o1)
				var p0l: Vector3 = m0 - Vector3(px * w0, 0.0, pz * w0)
				var p0r: Vector3 = m0 + Vector3(px * w0, 0.0, pz * w0)
				var p1l: Vector3 = m1 - Vector3(px * w1, 0.0, pz * w1)
				var p1r: Vector3 = m1 + Vector3(px * w1, 0.0, pz * w1)

				st.set_normal(Vector3.UP); st.set_color(c0); st.add_vertex(p0l)
				st.set_normal(Vector3.UP); st.set_color(c0); st.add_vertex(p0r)
				st.set_normal(Vector3.UP); st.set_color(c1); st.add_vertex(p1r)

				st.set_normal(Vector3.UP); st.set_color(c0); st.add_vertex(p0l)
				st.set_normal(Vector3.UP); st.set_color(c1); st.add_vertex(p1r)
				st.set_normal(Vector3.UP); st.set_color(c1); st.add_vertex(p1l)

	return st.commit()


func _build_wheat_field() -> void:
	var rows: PackedFloat32Array = PackedFloat32Array()
	var step_m: float = 0.56
	var x_min: float = 14.5
	var x_max: float = 39.0
	var z_min: float = -30.5
	var z_max: float = -8.5

	var nx: int = int((x_max - x_min) / step_m)
	var nz: int = int((z_max - z_min) / step_m)
	for iz: int in range(nz):
		for ix: int in range(nx):
			var px: float = x_min + (float(ix) + _rng.randf_range(0.12, 0.88)) * step_m
			var pz: float = z_min + (float(iz) + _rng.randf_range(0.12, 0.88)) * step_m
			var ww: float = wheat_field_weight(px, pz)
			if ww < 0.34 or _in_bush(px, pz, 0.55):
				continue
			var py: float = terrain_height_at(px, pz) - 0.04
			var sz_xz: float = _rng.randf_range(1.05, 1.48)
			var sz_y: float = _rng.randf_range(0.90, 1.24) * lerpf(0.72, 1.0, smoothstep(0.34, 0.78, ww))
			var yaw: float = _rng.randf() * TAU
			var c: float = cos(yaw) * sz_xz
			var s: float = sin(yaw) * sz_xz
			rows.append_array(PackedFloat32Array([
				c, 0.0, s, px,
				0.0, sz_y, 0.0, py,
				-s, 0.0, c, pz,
				_rng.randf() * TAU, sz_y, _rng.randf(), _rng.randf_range(0.75, 1.15),
			]))

	if rows.is_empty():
		return
	var mesh: ArrayMesh = _build_wheat_tuft_mesh()
	var mat: ShaderMaterial = PaintedLook.make("castle_wheat_sway.gdshader")
	_wheat_mmi = PaintedLook.many(mesh, rows, mat)
	_wheat_mmi.name = "CastleGoldenWheatField"
	_wheat_mmi.extra_cull_margin = 1.5
	add_child(_wheat_mmi)


# =============================================================================
# 5. Distant Painted Meadow Brush Strokes & Tuft Map (exact Proving Grounds tech)
# =============================================================================
func _build_meadow_strokes_and_tuft_map() -> void:
	var cell_m: float = 8.5
	var half_x: float = 155.0
	var z_min: float = -175.0
	var z_max: float = 34.0
	var nx: int = int((half_x * 2.0) / cell_m)
	var nz: int = int((z_max - z_min) / cell_m)

	for gz: int in range(nz):
		for gx: int in range(nx):
			var p: Vector2 = Vector2(-half_x + (float(gx) + _rng.randf()) * cell_m, z_min + (float(gz) + _rng.randf()) * cell_m)
			var kind: float = _rng.randf()
			var is_light: bool = _rng.randf() < 0.48
			if kind < 0.64:
				for _i: int in range(_rng.randi_range(1, 3)):
					var q: Vector2 = p + Vector2(_rng.randfn(0.0, 1.4), _rng.randfn(0.0, 1.4))
					var wide: float = _rng.randf_range(2.6, 5.0)
					var tone: float = (0.80 if is_light else 0.30) + _rng.randfn(0.0, 0.06)
					if _put_mark(q, wide, _rng.randi_range(0, 7), Vector2i.ZERO, tone):
						_shade_tuft_map(q, wide * 0.62, 1 if is_light else 0, 0.72)
			if kind > 0.46 and kind < 0.76:
				var petals: Vector2i = PETAL_PAIRS[_rng.randi_range(0, PETAL_PAIRS.size() - 1)]
				for _i2: int in range(_rng.randi_range(1, 3)):
					var q2: Vector2 = p + Vector2(_rng.randfn(0.0, 2.0), _rng.randfn(0.0, 2.0))
					if _put_mark(q2, _rng.randf_range(3.0, 4.6), 8 + _rng.randi_range(0, 7), petals, 0.35):
						_shade_tuft_map(q2, 1.8, 0, 0.42)

	var img: Image = Image.create_from_data(MAP_SIDE, MAP_SIDE, false, Image.FORMAT_RG8, _tuft_map)
	PaintedLook.share(&"tuft_map", ImageTexture.create_from_image(img))
	var mat: ShaderMaterial = PaintedLook.make_ground("painted_marks.gdshader", {
		"marks": load(PaintedLook.FLORA + "meadow_marks.png"),
		"flora_palette": load(PaintedLook.FLORA + "flora_palette.png"),
	})
	var card: ArrayMesh = _make_mark_card()
	for field: Vector2i in _mark_fields:
		var node: MultiMeshInstance3D = PaintedLook.many(card, _mark_fields[field], mat)
		node.name = "CastleMeadowMarks_%d_%d" % [field.x, field.y]
		node.extra_cull_margin = 5.0
		add_child(node)
	_mark_fields.clear()
	_tuft_map.clear()


func _put_mark(q: Vector2, wide: float, picture: int, petals: Vector2i, tone: float) -> bool:
	if wall_ellipse_r(q.x, q.y) < 1.18:
		return false
	if dirt_lane_weight(q.x, q.y) > 0.12 or ploughed_field_weight(q.x, q.y) > 0.12:
		return false
	if wheat_field_weight(q.x, q.y) > 0.12 or vegetable_patch_weight(q.x, q.y) > 0.12:
		return false
	if _is_on_cobbled_path_or_structure(q.x, q.y):
		return false
	var y: float = terrain_height_at(q.x, q.y)
	var up: Vector3 = terrain_normal_at(q.x, q.y)
	if up.y < 0.80:
		return false
	var side: Vector3 = up.cross(Vector3.FORWARD).normalized()
	var ahead: Vector3 = side.cross(up)
	side *= wide
	var field: Vector2i = Vector2i(floori(q.x / MARKS_FIELD_M), floori(q.y / MARKS_FIELD_M))
	if not _mark_fields.has(field):
		_mark_fields[field] = PackedFloat32Array()
	_mark_fields[field].append_array(PackedFloat32Array([
		side.x, up.x, ahead.x, q.x,
		side.y, up.y, ahead.y, y - 0.02,
		side.z, up.z, ahead.z, q.y,
		(float(picture) + 0.2) / 16.0, (float(petals.x) + 0.2) / 32.0, (float(petals.y) + 0.2) / 32.0, clampf(tone, 0.0, 1.0),
	]))
	return true


func _shade_tuft_map(q: Vector2, radius_m: float, channel: int, strength: float) -> void:
	var half_m: float = 220.0
	var per_m: float = float(MAP_SIDE) / (half_m * 2.0)
	var middle: Vector2 = (q + Vector2.ONE * half_m) * per_m - Vector2.ONE * 0.5
	var radius: float = radius_m * per_m + 0.6
	for y: int in range(maxi(0, ceili(middle.y - radius)), mini(MAP_SIDE - 1, floori(middle.y + radius)) + 1):
		for x: int in range(maxi(0, ceili(middle.x - radius)), mini(MAP_SIDE - 1, floori(middle.x + radius)) + 1):
			var amount: float = 1.0 - Vector2(float(x), float(y)).distance_to(middle) / radius
			if amount > 0.0:
				var at: int = (y * MAP_SIDE + x) * 2 + channel
				_tuft_map[at] = mini(255, _tuft_map[at] + int(amount * strength * 255.0))


func _make_mark_card() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for uv: Vector2 in [Vector2(0, 1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(0, 0), Vector2(1, 0)]:
		st.set_uv(uv)
		st.add_vertex(Vector3(uv.x - 0.5, 1.0 - uv.y, 0.0))
	return st.commit()


# =============================================================================
# 6. MultiMesh Near Grass Blades (exact kit_ph_clover_meadow_patch + painted_grass)
# =============================================================================
func _build_near_grass_blades() -> void:
	var fields: Dictionary[Vector2i, PackedFloat32Array] = {}
	var target_count: int = 10800
	var planted: int = 0
	var tries: int = 0

	while planted < target_count and tries < target_count * 4:
		tries += 1
		var roll: float = _rng.randf()
		var p: Vector2
		if roll < 0.48:
			# Lush foreground meadow near camera (z = +13..+35, x = -28..+28)
			p = Vector2(_rng.randf_range(-28.0, 28.0), _rng.randf_range(13.0, 35.0))
		elif roll < 0.74:
			# Inside the stone walls & immediate wall verge (keeps turf plush around plots & animal lawns!)
			p = Vector2(_rng.randf_range(-17.0, 17.0), _rng.randf_range(-13.5, 15.0))
		else:
			# Midground left & right pastures & hillside slopes up to 64m from camera
			p = Vector2(_rng.randf_range(-36.0, 36.0), _rng.randf_range(-18.0, 14.5))

		if _is_on_cobbled_path_or_structure(p.x, p.y):
			continue
		if dirt_lane_weight(p.x, p.y) > 0.16 or ploughed_field_weight(p.x, p.y) > 0.14:
			continue
		if wheat_field_weight(p.x, p.y) > 0.16 or vegetable_patch_weight(p.x, p.y) > 0.18:
			continue

		var y: float = terrain_height_at(p.x, p.y)
		var sx: float = (terrain_height_at(p.x + 0.5, p.y) - y) * 2.0
		var sz: float = (terrain_height_at(p.x, p.y + 0.5) - y) * 2.0
		if absf(sx) + absf(sz) > 1.45:
			continue

		var inside_wall: bool = wall_ellipse_r(p.x, p.y) < 0.96
		var size: float = _rng.randf_range(0.76, 1.12) if inside_wall else _rng.randf_range(0.96, 1.46)
		var tall_mul: float = _rng.randf_range(0.72, 0.96) if inside_wall else _rng.randf_range(0.88, 1.18)
		var turn: float = _rng.randf() * TAU
		var c: float = cos(turn) * size
		var s: float = sin(turn) * size
		var field: Vector2i = Vector2i(floori(p.x / GRASS_FIELD_M), floori(p.y / GRASS_FIELD_M))
		if not fields.has(field):
			fields[field] = PackedFloat32Array()
		fields[field].append_array(PackedFloat32Array([
			c, 0.0, s, p.x,
			c * sx - s * sz, size * tall_mul, s * sx + c * sz, y,
			-s, 0.0, c, p.y,
			0.0, 0.0, 0.0, _rng.randf(),
		]))
		planted += 1

	var holder: Node3D = Node3D.new()
	holder.name = "CastlePaintedGrassChunks"
	add_child(holder)
	var blades: Mesh = PaintedLook.mesh_of(TrackKitBuilder.KIT_PH_CLOVER_PATCH_GLB)
	var mat: ShaderMaterial = PaintedLook.make_ground("painted_grass.gdshader", {
		"blades": load(TrackKitBuilder.TEX_PH_FOLIAGE_ATLAS),
	})
	for field: Vector2i in fields:
		var node: MultiMeshInstance3D = PaintedLook.many(blades, fields[field], mat)
		node.name = "CastleGrass_%d_%d" % [field.x, field.y]
		node.visibility_range_end = GRASS_TO_M + node.get_aabb().size.length() * 0.5
		holder.add_child(node)


# =============================================================================
# 7. Distant Painted Mountain Ranges (exact Proving Grounds ring technique)
# =============================================================================
func _build_painted_mountains() -> void:
	# [radius, foot_y, top_y, copies, turn, air_amount, air_foot]
	# Camera sits at y=11.4 pitching -10.5 deg (horizon y=11.4 is ~22% down from top of frame).
	# Keeping outer peak tops at y=18..22m and inner foothills at y=4..6m frames the distant range
	# cleanly at ~20-30% from the top, leaving generous radiant open painted sky & cumulus clouds above!
	var rings: Array[Array] = [
		[560.0, -48.0, 24.0, 8.0, 0.11, 0.24, 0.22],
		[365.0, -36.0, 6.5, 10.0, 0.04, 0.09, 0.16],
	]
	for ring: Array in rings:
		var node: MeshInstance3D = MeshInstance3D.new()
		node.name = "CastlePaintedMountains%d" % int(ring[0])
		node.mesh = _ring_mesh(float(ring[0]), float(ring[1]), float(ring[2]))
		node.material_override = PaintedLook.make("painted_mountains.gdshader", {
			"range_tex": load(PaintedLook.TEXTURES + "tex_painted_mountains.png"),
			"copies": float(ring[3]),
			"turn": float(ring[4]),
			"air_amount": float(ring[5]),
			"air_foot": float(ring[6]),
		})
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


func _ring_mesh(radius: float, foot_y: float, top_y: float) -> ArrayMesh:
	const PIECES: int = 144
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i: int in range(PIECES + 1):
		var turn: float = TAU * float(i) / float(PIECES)
		for high: float in [0.0, 1.0]:
			st.set_uv(Vector2(float(i) / float(PIECES), 1.0 - high))
			st.add_vertex(Vector3(sin(turn) * radius, lerpf(foot_y, top_y, high), cos(turn) * radius))
	return st.commit()


# =============================================================================
# 8. Lighting Mood Synchronization (Called by CastleLightingController)
# =============================================================================
func apply_lighting_mood(
	mood_id: String,
	sky_mat: ShaderMaterial,
	cloud_mat: ShaderMaterial,
	sun_dir_fwd: Vector3,
	mood_grade: float
) -> void:
	var by_day: float = clampf(1.0 - mood_grade, 0.0, 1.0)
	var tints: Array = CASTLE_MOOD_TINTS.get(mood_id, CASTLE_MOOD_TINTS["meadowbrook_pavilion"]) as Array
	var m_sun: Vector3 = tints[0] as Vector3
	var m_shade: Vector3 = tints[1] as Vector3

	if cloud_mat != null:
		cloud_mat.set_shader_parameter("painted", by_day)
		cloud_mat.set_shader_parameter("mood_sun", m_sun)

	PaintedLook.share(&"sun_dir_ws", sun_dir_fwd)
	PaintedLook.share(&"mood_sun", m_sun)
	PaintedLook.share(&"mood_shade", m_shade)

	var sky_hor: Color = Color(0.55, 0.78, 0.96, 1.0)
	var sky_top: Color = Color(0.12, 0.42, 0.86, 1.0)
	if sky_mat != null:
		var sh_v: Variant = sky_mat.get_shader_parameter("sky_horizon")
		var st_v: Variant = sky_mat.get_shader_parameter("sky_zenith")
		if sh_v is Color:
			sky_hor = sh_v as Color
		if st_v is Color:
			sky_top = st_v as Color

	var dusk_col: Color = sky_hor.lerp(sky_top, 0.52).srgb_to_linear()
	if mood_id == "sunset_terrace":
		# Keep cool blue-violet atmospheric haze on distant mountains instead of pure orange wash
		dusk_col = Color(0.36, 0.42, 0.72, 1.0).srgb_to_linear()
	elif mood_id == "moonlit_pond":
		# Deep moonlit indigo mountain silhouettes (unmistakably night, yet clearly layered!)
		dusk_col = Color(0.10, 0.17, 0.38, 1.0).srgb_to_linear()

	var air_vec: Vector3 = Vector3(dusk_col.r, dusk_col.g, dusk_col.b).lerp(DAY_AIR * m_sun, by_day)
	PaintedLook.share(&"air_color", air_vec)
	var eve_val: float = 0.38 if mood_id == "moonlit_pond" else (1.0 - by_day) * 0.65
	PaintedLook.share(&"evening", eve_val)
