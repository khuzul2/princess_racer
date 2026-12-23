class_name CoutureLayerBaker
extends Node

## Non-Destructive GPU SubViewport Layer Compositor + 2D SDF Auto-Border Baker (Sprint 2.4)
## Manages live 2D/3D paint strokes, procedural/uploaded stamps, gradients, and Alpha-Scissors cutouts
## in < 0.5 ms per stroke on Vulkan Forward+, with a deterministic CPU raster fallback for --headless CI.

signal layers_changed()

const DEFAULT_BAKE_RES: int = 1024
const MAX_UNDO_SNAPSHOTS: int = 20
const AUTO_BORDER_SHADER_PATH: String = "res://shaders/couture_auto_border_bake.gdshader"

const STAMP_PRESETS: Array[Dictionary] = [
	{"id": "royal_rosette", "label": "Royal Rosette"},
	{"id": "winged_crown", "label": "Winged Crown"},
	{"id": "fleur_crest", "label": "Fleur Crest"},
	{"id": "scallop_lace", "label": "Lace Scallop"},
	{"id": "corset_lacing", "label": "Corset Lacing"},
	{"id": "ribbon_bow", "label": "Ribbon Bow"},
	{"id": "starburst_gem", "label": "Starburst"},
	{"id": "heart_emblem", "label": "Heart Crest"},
]

const CUTTER_SHAPES: Array[Dictionary] = [
	{"id": "brush", "label": "Freehand Scissors"},
	{"id": "scallop_hem", "label": "Scallop Hem Cut"},
	{"id": "sweetheart", "label": "Sweetheart Neck"},
	{"id": "keyhole", "label": "Diamond Keyhole"},
	{"id": "side_slits", "label": "Twin Thigh Slits"},
]


class PaintSurfaceCanvas extends Control:
	var baker: CoutureLayerBaker = null
	var is_cutout_pass: bool = false

	func _draw() -> void:
		if baker == null:
			return
		var sz: Vector2 = size
		if is_cutout_pass:
			# R=1 (keep all fabric initially), G=0, B=0 (trim channel), A=1
			draw_rect(Rect2(Vector2.ZERO, sz), Color(1.0, 0.0, 0.0, 1.0), true)
			for layer: Dictionary in baker.layers:
				if not bool(layer.get("visible", true)):
					continue
				var ltype: String = String(layer.get("type", ""))
				var tchan: int = int(layer.get("target_channel", 0))
				if ltype == "cutout":
					_draw_cutout_layer(layer, sz)
				elif tchan == 1:
					_draw_trim_channel_layer(layer, sz)
		else:
			for layer: Dictionary in baker.layers:
				if not bool(layer.get("visible", true)):
					continue
				var ltype2: String = String(layer.get("type", ""))
				var tchan2: int = int(layer.get("target_channel", 0))
				if ltype2 == "cutout" or tchan2 == 1:
					continue
				_draw_albedo_layer(layer, sz)

	func _draw_albedo_layer(layer: Dictionary, sz: Vector2) -> void:
		var op: float = clampf(float(layer.get("opacity", 1.0)), 0.0, 1.0)
		if op <= 0.002:
			return
		var ltype: String = String(layer.get("type", "paint"))
		var col: Color = CoutureLayerBaker.dict_to_color(layer.get("color", [0.96, 0.82, 0.42, 1.0]))
		col.a *= op

		if ltype == "fill":
			draw_rect(Rect2(Vector2.ZERO, sz), col, true)
		elif ltype == "gradient":
			var col_b: Color = CoutureLayerBaker.dict_to_color(layer.get("color_b", [0.22, 0.06, 0.14, 0.0]))
			col_b.a *= op
			var bands: int = 48
			var bh: float = sz.y / float(bands)
			for bi: int in range(bands):
				var t: float = float(bi) / float(maxi(1, bands - 1))
				draw_rect(Rect2(Vector2(0.0, float(bi) * bh), Vector2(sz.x, bh + 1.0)), col.lerp(col_b, t), true)
		elif ltype == "paint":
			var strokes: Array = layer.get("strokes", []) as Array
			for st_v: Variant in strokes:
				if st_v is Dictionary:
					_draw_stroke_dict(st_v as Dictionary, col, sz, false)
		elif ltype == "stamp":
			_draw_stamp_dict(layer, col, sz)

	func _draw_trim_channel_layer(layer: Dictionary, sz: Vector2) -> void:
		var op: float = clampf(float(layer.get("opacity", 1.0)), 0.0, 1.0)
		var trim_c: Color = Color(1.0, 0.0, op, 1.0)
		# Note: we must preserve R=1 while writing B=op; since CanvasItem blend_mix overwrites RGB,
		# only draw where stroke hits using R=1, G=0, B=op, A=op!
		trim_c = Color(1.0, 0.0, 1.0, op)
		var ltype: String = String(layer.get("type", "paint"))
		if ltype == "paint":
			var strokes: Array = layer.get("strokes", []) as Array
			for st_v: Variant in strokes:
				if st_v is Dictionary:
					_draw_stroke_dict(st_v as Dictionary, trim_c, sz, false)
		elif ltype == "stamp":
			_draw_stamp_dict(layer, trim_c, sz)

	func _draw_cutout_layer(layer: Dictionary, sz: Vector2) -> void:
		var erase_mode: bool = bool(layer.get("erase", true))
		var cut_col: Color = Color(0.0, 0.0, 0.0, 1.0) if erase_mode else Color(1.0, 0.0, 0.0, 1.0)
		var shape_id: String = String(layer.get("shape_id", "brush"))
		if shape_id == "brush":
			var strokes: Array = layer.get("strokes", []) as Array
			for st_v: Variant in strokes:
				if st_v is Dictionary:
					_draw_stroke_dict(st_v as Dictionary, cut_col, sz, true)
		elif shape_id == "scallop_hem":
			var v_cut: float = clampf(float(layer.get("v_cut", 0.68)), 0.18, 0.98)
			var invert_v: bool = bool(layer.get("invert_v", true))
			var cols: int = 96
			var dx: float = sz.x / float(cols)
			for ci: int in range(cols):
				var u_mid: float = (float(ci) + 0.5) / float(cols)
				var wave: float = 0.042 * absf(sin(u_mid * PI * 10.0))
				var eff_v: float = clampf(v_cut - wave, 0.12, 0.99)
				if invert_v:
					# glTF garment UVs: UV.y = 0 is hem, UV.y = 1 is waist -> cut UV.y < (1.0 - eff_v)
					var y_cut_px: float = (1.0 - eff_v) * sz.y
					draw_rect(Rect2(Vector2(float(ci) * dx, 0.0), Vector2(dx + 1.0, y_cut_px)), cut_col, true)
				else:
					var y_cut_px2: float = eff_v * sz.y
					draw_rect(Rect2(Vector2(float(ci) * dx, y_cut_px2), Vector2(dx + 1.0, sz.y - y_cut_px2)), cut_col, true)
		elif shape_id == "sweetheart":
			var invert_v2: bool = bool(layer.get("invert_v", true))
			var depth: float = clampf(float(layer.get("depth", 0.22)), 0.05, 0.50)
			var cols2: int = 80
			var dx2: float = sz.x / float(cols2)
			for ci2: int in range(cols2):
				var u2: float = (float(ci2) + 0.5) / float(cols2)
				# Front center on cylindrical garments is near u=0/1 or u=0.5 depending on shell; apply symmetric arch at u=0.5 and u=0/1
				var d_front: float = minf(absf(u2 - 0.5), minf(u2, 1.0 - u2))
				var arch: float = depth * exp(-pow(d_front / 0.16, 2.0)) * (1.0 - 0.32 * exp(-pow(d_front / 0.035, 2.0)))
				if arch > 0.004:
					if invert_v2:
						draw_rect(Rect2(Vector2(float(ci2) * dx2, (1.0 - arch) * sz.y), Vector2(dx2 + 1.0, arch * sz.y)), cut_col, true)
					else:
						draw_rect(Rect2(Vector2(float(ci2) * dx2, 0.0), Vector2(dx2 + 1.0, arch * sz.y)), cut_col, true)
		elif shape_id == "keyhole":
			var uv_c: Vector2 = CoutureLayerBaker.arr_to_vec2(layer.get("uv_pos", [0.5, 0.72]))
			var rx: float = float(layer.get("scale", 0.07)) * sz.x
			var ry: float = rx * 1.45
			var pts: PackedVector2Array = PackedVector2Array([
				Vector2(uv_c.x * sz.x, uv_c.y * sz.y - ry),
				Vector2(uv_c.x * sz.x + rx, uv_c.y * sz.y),
				Vector2(uv_c.x * sz.x, uv_c.y * sz.y + ry),
				Vector2(uv_c.x * sz.x - rx, uv_c.y * sz.y),
			])
			draw_colored_polygon(pts, cut_col)
		elif shape_id == "side_slits":
			var invert_v3: bool = bool(layer.get("invert_v", true))
			var sl_h: float = clampf(float(layer.get("depth", 0.42)), 0.10, 0.75) * sz.y
			for u_sl: float in [0.22, 0.78]:
				var cx: float = u_sl * sz.x
				var hw: float = 0.036 * sz.x
				var tri: PackedVector2Array = (
					PackedVector2Array([Vector2(cx - hw, 0.0), Vector2(cx + hw, 0.0), Vector2(cx, sl_h)])
					if invert_v3
					else PackedVector2Array([Vector2(cx - hw, sz.y), Vector2(cx + hw, sz.y), Vector2(cx, sz.y - sl_h)])
				)
				draw_colored_polygon(tri, cut_col)

	func _draw_stroke_dict(st: Dictionary, col: Color, sz: Vector2, hard_edge: bool) -> void:
		var pts_raw: Array = st.get("pts", []) as Array
		if pts_raw.is_empty():
			return
		var rad_uv: float = clampf(float(st.get("radius", 0.022)), 0.003, 0.25)
		var rad_px: float = maxf(1.5, rad_uv * sz.x)
		var mirror_x: bool = bool(st.get("mirror_x", false))
		var passes: int = 2 if mirror_x else 1

		for p_idx: int in range(passes):
			var flip: bool = (p_idx == 1)
			var poly: PackedVector2Array = PackedVector2Array()
			for pv: Variant in pts_raw:
				var uv_p: Vector2 = CoutureLayerBaker.arr_to_vec2(pv)
				if flip:
					uv_p.x = 1.0 - uv_p.x
				poly.append(Vector2(uv_p.x * sz.x, uv_p.y * sz.y))
			if poly.size() == 1:
				_draw_dab(poly[0], rad_px, col, hard_edge)
			else:
				for i: int in range(poly.size() - 1):
					var a: Vector2 = poly[i]
					var b: Vector2 = poly[i + 1]
					# Skip cylindrical seam wrap jumps
					if a.distance_to(b) > sz.x * 0.45:
						continue
					if hard_edge:
						draw_line(a, b, col, rad_px * 2.0, false)
						draw_circle(b, rad_px, col)
					else:
						var soft_c: Color = Color(col.r, col.g, col.b, col.a * 0.45)
						draw_line(a, b, soft_c, rad_px * 2.35, true)
						draw_line(a, b, col, rad_px * 1.45, true)
						draw_circle(b, rad_px * 0.72, col)
				_draw_dab(poly[0], rad_px, col, hard_edge)

	func _draw_dab(p: Vector2, rad_px: float, col: Color, hard_edge: bool) -> void:
		if hard_edge:
			draw_circle(p, rad_px, col)
		else:
			draw_circle(p, rad_px * 1.18, Color(col.r, col.g, col.b, col.a * 0.36))
			draw_circle(p, rad_px * 0.76, col)

	func _draw_stamp_dict(layer: Dictionary, col: Color, sz: Vector2) -> void:
		var preset_id: String = String(layer.get("preset_id", "royal_rosette"))
		var uv_p: Vector2 = CoutureLayerBaker.arr_to_vec2(layer.get("uv_pos", [0.22, 0.50]))
		var sc_uv: float = clampf(float(layer.get("scale", 0.085)), 0.015, 0.55)
		var rot_rad: float = deg_to_rad(float(layer.get("rot_deg", 0.0)))
		var mirror_x: bool = bool(layer.get("mirror_x", true))
		var custom_path: String = String(layer.get("custom_png_path", ""))
		var custom_tex: Texture2D = baker.get_cached_sticker_tex(custom_path) if not custom_path.is_empty() else null

		var passes: int = 2 if (mirror_x and absf(uv_p.x - 0.5) > 0.015) else 1
		for p_i: int in range(passes):
			var cur_uv: Vector2 = Vector2(1.0 - uv_p.x, uv_p.y) if p_i == 1 else uv_p
			var cur_rot: float = -rot_rad if p_i == 1 else rot_rad
			var center: Vector2 = Vector2(cur_uv.x * sz.x, cur_uv.y * sz.y)
			var r_px: float = maxf(6.0, sc_uv * sz.x)

			draw_set_transform(center, cur_rot, Vector2.ONE)
			if custom_tex != null:
				draw_texture_rect(custom_tex, Rect2(Vector2(-r_px, -r_px), Vector2(r_px * 2.0, r_px * 2.0)), false, col)
			else:
				_draw_procedural_vector_stamp(preset_id, r_px, col)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _draw_procedural_vector_stamp(preset_id: String, r: float, col: Color) -> void:
		match preset_id:
			"royal_rosette":
				draw_arc(Vector2.ZERO, r, 0.0, TAU, 36, col, maxf(2.0, r * 0.10), true)
				draw_circle(Vector2.ZERO, r * 0.34, col)
				for i: int in range(8):
					var a: float = float(i) * TAU / 8.0
					draw_circle(Vector2(cos(a), sin(a)) * (r * 0.66), r * 0.17, col)
			"winged_crown":
				var base_pts: PackedVector2Array = PackedVector2Array([
					Vector2(-r * 0.72, r * 0.35),
					Vector2(-r * 0.88, -r * 0.32),
					Vector2(-r * 0.36, -r * 0.02),
					Vector2(0.0, -r * 0.68),
					Vector2(r * 0.36, -r * 0.02),
					Vector2(r * 0.88, -r * 0.32),
					Vector2(r * 0.72, r * 0.35),
				])
				draw_colored_polygon(base_pts, col)
				draw_rect(Rect2(Vector2(-r * 0.72, r * 0.42), Vector2(r * 1.44, r * 0.16)), col, true)
			"fleur_crest":
				draw_circle(Vector2(0.0, -r * 0.36), r * 0.32, col)
				draw_circle(Vector2(-r * 0.44, r * 0.05), r * 0.26, col)
				draw_circle(Vector2(r * 0.44, r * 0.05), r * 0.26, col)
				draw_rect(Rect2(Vector2(-r * 0.16, -r * 0.30), Vector2(r * 0.32, r * 0.92)), col, true)
				draw_rect(Rect2(Vector2(-r * 0.52, r * 0.24), Vector2(r * 1.04, r * 0.14)), col, true)
			"scallop_lace":
				for s_i: int in range(-3, 4):
					var cx: float = float(s_i) * r * 0.32
					draw_arc(Vector2(cx, 0.0), r * 0.22, 0.0, PI, 16, col, maxf(2.0, r * 0.08), true)
					draw_circle(Vector2(cx, r * 0.08), r * 0.06, col)
			"corset_lacing":
				var w_l: float = r * 0.46
				var steps: int = 4
				for li: int in range(steps):
					var y0: float = -r * 0.80 + float(li) * (r * 0.42)
					var y1: float = y0 + r * 0.40
					draw_line(Vector2(-w_l, y0), Vector2(w_l, y1), col, maxf(2.0, r * 0.09), true)
					draw_line(Vector2(w_l, y0), Vector2(-w_l, y1), col, maxf(2.0, r * 0.09), true)
			"ribbon_bow":
				var left_loop: PackedVector2Array = PackedVector2Array([
					Vector2(0.0, 0.0), Vector2(-r * 0.86, -r * 0.48), Vector2(-r * 0.86, r * 0.36)
				])
				var right_loop: PackedVector2Array = PackedVector2Array([
					Vector2(0.0, 0.0), Vector2(r * 0.86, -r * 0.48), Vector2(r * 0.86, r * 0.36)
				])
				draw_colored_polygon(left_loop, col)
				draw_colored_polygon(right_loop, col)
				draw_line(Vector2(-r * 0.12, r * 0.08), Vector2(-r * 0.48, r * 0.88), col, maxf(2.5, r * 0.16), true)
				draw_line(Vector2(r * 0.12, r * 0.08), Vector2(r * 0.48, r * 0.88), col, maxf(2.5, r * 0.16), true)
				draw_circle(Vector2.ZERO, r * 0.22, col)
			"starburst_gem":
				for si: int in range(8):
					var ang: float = float(si) * TAU / 8.0
					var rad_s: float = r if (si % 2 == 0) else (r * 0.38)
					var nxt_ang: float = float(si + 1) * TAU / 8.0
					var nxt_r: float = r if ((si + 1) % 2 == 0) else (r * 0.38)
					var tri: PackedVector2Array = PackedVector2Array([
						Vector2.ZERO,
						Vector2(cos(ang), sin(ang)) * rad_s,
						Vector2(cos(nxt_ang), sin(nxt_ang)) * nxt_r,
					])
					draw_colored_polygon(tri, col)
			_:
				# heart_emblem
				draw_circle(Vector2(-r * 0.32, -r * 0.18), r * 0.38, col)
				draw_circle(Vector2(r * 0.32, -r * 0.18), r * 0.38, col)
				var htri: PackedVector2Array = PackedVector2Array([
					Vector2(-r * 0.68, -r * 0.04),
					Vector2(r * 0.68, -r * 0.04),
					Vector2(0.0, r * 0.78),
				])
				draw_colored_polygon(htri, col)


var bake_resolution: int = DEFAULT_BAKE_RES
var layers: Array[Dictionary] = []
var auto_border_mode: int = 1
var auto_border_px: float = 5.5

var _undo_stack: Array[Array] = []
var _sticker_cache: Dictionary = {}

var _paint_vp: SubViewport = null
var _paint_canvas: PaintSurfaceCanvas = null
var _cutout_raw_vp: SubViewport = null
var _cutout_raw_canvas: PaintSurfaceCanvas = null
var _cutout_border_vp: SubViewport = null
var _border_mat: ShaderMaterial = null
var _is_headless_dummy: bool = false


func _ready() -> void:
	_is_headless_dummy = (
		DisplayServer.get_name() == "headless"
		or RenderingServer.get_current_rendering_driver_name().to_lower().contains("dummy")
	)
	_setup_subviewports()


func _setup_subviewports() -> void:
	if _paint_vp != null:
		return
	var res_v: Vector2i = Vector2i(bake_resolution, bake_resolution)

	_paint_vp = SubViewport.new()
	_paint_vp.name = "CouturePaintVP"
	_paint_vp.size = res_v
	_paint_vp.transparent_bg = true
	_paint_vp.disable_3d = true
	_paint_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_paint_vp)

	_paint_canvas = PaintSurfaceCanvas.new()
	_paint_canvas.baker = self
	_paint_canvas.is_cutout_pass = false
	_paint_canvas.position = Vector2.ZERO
	_paint_canvas.size = Vector2(res_v)
	_paint_vp.add_child(_paint_canvas)

	_cutout_raw_vp = SubViewport.new()
	_cutout_raw_vp.name = "CoutureCutoutRawVP"
	_cutout_raw_vp.size = res_v
	_cutout_raw_vp.transparent_bg = false
	_cutout_raw_vp.disable_3d = true
	_cutout_raw_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_cutout_raw_vp)

	_cutout_raw_canvas = PaintSurfaceCanvas.new()
	_cutout_raw_canvas.baker = self
	_cutout_raw_canvas.is_cutout_pass = true
	_cutout_raw_canvas.position = Vector2.ZERO
	_cutout_raw_canvas.size = Vector2(res_v)
	_cutout_raw_vp.add_child(_cutout_raw_canvas)

	_cutout_border_vp = SubViewport.new()
	_cutout_border_vp.name = "CoutureCutoutBorderVP"
	_cutout_border_vp.size = res_v
	_cutout_border_vp.transparent_bg = false
	_cutout_border_vp.disable_3d = true
	_cutout_border_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_cutout_border_vp)

	var border_rect: ColorRect = ColorRect.new()
	border_rect.position = Vector2.ZERO
	border_rect.size = Vector2(res_v)
	var b_sh: Shader = ResourceLoader.load(AUTO_BORDER_SHADER_PATH) as Shader
	if b_sh != null:
		_border_mat = ShaderMaterial.new()
		_border_mat.shader = b_sh
		_border_mat.set_shader_parameter("raw_mask_tex", _cutout_raw_vp.get_texture())
		_border_mat.set_shader_parameter("border_width_px", auto_border_px)
		_border_mat.set_shader_parameter("border_mode", auto_border_mode)
		_border_mat.set_shader_parameter("tex_size", Vector2(res_v))
		border_rect.material = _border_mat
	_cutout_border_vp.add_child(border_rect)


func get_live_paint_texture() -> Texture2D:
	_setup_subviewports()
	return _paint_vp.get_texture()


func get_live_cutout_border_texture() -> Texture2D:
	_setup_subviewports()
	return _cutout_border_vp.get_texture()


func set_auto_border_settings(mode: int, width_px: float) -> void:
	auto_border_mode = clampi(mode, 0, 3)
	auto_border_px = clampf(width_px, 0.0, 20.0)
	if _border_mat != null:
		_border_mat.set_shader_parameter("border_mode", auto_border_mode)
		_border_mat.set_shader_parameter("border_width_px", auto_border_px)
	request_rebake()


func request_rebake() -> void:
	_setup_subviewports()
	if _paint_canvas != null:
		_paint_canvas.queue_redraw()
	if _cutout_raw_canvas != null:
		_cutout_raw_canvas.queue_redraw()
	if _paint_vp != null:
		_paint_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _cutout_raw_vp != null:
		_cutout_raw_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _cutout_border_vp != null:
		_cutout_border_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	layers_changed.emit()


func push_undo_state() -> void:
	var snap: Array = []
	for l: Dictionary in layers:
		snap.append(l.duplicate(true))
	_undo_stack.append(snap)
	while _undo_stack.size() > MAX_UNDO_SNAPSHOTS:
		_undo_stack.remove_at(0)


func can_undo() -> bool:
	return not _undo_stack.is_empty()


func undo_step() -> bool:
	if _undo_stack.is_empty():
		return false
	var prev: Array = _undo_stack.pop_back()
	layers.clear()
	for item: Variant in prev:
		if item is Dictionary:
			layers.append((item as Dictionary).duplicate(true))
	request_rebake()
	return true


func load_layers_from_design(des: CustomGarmentDesign) -> void:
	_undo_stack.clear()
	layers.clear()
	if des != null:
		auto_border_mode = des.auto_border_mode
		auto_border_px = des.auto_border_px
		for item: Dictionary in des.layers_data:
			layers.append(item.duplicate(true))
	set_auto_border_settings(auto_border_mode, auto_border_px)


func clear_all_layers(record_undo: bool = true) -> void:
	if record_undo and not layers.is_empty():
		push_undo_state()
	layers.clear()
	request_rebake()


func has_any_cutout_layers() -> bool:
	for l: Dictionary in layers:
		if bool(l.get("visible", true)) and String(l.get("type", "")) == "cutout":
			return true
	return false


func add_stamp_layer(
	preset_id: String,
	uv_pos: Vector2,
	scale_uv: float,
	rot_deg: float,
	col: Color,
	mirror_x: bool,
	target_channel: int = 0,
	custom_png_path: String = ""
) -> int:
	push_undo_state()
	var lbl: String = "Custom Sticker" if not custom_png_path.is_empty() else preset_id.capitalize()
	var entry: Dictionary = {
		"name": "Stamp: %s" % lbl,
		"type": "stamp",
		"visible": true,
		"opacity": 1.0,
		"target_channel": target_channel,
		"preset_id": preset_id,
		"uv_pos": [uv_pos.x, uv_pos.y],
		"scale": scale_uv,
		"rot_deg": rot_deg,
		"color": color_to_arr(col),
		"mirror_x": mirror_x,
		"custom_png_path": custom_png_path,
	}
	layers.append(entry)
	request_rebake()
	return layers.size() - 1


func add_gradient_or_fill_layer(is_gradient: bool, col_a: Color, col_b: Color, opacity: float = 0.85) -> int:
	push_undo_state()
	var entry: Dictionary = {
		"name": "Ombre Gradient" if is_gradient else "Color Wash Fill",
		"type": "gradient" if is_gradient else "fill",
		"visible": true,
		"opacity": opacity,
		"target_channel": 0,
		"color": color_to_arr(col_a),
		"color_b": color_to_arr(col_b),
	}
	layers.append(entry)
	request_rebake()
	return layers.size() - 1


func add_parametric_cutter_layer(shape_id: String, param_val: float, invert_v: bool = true) -> int:
	push_undo_state()
	var entry: Dictionary = {
		"name": "Scissors: %s" % shape_id.capitalize(),
		"type": "cutout",
		"shape_id": shape_id,
		"visible": true,
		"erase": true,
		"v_cut": param_val,
		"depth": param_val,
		"uv_pos": [0.5, 0.72],
		"scale": 0.075,
		"invert_v": invert_v,
	}
	layers.append(entry)
	request_rebake()
	return layers.size() - 1


func begin_brush_stroke(
	is_cutout: bool,
	erase_cutout: bool,
	uv_pt: Vector2,
	radius_uv: float,
	col: Color,
	mirror_x: bool,
	target_channel: int = 0
) -> int:
	push_undo_state()
	var stroke_dict: Dictionary = {
		"pts": [[uv_pt.x, uv_pt.y]],
		"radius": radius_uv,
		"mirror_x": mirror_x,
	}
	# Reuse top paint/cutout brush layer if matching color & mode to keep layer list tidy, or create new layer
	if not layers.is_empty():
		var top: Dictionary = layers[layers.size() - 1]
		if is_cutout and String(top.get("type", "")) == "cutout" and String(top.get("shape_id", "")) == "brush" and bool(top.get("erase", true)) == erase_cutout:
			(top["strokes"] as Array).append(stroke_dict)
			request_rebake()
			return layers.size() - 1
		if (not is_cutout) and String(top.get("type", "")) == "paint" and int(top.get("target_channel", 0)) == target_channel:
			var prev_c: Color = dict_to_color(top.get("color", [1, 1, 1, 1]))
			if prev_c.is_equal_approx(col):
				(top["strokes"] as Array).append(stroke_dict)
				request_rebake()
				return layers.size() - 1

	var new_layer: Dictionary = (
		{
			"name": "Alpha-Scissors Cut" if erase_cutout else "Fabric Restore Brush",
			"type": "cutout",
			"shape_id": "brush",
			"visible": true,
			"erase": erase_cutout,
			"strokes": [stroke_dict],
		}
		if is_cutout
		else {
			"name": ("Gold Trim Brush" if target_channel == 1 else "Paint Brush Layer"),
			"type": "paint",
			"visible": true,
			"opacity": 1.0,
			"target_channel": target_channel,
			"color": color_to_arr(col),
			"strokes": [stroke_dict],
		}
	)
	layers.append(new_layer)
	request_rebake()
	return layers.size() - 1


func append_brush_point(layer_idx: int, uv_pt: Vector2) -> void:
	if layer_idx < 0 or layer_idx >= layers.size():
		return
	var l: Dictionary = layers[layer_idx]
	if not (l.get("strokes") is Array):
		return
	var strokes: Array = l["strokes"] as Array
	if strokes.is_empty():
		return
	var st: Dictionary = strokes[strokes.size() - 1] as Dictionary
	var pts: Array = st["pts"] as Array
	if not pts.is_empty():
		var last_uv: Vector2 = arr_to_vec2(pts[pts.size() - 1])
		if last_uv.distance_to(uv_pt) < 0.003:
			return
	pts.append([uv_pt.x, uv_pt.y])
	request_rebake()


func remove_layer(idx: int) -> void:
	if idx < 0 or idx >= layers.size():
		return
	push_undo_state()
	layers.remove_at(idx)
	request_rebake()


func toggle_layer_visible(idx: int) -> void:
	if idx < 0 or idx >= layers.size():
		return
	layers[idx]["visible"] = not bool(layers[idx].get("visible", true))
	request_rebake()


func get_cached_sticker_tex(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _sticker_cache.has(path):
		return _sticker_cache[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = ResourceLoader.load(path) as Texture2D
	if tex == null:
		var abs_p: String = ProjectSettings.globalize_path(path) if path.begins_with("user://") or path.begins_with("res://") else path
		if FileAccess.file_exists(abs_p):
			var img: Image = Image.load_from_file(abs_p)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_sticker_cache[path] = tex
	return tex


## Flattens the non-destructive layer stack into two portable RGBA8 Images:
##   ["paint"]  -> albedo_cutout_rgba.png (RGB = painted color/stamps, A = opacity)
##   ["border"] -> cutout_border_rgba.png (R = Alpha-Scissors keep mask, G = SDF auto-border piping, B = trim dye channel)
## Automatically falls back to deterministic CPU rasterization when running under --headless Dummy driver!
func bake_flattened_images() -> Dictionary:
	_setup_subviewports()
	if not _is_headless_dummy and _paint_vp != null and _cutout_border_vp != null:
		var p_img: Image = _paint_vp.get_texture().get_image()
		var b_img: Image = _cutout_border_vp.get_texture().get_image()
		if p_img != null and not p_img.is_empty() and b_img != null and not b_img.is_empty():
			p_img.convert(Image.FORMAT_RGBA8)
			b_img.convert(Image.FORMAT_RGBA8)
			return {"paint": p_img, "border": b_img}
	return _bake_images_software_fallback(512)


func _bake_images_software_fallback(res: int) -> Dictionary:
	var p_img: Image = Image.create(res, res, false, Image.FORMAT_RGBA8)
	p_img.fill(Color(0, 0, 0, 0))
	var b_img: Image = Image.create(res, res, false, Image.FORMAT_RGBA8)
	b_img.fill(Color(1.0, 0.0, 0.0, 1.0))

	for layer: Dictionary in layers:
		if not bool(layer.get("visible", true)):
			continue
		var ltype: String = String(layer.get("type", "paint"))
		var tchan: int = int(layer.get("target_channel", 0))
		var op: float = clampf(float(layer.get("opacity", 1.0)), 0.0, 1.0)
		var col: Color = dict_to_color(layer.get("color", [0.96, 0.82, 0.42, 1.0]))
		col.a *= op

		if ltype == "fill":
			for y: int in range(res):
				for x: int in range(res):
					var dst: Color = p_img.get_pixel(x, y)
					p_img.set_pixel(x, y, dst.lerp(Color(col.r, col.g, col.b, 1.0), col.a))
		elif ltype == "gradient":
			var cb: Color = dict_to_color(layer.get("color_b", [0.2, 0.05, 0.12, 0.0]))
			cb.a *= op
			for y2: int in range(res):
				var gc: Color = col.lerp(cb, float(y2) / float(maxi(1, res - 1)))
				for x2: int in range(res):
					var dst2: Color = p_img.get_pixel(x2, y2)
					p_img.set_pixel(x2, y2, dst2.lerp(Color(gc.r, gc.g, gc.b, 1.0), gc.a))
		elif ltype == "paint":
			for st_v: Variant in (layer.get("strokes", []) as Array):
				if st_v is Dictionary:
					_raster_stroke_cpu(p_img if tchan == 0 else b_img, st_v as Dictionary, col, res, false, tchan == 1)
		elif ltype == "stamp":
			var uv_p: Vector2 = arr_to_vec2(layer.get("uv_pos", [0.22, 0.50]))
			var rad_px: int = maxi(4, int(round(float(layer.get("scale", 0.085)) * float(res))))
			var mirror: bool = bool(layer.get("mirror_x", true))
			var centers: Array[Vector2] = [uv_p]
			if mirror and absf(uv_p.x - 0.5) > 0.015:
				centers.append(Vector2(1.0 - uv_p.x, uv_p.y))
			for cuv: Vector2 in centers:
				_raster_disc_cpu(p_img if tchan == 0 else b_img, Vector2(cuv.x * float(res), cuv.y * float(res)), float(rad_px), col, res, false, tchan == 1)
		elif ltype == "cutout":
			var erase_m: bool = bool(layer.get("erase", true))
			var shape_id: String = String(layer.get("shape_id", "brush"))
			var c_val: Color = Color(0.0, 0.0, 0.0, 1.0) if erase_m else Color(1.0, 0.0, 0.0, 1.0)
			if shape_id == "brush":
				for st_c: Variant in (layer.get("strokes", []) as Array):
					if st_c is Dictionary:
						_raster_stroke_cpu(b_img, st_c as Dictionary, c_val, res, true, false)
			elif shape_id == "scallop_hem":
				var v_cut: float = clampf(float(layer.get("v_cut", 0.68)), 0.18, 0.98)
				var inv_v: bool = bool(layer.get("invert_v", true))
				for x_s: int in range(res):
					var u_n: float = (float(x_s) + 0.5) / float(res)
					var eff_v: float = clampf(v_cut - 0.042 * absf(sin(u_n * PI * 10.0)), 0.12, 0.99)
					var y_lim: int = int(round((1.0 - eff_v) * float(res))) if inv_v else int(round(eff_v * float(res)))
					if inv_v:
						for y_s: int in range(clampi(y_lim, 0, res)):
							b_img.set_pixel(x_s, y_s, c_val)
					else:
						for y_s2: int in range(clampi(y_lim, 0, res), res):
							b_img.set_pixel(x_s, y_s2, c_val)

	# Compute 2D auto-border ring in G channel around any R < 0.5 cutout edges
	if auto_border_mode > 0 and auto_border_px > 0.25:
		var rad_b: int = clampi(int(round(auto_border_px * float(res) / 1024.0)), 1, 8)
		var r_copy: PackedByteArray = PackedByteArray()
		r_copy.resize(res * res)
		for y_c: int in range(res):
			for x_c: int in range(res):
				r_copy[y_c * res + x_c] = 1 if b_img.get_pixel(x_c, y_c).r >= 0.5 else 0
		for y_b: int in range(res):
			for x_b: int in range(res):
				if r_copy[y_b * res + x_b] == 0:
					continue
				var near_cut: bool = false
				for dy: int in [-rad_b, 0, rad_b]:
					for dx: int in [-rad_b, 0, rad_b]:
						if dx == 0 and dy == 0:
							continue
						var nx: int = clampi(x_b + dx, 0, res - 1)
						var ny: int = clampi(y_b + dy, 0, res - 1)
						if r_copy[ny * res + nx] == 0:
							near_cut = true
							break
					if near_cut:
						break
				if near_cut:
					var cur_px: Color = b_img.get_pixel(x_b, y_b)
					cur_px.g = 1.0
					b_img.set_pixel(x_b, y_b, cur_px)

	return {"paint": p_img, "border": b_img}


static func _raster_stroke_cpu(img: Image, st: Dictionary, col: Color, res: int, is_cut: bool, is_trim: bool) -> void:
	var pts: Array = st.get("pts", []) as Array
	var rad_px: float = maxf(1.5, float(st.get("radius", 0.022)) * float(res))
	var mirror: bool = bool(st.get("mirror_x", false))
	var passes: int = 2 if mirror else 1
	for p_i: int in range(passes):
		var flip: bool = (p_i == 1)
		for i: int in range(pts.size()):
			var uv0: Vector2 = arr_to_vec2(pts[i])
			if flip:
				uv0.x = 1.0 - uv0.x
			var p0: Vector2 = uv0 * float(res)
			_raster_disc_cpu(img, p0, rad_px, col, res, is_cut, is_trim)
			if i + 1 < pts.size():
				var uv1: Vector2 = arr_to_vec2(pts[i + 1])
				if flip:
					uv1.x = 1.0 - uv1.x
				var p1: Vector2 = uv1 * float(res)
				var dist: float = p0.distance_to(p1)
				if dist < float(res) * 0.45 and dist > 1.0:
					var steps: int = maxi(1, int(ceil(dist / maxf(1.0, rad_px * 0.5))))
					for s: int in range(1, steps):
						_raster_disc_cpu(img, p0.lerp(p1, float(s) / float(steps)), rad_px, col, res, is_cut, is_trim)


static func _raster_disc_cpu(img: Image, center: Vector2, rad: float, col: Color, res: int, is_cut: bool, is_trim: bool) -> void:
	var x0: int = clampi(int(floor(center.x - rad)), 0, res - 1)
	var x1: int = clampi(int(ceil(center.x + rad)), 0, res - 1)
	var y0: int = clampi(int(floor(center.y - rad)), 0, res - 1)
	var y1: int = clampi(int(ceil(center.y + rad)), 0, res - 1)
	var r2: float = rad * rad
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			var d2: float = Vector2(float(x) - center.x, float(y) - center.y).length_squared()
			if d2 <= r2:
				if is_cut:
					var prev_c: Color = img.get_pixel(x, y)
					prev_c.r = col.r
					img.set_pixel(x, y, prev_c)
				elif is_trim:
					var prev_t: Color = img.get_pixel(x, y)
					prev_t.b = maxf(prev_t.b, col.a)
					img.set_pixel(x, y, prev_t)
				else:
					var prev_p: Color = img.get_pixel(x, y)
					var out_a: float = clampf(prev_p.a + col.a * (1.0 - prev_p.a), 0.0, 1.0)
					var out_rgb: Color = prev_p.lerp(col, col.a)
					img.set_pixel(x, y, Color(out_rgb.r, out_rgb.g, out_rgb.b, out_a))


static func color_to_arr(c: Color) -> Array[float]:
	return [c.r, c.g, c.b, c.a]


static func dict_to_color(v: Variant) -> Color:
	if v is Array and (v as Array).size() >= 3:
		var a: Array = v as Array
		var alpha: float = float(a[3]) if a.size() >= 4 else 1.0
		return Color(float(a[0]), float(a[1]), float(a[2]), alpha)
	return Color.WHITE


static func arr_to_vec2(v: Variant) -> Vector2:
	if v is Array and (v as Array).size() >= 2:
		var a: Array = v as Array
		return Vector2(clampf(float(a[0]), 0.0, 1.0), clampf(float(a[1]), 0.0, 1.0))
	return Vector2(0.5, 0.5)
