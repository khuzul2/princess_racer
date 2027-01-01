class_name FineShore
extends RefCounted

## The banks of the brook in smaller pieces. The ground is a grid of 3.65 m, so on a steep bank the water line would run in
## long straight pieces with corners. Every cell of that grid with a piece of shore is cut into PARTS x PARTS smaller ones.
## Towards a cell that stays whole its edge stays straight, so no gap opens.

const PARTS: int = 4
const CELLS_BESIDE: int = 4 # so many cells to each side of the middle of the brook can hold its shore
const BROOK_X: Vector2 = Vector2(-170.0, 43.5) # west of it nobody comes near the brook
const NEAR_WATER_M: float = 0.15
const NEAR_CORNER_M: float = 2.0 # no shore in a cell whose corners are all this much higher, or all lower, than the water

## The heights of the corners of the small pieces, row by row. The key is the number of the cell's first corner in the
## grid of the ground, see PaintedLandscape.height_at().
var cells: Dictionary[int, PackedFloat32Array] = {}

var _row: int = RoyalProvingGrounds.TERRAIN_GRID_N + 1 # corners in a row of the grid
var _cell_m: float = RoyalProvingGrounds.TERRAIN_EXTENT_M / RoyalProvingGrounds.TERRAIN_GRID_N


## rows: the corners of the grid of the ground.
func _init(rows: Array[PackedVector3Array]) -> void:
	var water: float = RoyalProvingGrounds.WATER_SURFACE_Y
	var start: float = -RoyalProvingGrounds.TERRAIN_EXTENT_M * 0.5
	for column: int in range(int((BROOK_X.x - start) / _cell_m), int((BROOK_X.y - start) / _cell_m) + 1):
		var x: float = start + column * _cell_m
		var middle: int = int((RoyalProvingGrounds.sample_brook_center_z(x + _cell_m * 0.5) - start) / _cell_m)
		for line: int in range(middle - CELLS_BESIDE, middle + CELLS_BESIDE + 1):
			var around: Array[float] = [rows[line][column].y, rows[line][column + 1].y, rows[line + 1][column].y, rows[line + 1][column + 1].y]
			if around.min() > water + NEAR_CORNER_M or around.max() < water - NEAR_CORNER_M:
				continue
			var heights: PackedFloat32Array = PackedFloat32Array()
			var low: float = INF
			var high: float = -INF
			for j: int in PARTS + 1:
				for i: int in PARTS + 1:
					var y: float = RoyalProvingGrounds.sample_terrain_height(x + _cell_m * i / PARTS, start + _cell_m * (line + float(j) / PARTS))
					low = minf(low, y)
					high = maxf(high, y)
					heights.append(y)
			if low < water + NEAR_WATER_M and high > water - NEAR_WATER_M:
				cells[line * _row + column] = heights
	for at: int in cells:
		for k: int in range(1, PARTS):
			if not cells.has(at - _row):
				_straighten(at, k, 0, PARTS, float(k) / PARTS)
			if not cells.has(at + _row):
				_straighten(at, PARTS * (PARTS + 1) + k, PARTS * (PARTS + 1), (PARTS + 1) * (PARTS + 1) - 1, float(k) / PARTS)
			if not cells.has(at - 1):
				_straighten(at, k * (PARTS + 1), 0, PARTS * (PARTS + 1), float(k) / PARTS)
			if not cells.has(at + 1):
				_straighten(at, k * (PARTS + 1) + PARTS, PARTS, (PARTS + 1) * (PARTS + 1) - 1, float(k) / PARTS)


func _straighten(at: int, corner: int, from: int, to: int, part: float) -> void:
	cells[at][corner] = lerpf(cells[at][from], cells[at][to], part)


## fx and fz: where in the cell, from 0 to 1.
func height(at: int, fx: float, fz: float) -> float:
	var heights: PackedFloat32Array = cells[at]
	var i: int = mini(int(fx * PARTS), PARTS - 1)
	var j: int = mini(int(fz * PARTS), PARTS - 1)
	var k: int = j * (PARTS + 1) + i
	fx = fx * PARTS - i
	fz = fz * PARTS - j
	return between(heights[k], heights[k + 1], heights[k + PARTS + 2], heights[k + PARTS + 1], fx, fz)


## The height in a square that is cut from its first corner to the one across.
static func between(near: float, right: float, across: float, down: float, fx: float, fz: float) -> float:
	return near + (right - near) * fx + (across - right) * fz if fx >= fz else near + (down - near) * fz + (across - down) * fx


## Draws one cell and adds it to the faces of the solid ground. The other arrays hold what its four corners are like, in
## the order near, right, across, down.
func build(st: SurfaceTool, faces: PackedVector3Array, at: int, corners: PackedVector3Array, normals: PackedVector3Array, looks: PackedColorArray) -> void:
	var points: PackedVector3Array = PackedVector3Array()
	var ways: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	for j: int in PARTS + 1:
		for i: int in PARTS + 1:
			var fx: float = float(i) / PARTS
			var fz: float = float(j) / PARTS
			var p: Vector3 = Vector3(corners[0].x + _cell_m * fx, cells[at][j * (PARTS + 1) + i], corners[0].z + _cell_m * fz)
			points.append(p)
			var on_edge: bool = (j == 0 and not cells.has(at - _row)) or (j == PARTS and not cells.has(at + _row)) \
				or (i == 0 and not cells.has(at - 1)) or (i == PARTS and not cells.has(at + 1)) or (i % PARTS == 0 and j % PARTS == 0)
			if on_edge: # as the whole cell beside it
				ways.append((normals[0] + (normals[1] - normals[0]) * fx + (normals[2] - normals[1]) * fz if fx >= fz
					else normals[0] + (normals[3] - normals[0]) * fz + (normals[2] - normals[3]) * fx).normalized())
			else:
				var hx: float = RoyalProvingGrounds.sample_terrain_height(p.x + 0.45, p.z) - RoyalProvingGrounds.sample_terrain_height(p.x - 0.45, p.z)
				var hz: float = RoyalProvingGrounds.sample_terrain_height(p.x, p.z + 0.45) - RoyalProvingGrounds.sample_terrain_height(p.x, p.z - 0.45)
				ways.append(Vector3(-hx, 0.90, -hz).normalized())
			colors.append(looks[0] + (looks[1] - looks[0]) * fx + (looks[2] - looks[1]) * fz if fx >= fz
				else looks[0] + (looks[3] - looks[0]) * fz + (looks[2] - looks[3]) * fx)
	for j: int in PARTS:
		for i: int in PARTS:
			var k: int = j * (PARTS + 1) + i
			for corner: int in [k, k + 1, k + PARTS + 2, k, k + PARTS + 2, k + PARTS + 1]:
				st.set_normal(ways[corner])
				st.set_color(colors[corner])
				st.set_uv(Vector2(points[corner].x, points[corner].z) * 0.1)
				st.add_vertex(points[corner])
				faces.append(points[corner])
