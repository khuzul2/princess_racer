class_name RaceMinimap
extends Control

## Compact Refined Royal Glass race minimap showing road outline, next gate, player, and rivals.
## Pre-computes the road polyline once per track (zero per-frame mesh/array allocations).

var _road_poly: PackedVector2Array = PackedVector2Array()
var _start_pos_2d: Vector2 = Vector2.ZERO
var _start_perp_2d: Vector2 = Vector2.RIGHT
var _has_track: bool = false

var _min_xz: Vector2 = Vector2.ZERO
var _scale_px_per_m: float = 1.0
var _offset_px: Vector2 = Vector2.ZERO
var _padding_px: float = 14.0
var _header_h_px: float = 20.0

var _player_pos_2d: Vector2 = Vector2.ZERO
var _player_angle_rad: float = 0.0
var _has_player: bool = false

var _next_gate_2d: Vector2 = Vector2.ZERO
var _has_next_gate: bool = false

var _rival_pts_2d: PackedVector2Array = PackedVector2Array()
var _anim_time: float = 0.0

var _panel_style: StyleBoxFlat = null
var _font_sans: Font = null


func setup(size_px: float, padding_px: float, font_sans: Font) -> void:
	_padding_px = maxf(8.0, padding_px)
	_font_sans = font_sans
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(size_px, size_px)
	size = Vector2(size_px, size_px)
	_panel_style = RoyalAtelierThemeBuilder.make_glass_box(
		RoyalAtelierThemeBuilder.GLASS_PANEL_BG,
		RoyalAtelierThemeBuilder.GLASS_BORDER,
		1,
		12,
		0.0,
		0.0,
		10
	)


func configure_track(spline_track: TrackSplineRibbon3D, arch0_pos_ws: Vector3) -> void:
	_road_poly = PackedVector2Array()
	_has_track = false
	if spline_track == null:
		return
	var pts: PackedVector3Array = spline_track.get("_sampled_points") as PackedVector3Array
	if pts == null or pts.size() < 4:
		return

	var min_x: float = INF
	var max_x: float = -INF
	var min_z: float = INF
	var max_z: float = -INF
	var world_xz: PackedVector2Array = PackedVector2Array()
	var step: int = maxi(1, pts.size() / 160)
	for i: int in range(0, pts.size(), step):
		var ws: Vector3 = spline_track.to_global(pts[i])
		world_xz.append(Vector2(ws.x, ws.z))
		min_x = minf(min_x, ws.x)
		max_x = maxf(max_x, ws.x)
		min_z = minf(min_z, ws.z)
		max_z = maxf(max_z, ws.z)

	if world_xz.size() < 3:
		return

	var span_x: float = maxf(1.0, max_x - min_x)
	var span_z: float = maxf(1.0, max_z - min_z)
	var draw_w: float = maxf(32.0, size.x - _padding_px * 2.0)
	var draw_h: float = maxf(32.0, size.y - _padding_px * 2.0 - _header_h_px)
	_scale_px_per_m = minf(draw_w / span_x, draw_h / span_z)
	_min_xz = Vector2(min_x, min_z)
	var used_w: float = span_x * _scale_px_per_m
	var used_h: float = span_z * _scale_px_per_m
	_offset_px = Vector2(
		(size.x - used_w) * 0.5,
		_header_h_px + _padding_px + (draw_h - used_h) * 0.5
	)

	_road_poly.resize(world_xz.size() + 1)
	for i: int in range(world_xz.size()):
		_road_poly[i] = _world_to_map(world_xz[i])
	_road_poly[world_xz.size()] = _road_poly[0]

	_start_pos_2d = _world_to_map(Vector2(arch0_pos_ws.x, arch0_pos_ws.z))
	var best_idx: int = 0
	var best_d2: float = INF
	for i: int in range(world_xz.size()):
		var d2: float = world_xz[i].distance_squared_to(Vector2(arch0_pos_ws.x, arch0_pos_ws.z))
		if d2 < best_d2:
			best_d2 = d2
			best_idx = i
	var p_a: Vector2 = _road_poly[best_idx]
	var p_b: Vector2 = _road_poly[(best_idx + 1) % world_xz.size()]
	var tang_2d: Vector2 = (p_b - p_a).normalized() if p_b.distance_squared_to(p_a) > 1e-4 else Vector2.RIGHT
	_start_perp_2d = Vector2(-tang_2d.y, tang_2d.x)

	_has_track = true
	queue_redraw()


func _world_to_map(xz: Vector2) -> Vector2:
	return _offset_px + (xz - _min_xz) * _scale_px_per_m


func _clamp_to_inner(p: Vector2) -> Vector2:
	var pad: float = 9.0
	return Vector2(
		clampf(p.x, pad, maxf(pad, size.x - pad)),
		clampf(p.y, _header_h_px + pad, maxf(_header_h_px + pad, size.y - pad))
	)


func update_markers(
	player_pos_ws: Vector3,
	player_fwd_xz: Vector2,
	next_gate_pos_ws: Vector3,
	has_next_gate: bool,
	rival_positions_ws: Array[Vector3],
	anim_time: float
) -> void:
	_anim_time = anim_time
	_has_player = true
	_player_pos_2d = _clamp_to_inner(_world_to_map(Vector2(player_pos_ws.x, player_pos_ws.z)))
	if player_fwd_xz.length_squared() > 1e-5:
		_player_angle_rad = atan2(player_fwd_xz.y, player_fwd_xz.x)
	_has_next_gate = has_next_gate
	if has_next_gate:
		_next_gate_2d = _clamp_to_inner(_world_to_map(Vector2(next_gate_pos_ws.x, next_gate_pos_ws.z)))

	var n_riv: int = rival_positions_ws.size()
	if _rival_pts_2d.size() != n_riv:
		_rival_pts_2d.resize(n_riv)
	for i: int in range(n_riv):
		var rp: Vector3 = rival_positions_ws[i]
		_rival_pts_2d[i] = _clamp_to_inner(_world_to_map(Vector2(rp.x, rp.z)))

	if visible:
		queue_redraw()


func get_road_point_count() -> int:
	return _road_poly.size()


func get_rival_marker_count() -> int:
	return _rival_pts_2d.size()


func _draw() -> void:
	if _panel_style != null:
		draw_style_box(_panel_style, Rect2(Vector2.ZERO, size))

	# Subtle title header
	if _font_sans != null:
		draw_string(
			_font_sans,
			Vector2(10.0, 15.0),
			"COURSE MAP",
			HORIZONTAL_ALIGNMENT_LEFT,
			size.x - 20.0,
			10,
			RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD
		)
	draw_line(
		Vector2(10.0, _header_h_px),
		Vector2(size.x - 10.0, _header_h_px),
		RoyalAtelierThemeBuilder.GLASS_DIVIDER,
		1.0
	)

	if not _has_track or _road_poly.size() < 3:
		return

	# Road outline: dark plum backing + warm champagne-ivory core
	draw_polyline(_road_poly, Color(0.05, 0.03, 0.08, 0.92), 6.5, true)
	draw_polyline(_road_poly, Color(0.92, 0.86, 0.72, 0.88), 3.0, true)

	# Start/Finish checkered bar across road
	var sf_a: Vector2 = _start_pos_2d - _start_perp_2d * 6.0
	var sf_b: Vector2 = _start_pos_2d + _start_perp_2d * 6.0
	draw_line(sf_a, sf_b, Color(0.08, 0.05, 0.10, 0.95), 4.0, true)
	draw_line(sf_a, sf_b, Color(1.0, 0.96, 0.86, 0.96), 1.8, true)

	# Next gate marker: pulsing champagne-gold diamond + outer halo ring (distinct shape)
	if _has_next_gate:
		var pulse: float = 0.5 + 0.5 * sin(_anim_time * 4.5)
		var g_r: float = 6.5 + pulse * 2.2
		draw_arc(_next_gate_2d, g_r + 2.5, 0.0, TAU, 20, Color(1.0, 0.86, 0.36, 0.45 + pulse * 0.35), 1.6, true)
		var d_pts: PackedVector2Array = PackedVector2Array([
			_next_gate_2d + Vector2(0.0, -g_r),
			_next_gate_2d + Vector2(g_r * 0.85, 0.0),
			_next_gate_2d + Vector2(0.0, g_r),
			_next_gate_2d + Vector2(-g_r * 0.85, 0.0),
		])
		draw_colored_polygon(d_pts, Color(1.0, 0.88, 0.38, 0.98))
		var d_ol: PackedVector2Array = PackedVector2Array([d_pts[0], d_pts[1], d_pts[2], d_pts[3], d_pts[0]])
		draw_polyline(d_ol, Color(0.14, 0.07, 0.12, 0.95), 1.4, true)

	# Rivals: rose-crimson circles with ivory rim (distinct shape from player triangle)
	for i: int in range(_rival_pts_2d.size()):
		var rp: Vector2 = _rival_pts_2d[i]
		draw_circle(rp, 5.2, Color(0.10, 0.04, 0.08, 0.92))
		draw_circle(rp, 4.0, Color(0.95, 0.34, 0.52, 0.98))
		draw_circle(rp, 1.4, Color(1.0, 0.92, 0.95, 0.95))

	# Player: bold directional arrowhead triangle (distinct shape + heading)
	if _has_player:
		var fwd: Vector2 = Vector2(cos(_player_angle_rad), sin(_player_angle_rad))
		var right: Vector2 = Vector2(-fwd.y, fwd.x)
		var tip: Vector2 = _player_pos_2d + fwd * 8.5
		var bl: Vector2 = _player_pos_2d - fwd * 5.2 - right * 5.8
		var br: Vector2 = _player_pos_2d - fwd * 5.2 + right * 5.8
		var notch: Vector2 = _player_pos_2d - fwd * 2.5
		var p_pts: PackedVector2Array = PackedVector2Array([tip, bl, notch, br])
		draw_colored_polygon(p_pts, Color(0.32, 0.94, 0.68, 1.0))
		var p_ol: PackedVector2Array = PackedVector2Array([tip, bl, notch, br, tip])
		draw_polyline(p_ol, Color(0.06, 0.04, 0.09, 0.96), 1.6, true)
