class_name RoyalAtelierThemeBuilder
extends RefCounted

enum ThemeSkin {
	TWILIGHT_VELVET = 0,
	STORYBOOK_IVORY = 1,
}

static var _icon_cache: Dictionary = {}


static func get_palette(skin_id: int) -> Dictionary:
	if skin_id == ThemeSkin.STORYBOOK_IVORY:
		return {
			"name": "Storybook",
			"panel_bg": Color(0.98, 0.94, 0.87, 0.96),
			"panel_border": Color(0.84, 0.66, 0.26, 1.0),
			"panel_shadow": Color(0.18, 0.08, 0.14, 0.34),
			"card_bg": Color(0.95, 0.89, 0.80, 1.0),
			"card_hover": Color(0.97, 0.84, 0.88, 1.0),
			"card_active": Color(0.82, 0.18, 0.36, 1.0),
			"card_active_border": Color(0.96, 0.78, 0.30, 1.0),
			"banner_bg": Color(0.80, 0.16, 0.34, 1.0),
			"cta_bg": Color(0.14, 0.54, 0.38, 1.0),
			"cta_hover": Color(0.18, 0.64, 0.44, 1.0),
			"text_primary": Color(0.28, 0.12, 0.18, 1.0),
			"text_muted": Color(0.50, 0.30, 0.34, 1.0),
			"text_accent": Color(0.68, 0.16, 0.30, 1.0),
			"text_on_active": Color(1.0, 0.98, 0.92, 1.0),
			"icon_ink": Color(0.24, 0.10, 0.16, 1.0),
			"icon_accent": Color(0.84, 0.24, 0.42, 1.0),
			"crest_gold": Color(0.84, 0.62, 0.20, 1.0),
			"slider_bg": Color(0.84, 0.76, 0.66, 1.0),
			"slider_fill": Color(0.84, 0.20, 0.38, 1.0),
		}
	return {
		"name": "Velvet",
		"panel_bg": Color(0.13, 0.06, 0.16, 0.91),
		"panel_border": Color(0.90, 0.74, 0.38, 0.96),
		"panel_shadow": Color(0.04, 0.01, 0.06, 0.55),
		"card_bg": Color(0.20, 0.10, 0.24, 0.94),
		"card_hover": Color(0.34, 0.14, 0.30, 0.98),
		"card_active": Color(0.74, 0.16, 0.34, 1.0),
		"card_active_border": Color(0.98, 0.84, 0.44, 1.0),
		"banner_bg": Color(0.58, 0.11, 0.26, 0.98),
		"cta_bg": Color(0.12, 0.50, 0.36, 1.0),
		"cta_hover": Color(0.16, 0.60, 0.44, 1.0),
		"text_primary": Color(0.99, 0.96, 0.90, 1.0),
		"text_muted": Color(0.86, 0.76, 0.80, 1.0),
		"text_accent": Color(0.98, 0.84, 0.46, 1.0),
		"text_on_active": Color(1.0, 0.98, 0.93, 1.0),
		"icon_ink": Color(0.22, 0.10, 0.15, 1.0),
		"icon_accent": Color(0.86, 0.26, 0.44, 1.0),
		"crest_gold": Color(0.98, 0.82, 0.42, 1.0),
		"slider_bg": Color(0.28, 0.17, 0.32, 1.0),
		"slider_fill": Color(0.90, 0.70, 0.32, 1.0),
	}


static func make_panel_style(pal: Dictionary, radius: int = 16, pad: float = 12.0) -> StyleBoxFlat:
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = pal["panel_bg"] as Color
	st.border_color = pal["panel_border"] as Color
	st.set_border_width_all(3)
	st.set_corner_radius_all(radius)
	st.shadow_color = pal["panel_shadow"] as Color
	st.shadow_size = 12
	st.shadow_offset = Vector2(0, 4)
	st.content_margin_left = pad
	st.content_margin_right = pad
	st.content_margin_top = pad
	st.content_margin_bottom = pad
	return st


static func make_card_style(pal: Dictionary, is_active: bool, is_hover: bool = false, radius: int = 10) -> StyleBoxFlat:
	var st: StyleBoxFlat = StyleBoxFlat.new()
	if is_active:
		st.bg_color = pal["card_active"] as Color
		st.border_color = pal["card_active_border"] as Color
		st.set_border_width_all(2)
		st.shadow_color = Color((pal["card_active_border"] as Color).r, (pal["card_active_border"] as Color).g, (pal["card_active_border"] as Color).b, 0.35)
		st.shadow_size = 5
	elif is_hover:
		st.bg_color = pal["card_hover"] as Color
		st.border_color = pal["card_active_border"] as Color
		st.set_border_width_all(2)
	else:
		st.bg_color = pal["card_bg"] as Color
		st.border_color = (pal["panel_border"] as Color) * Color(1.0, 1.0, 1.0, 0.58)
		st.set_border_width_all(1)
	st.set_corner_radius_all(radius)
	st.content_margin_left = 5.0
	st.content_margin_right = 5.0
	st.content_margin_top = 4.0
	st.content_margin_bottom = 4.0
	return st


static func make_cta_style(pal: Dictionary, is_hover: bool = false) -> StyleBoxFlat:
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = (pal["cta_hover"] if is_hover else pal["cta_bg"]) as Color
	st.border_color = pal["card_active_border"] as Color
	st.set_border_width_all(2)
	st.set_corner_radius_all(11)
	st.shadow_color = Color(0.05, 0.02, 0.06, 0.40)
	st.shadow_size = 6
	st.content_margin_left = 10.0
	st.content_margin_right = 10.0
	st.content_margin_top = 5.0
	st.content_margin_bottom = 5.0
	return st


static func make_slider_styles(pal: Dictionary) -> Dictionary:
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = pal["slider_bg"] as Color
	bg.set_corner_radius_all(4)
	bg.content_margin_top = 3.0
	bg.content_margin_bottom = 3.0
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = pal["slider_fill"] as Color
	fill.set_corner_radius_all(4)
	fill.content_margin_top = 3.0
	fill.content_margin_bottom = 3.0
	return {"bg": bg, "fill": fill, "grabber": get_diamond_grabber(pal["card_active_border"] as Color, pal["card_active"] as Color)}


static func get_diamond_grabber(border_col: Color, fill_col: Color) -> ImageTexture:
	var key: String = "grabber2:%s:%s" % [border_col.to_html(true), fill_col.to_html(true)]
	if _icon_cache.has(key):
		return _icon_cache[key] as ImageTexture
	var s: int = 36
	var img: Image = Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c: float = float(s) * 0.5
	for y: int in range(s):
		for x: int in range(s):
			var d: float = (absf(float(x) + 0.5 - c) + absf(float(y) + 0.5 - c)) / (c * 0.84)
			if d <= 1.0:
				var col: Color = border_col if d > 0.68 else fill_col
				if d < 0.35 and float(y) < c:
					col = col.lerp(Color(1, 1, 1, 1), 0.38)
				col.a = clampf((1.0 - d) * 6.0, 0.0, 1.0)
				img.set_pixel(x, y, col)
	img.resize(18, 18, Image.INTERPOLATE_LANCZOS)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_icon_cache[key] = tex
	return tex


static func get_medallion_icon(primary: Color, secondary: Color, border_col: Color, dual_ring: bool = false) -> ImageTexture:
	var key: String = "cab32:%s:%s:%s:%d" % [primary.to_html(true), secondary.to_html(true), border_col.to_html(true), int(dual_ring)]
	if _icon_cache.has(key):
		return _icon_cache[key] as ImageTexture
	var s: int = 64
	var img: Image = Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c: float = float(s) * 0.5
	var r_max: float = c - 2.0
	for y: int in range(s):
		for x: int in range(s):
			var dx: float = (float(x) + 0.5 - c) / r_max
			var dy: float = (float(y) + 0.5 - c) / r_max
			var r: float = sqrt(dx * dx + dy * dy)
			if r <= 1.03:
				var a: float = clampf((1.03 - r) * 16.0, 0.0, 1.0)
				var col: Color = border_col
				# Embossed gold outer ring bevel
				if r >= 0.84:
					var bevel: float = clampf(0.85 - (dx + dy) * 0.30, 0.55, 1.25)
					col = Color(clampf(border_col.r * bevel, 0.0, 1.0), clampf(border_col.g * bevel, 0.0, 1.0), clampf(border_col.b * bevel, 0.0, 1.0), 1.0)
				elif r >= 0.77:
					# Dark inner bezel
					col = Color(0.10, 0.05, 0.12, 1.0)
				else:
					var ir: float = r / 0.77
					if dual_ring:
						var t: float = clampf(dy * 0.55 + 0.5, 0.0, 1.0)
						col = primary.lerp(secondary, smoothstep(0.18, 0.85, t))
						if ir < 0.28:
							col = Color(0.07, 0.04, 0.08, 1.0)
						elif ir > 0.86:
							col = col.darkened(0.42)
					else:
						# Diagonal 2-tone split for dual-color swatches, smooth gradient for single color
						var diag: float = smoothstep(-0.08, 0.08, dx * 0.6 + dy * 0.8)
						col = primary.lerp(secondary, diag)
						col = col.darkened(ir * ir * 0.18)
					# Glossy cabochon crescent specular highlight
					var spec_d: float = Vector2((dx + 0.26) / 0.30, (dy + 0.32) / 0.18).length()
					if spec_d < 1.0:
						col = col.lerp(Color(1.0, 0.99, 0.97, 1.0), clampf((1.0 - spec_d) * 0.95, 0.0, 0.92))
					var dot_d: float = Vector2(dx - 0.26, dy - 0.28).length()
					if dot_d < 0.11:
						col = col.lerp(Color(1.0, 1.0, 1.0, 1.0), 0.75)
				col.a = a
				img.set_pixel(x, y, col)
	img.resize(32, 32, Image.INTERPOLATE_LANCZOS)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_icon_cache[key] = tex
	return tex


static func get_crest_icon(cat_idx: int, gold_col: Color, active: bool) -> ImageTexture:
	var key: String = "crest:%d:%s:%d" % [cat_idx, gold_col.to_html(true), int(active)]
	if _icon_cache.has(key):
		return _icon_cache[key] as ImageTexture
	var s: int = 52
	var img: Image = Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var main_c: Color = Color(1.0, 0.97, 0.88, 1.0) if active else gold_col
	var hi_c: Color = main_c.lightened(0.28)
	match cat_idx:
		0: # Body: graceful royal hourglass silhouette
			_draw_disc(img, Vector2(26, 11), 5.0, main_c)
			_draw_poly(img, [Vector2(16, 18), Vector2(36, 18), Vector2(30, 29), Vector2(35, 44), Vector2(17, 44), Vector2(22, 29), Vector2(16, 18)], main_c, 2.4)
		1: # Face: cameo portrait oval + subtle smile
			_draw_circle(img, Vector2(26, 25), 14.0, main_c, 2.6)
			_draw_disc(img, Vector2(21, 22), 2.0, hi_c)
			_draw_disc(img, Vector2(31, 22), 2.0, hi_c)
			_draw_poly(img, [Vector2(22, 31), Vector2(26, 33), Vector2(30, 31)], hi_c, 1.8)
		2: # Eyes: ornate anime eye crest
			_draw_poly(img, [Vector2(8, 26), Vector2(26, 14), Vector2(44, 26), Vector2(26, 36), Vector2(8, 26)], main_c, 2.5)
			_draw_disc(img, Vector2(26, 25), 7.0, main_c)
			_draw_disc(img, Vector2(23, 22), 2.4, Color(0.15, 0.06, 0.14, 1.0))
		3: # Makeup: royal 4-point sparkle + lipstick wand
			_draw_seg(img, Vector2(26, 8), Vector2(26, 44), main_c, 2.6)
			_draw_seg(img, Vector2(8, 26), Vector2(44, 26), main_c, 2.6)
			_draw_disc(img, Vector2(26, 26), 6.5, hi_c)
		4: # Skin: luminous jewel droplet
			_draw_poly(img, [Vector2(26, 9), Vector2(15, 29), Vector2(26, 42), Vector2(37, 29), Vector2(26, 9)], main_c, 2.8)
			_draw_disc(img, Vector2(26, 30), 8.5, main_c)
		5: # Hair: royal tiara crown
			_draw_poly(img, [Vector2(10, 37), Vector2(12, 18), Vector2(20, 27), Vector2(26, 12), Vector2(32, 27), Vector2(40, 18), Vector2(42, 37), Vector2(10, 37)], main_c, 2.6)
			_draw_disc(img, Vector2(26, 11), 2.8, hi_c)
		_: # Lingerie: corset bodice silhouette
			_draw_poly(img, [Vector2(15, 14), Vector2(26, 20), Vector2(37, 14), Vector2(34, 41), Vector2(18, 41), Vector2(15, 14)], main_c, 2.5)
			_draw_seg(img, Vector2(19, 8), Vector2(19, 15), hi_c, 2.0)
			_draw_seg(img, Vector2(33, 8), Vector2(33, 15), hi_c, 2.0)
	img.resize(26, 26, Image.INTERPOLATE_LANCZOS)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_icon_cache[key] = tex
	return tex


static func get_vector_icon(kind: String, idx: int, ink: Color, accent: Color, is_selected: bool = false) -> ImageTexture:
	var key: String = "thumb88:%s:%d:%s:%s:%d" % [kind, idx, ink.to_html(true), accent.to_html(true), int(is_selected)]
	if _icon_cache.has(key):
		return _icon_cache[key] as ImageTexture
	# 2x supersampled 176x104 -> 88x52 rich multi-color anime mini-illustration card!
	var w: int = 176
	var h: int = 104
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)

	var is_face_thumb: bool = (kind == "eye" or kind == "iris" or kind == "brow" or kind == "nose" or kind == "mouth" or kind == "jaw" or kind == "blush" or kind == "freckle")
	var bg_top: Color = Color(0.99, 0.90, 0.85, 1.0) if is_face_thumb else Color(0.95, 0.90, 0.86, 1.0)
	var bg_bot: Color = Color(0.95, 0.82, 0.77, 1.0) if is_face_thumb else Color(0.88, 0.81, 0.82, 1.0)
	_fill_rounded_card(img, bg_top, bg_bot, Color(0.86, 0.68, 0.34, 0.90), 18.0)

	match kind:
		"mouth":
			_draw_mouth_thumb(img, idx, ink, accent)
		"nose":
			_draw_nose_thumb(img, idx, ink, accent)
		"eye":
			_draw_eye_thumb(img, idx, ink, accent)
		"iris":
			_draw_iris_thumb(img, idx, ink, accent)
		"brow":
			_draw_brow_thumb(img, idx, ink)
		"blush":
			_draw_blush_thumb(img, idx, ink, accent)
		"freckle":
			_draw_freckle_thumb(img, idx, ink, accent)
		"jaw":
			_draw_jaw_thumb(img, idx, ink)
		"under_top":
			_draw_under_top_thumb(img, idx, ink, accent)
		"under_bot":
			_draw_under_bot_thumb(img, idx, ink, accent)
		"hair":
			_draw_hair_thumb(img, idx, ink, accent)
		"body":
			_draw_body_thumb(img, idx, ink, accent)
		_:
			_draw_circle(img, Vector2(88, 52), 22.0, accent, 3.5)

	if is_selected:
		_draw_disc(img, Vector2(154, 22), 13.0, Color(0.96, 0.78, 0.28, 1.0))
		_draw_poly(img, [Vector2(147, 22), Vector2(152, 27), Vector2(161, 16)], Color(0.24, 0.08, 0.14, 1.0), 2.4)

	img.resize(88, 52, Image.INTERPOLATE_LANCZOS)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_icon_cache[key] = tex
	return tex


static func _fill_rounded_card(img: Image, top_c: Color, bot_c: Color, rim_c: Color, rad: float) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	for y: int in range(h):
		var t: float = float(y) / float(maxi(1, h - 1))
		var row_c: Color = top_c.lerp(bot_c, t)
		for x: int in range(w):
			var qx: float = maxf(absf(float(x) + 0.5 - float(w) * 0.5) - (float(w) * 0.5 - rad - 1.5), 0.0)
			var qy: float = maxf(absf(float(y) + 0.5 - float(h) * 0.5) - (float(h) * 0.5 - rad - 1.5), 0.0)
			var d: float = sqrt(qx * qx + qy * qy) - rad
			if d <= 1.0:
				var c: Color = rim_c if d > -2.6 else row_c
				c.a = clampf(1.0 - d, 0.0, 1.0)
				img.set_pixel(x, y, c)


static func _blend_px(img: Image, x: int, y: int, col: Color, alpha: float) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	var a: float = clampf(alpha * col.a, 0.0, 1.0)
	if a <= 0.004:
		return
	var dst: Color = img.get_pixel(x, y)
	var out_a: float = a + dst.a * (1.0 - a)
	if out_a <= 0.001:
		return
	var out_rgb: Color = (col * a + dst * dst.a * (1.0 - a)) / out_a
	img.set_pixel(x, y, Color(out_rgb.r, out_rgb.g, out_rgb.b, out_a))


static func _draw_seg(img: Image, p0: Vector2, p1: Vector2, col: Color, rad: float) -> void:
	var min_x: int = maxi(0, int(floorf(minf(p0.x, p1.x) - rad - 2.0)))
	var max_x: int = mini(img.get_width() - 1, int(ceilf(maxf(p0.x, p1.x) + rad + 2.0)))
	var min_y: int = maxi(0, int(floorf(minf(p0.y, p1.y) - rad - 2.0)))
	var max_y: int = mini(img.get_height() - 1, int(ceilf(maxf(p0.y, p1.y) + rad + 2.0)))
	var ab: Vector2 = p1 - p0
	var ab_sq: float = maxf(ab.length_squared(), 0.0001)
	for y: int in range(min_y, max_y + 1):
		for x: int in range(min_x, max_x + 1):
			var p: Vector2 = Vector2(float(x) + 0.5, float(y) + 0.5)
			var t: float = clampf((p - p0).dot(ab) / ab_sq, 0.0, 1.0)
			var d: float = (p - (p0 + ab * t)).length()
			if d < rad + 1.2:
				_blend_px(img, x, y, col, clampf(rad + 1.0 - d, 0.0, 1.0))


static func _draw_poly(img: Image, pts: Array[Vector2], col: Color, rad: float) -> void:
	for i: int in range(pts.size() - 1):
		_draw_seg(img, pts[i], pts[i + 1], col, rad)


static func _draw_disc(img: Image, center: Vector2, rad: float, col: Color) -> void:
	var min_x: int = maxi(0, int(floorf(center.x - rad - 2.0)))
	var max_x: int = mini(img.get_width() - 1, int(ceilf(center.x + rad + 2.0)))
	var min_y: int = maxi(0, int(floorf(center.y - rad - 2.0)))
	var max_y: int = mini(img.get_height() - 1, int(ceilf(center.y + rad + 2.0)))
	for y: int in range(min_y, max_y + 1):
		for x: int in range(min_x, max_x + 1):
			var d: float = (Vector2(float(x) + 0.5, float(y) + 0.5) - center).length()
			if d < rad + 1.2:
				_blend_px(img, x, y, col, clampf(rad + 1.0 - d, 0.0, 1.0))


static func _draw_ellipse(img: Image, center: Vector2, rx: float, ry: float, col: Color) -> void:
	var min_x: int = maxi(0, int(floorf(center.x - rx - 2.0)))
	var max_x: int = mini(img.get_width() - 1, int(ceilf(center.x + rx + 2.0)))
	var min_y: int = maxi(0, int(floorf(center.y - ry - 2.0)))
	var max_y: int = mini(img.get_height() - 1, int(ceilf(center.y + ry + 2.0)))
	for y: int in range(min_y, max_y + 1):
		for x: int in range(min_x, max_x + 1):
			var dx: float = (float(x) + 0.5 - center.x) / maxf(rx, 0.1)
			var dy: float = (float(y) + 0.5 - center.y) / maxf(ry, 0.1)
			var d: float = sqrt(dx * dx + dy * dy)
			if d < 1.08:
				_blend_px(img, x, y, col, clampf((1.06 - d) * 10.0, 0.0, 1.0))


static func _draw_circle(img: Image, center: Vector2, rad: float, col: Color, thickness: float) -> void:
	var min_x: int = maxi(0, int(floorf(center.x - rad - thickness - 2.0)))
	var max_x: int = mini(img.get_width() - 1, int(ceilf(center.x + rad + thickness + 2.0)))
	var min_y: int = maxi(0, int(floorf(center.y - rad - thickness - 2.0)))
	var max_y: int = mini(img.get_height() - 1, int(ceilf(center.y + rad + thickness + 2.0)))
	for y: int in range(min_y, max_y + 1):
		for x: int in range(min_x, max_x + 1):
			var d: float = absf((Vector2(float(x) + 0.5, float(y) + 0.5) - center).length() - rad)
			if d < thickness + 1.0:
				_blend_px(img, x, y, col, clampf(thickness + 0.8 - d, 0.0, 1.0))


static func _draw_mouth_thumb(img: Image, idx: int, ink: Color, accent: Color) -> void:
	var lip_pink: Color = Color(0.92, 0.48, 0.56, 0.72)
	var shadow_c: Color = Color(0.70, 0.52, 0.56, 0.55)
	_draw_ellipse(img, Vector2(88, 70), 22.0, 5.5, shadow_c)
	match idx:
		0: # Classic Line
			_draw_ellipse(img, Vector2(88, 56), 28.0, 9.0, lip_pink * Color(1, 1, 1, 0.55))
			_draw_poly(img, [Vector2(48, 54), Vector2(88, 57), Vector2(128, 54)], ink, 2.8)
		1: # Sweet Smile
			_draw_ellipse(img, Vector2(88, 58), 32.0, 11.0, lip_pink * Color(1, 1, 1, 0.65))
			_draw_poly(img, [Vector2(44, 44), Vector2(68, 60), Vector2(88, 63), Vector2(108, 60), Vector2(132, 44)], ink, 3.0)
		2: # Playful Cat :3
			_draw_ellipse(img, Vector2(88, 58), 34.0, 10.0, lip_pink * Color(1, 1, 1, 0.5))
			_draw_poly(img, [Vector2(42, 46), Vector2(64, 65), Vector2(88, 50), Vector2(112, 65), Vector2(134, 46)], ink, 3.2)
		3: # Ojou Rosebud
			_draw_ellipse(img, Vector2(88, 55), 22.0, 14.0, Color(0.90, 0.36, 0.48, 0.85))
			_draw_poly(img, [Vector2(62, 52), Vector2(78, 46), Vector2(88, 52), Vector2(98, 46), Vector2(114, 52)], ink, 2.8)
			_draw_ellipse(img, Vector2(92, 61), 9.0, 3.2, Color(1, 0.98, 0.99, 0.85))
		4: # Rival Smirk
			_draw_ellipse(img, Vector2(92, 54), 30.0, 9.0, lip_pink * Color(1, 1, 1, 0.55))
			_draw_poly(img, [Vector2(46, 60), Vector2(92, 58), Vector2(134, 38)], ink, 3.2)
		5: # Soft Pout
			_draw_ellipse(img, Vector2(88, 56), 28.0, 13.0, Color(0.90, 0.44, 0.52, 0.78))
			_draw_poly(img, [Vector2(48, 64), Vector2(76, 48), Vector2(100, 48), Vector2(128, 64)], ink, 3.0)
		6: # Cute Fang
			_draw_ellipse(img, Vector2(88, 58), 32.0, 11.0, lip_pink * Color(1, 1, 1, 0.7))
			_draw_poly(img, [Vector2(44, 46), Vector2(88, 62), Vector2(132, 46)], ink, 3.0)
			_draw_poly(img, [Vector2(104, 54), Vector2(111, 74), Vector2(120, 50)], Color(1.0, 0.99, 0.96, 1.0), 4.0)
			_draw_poly(img, [Vector2(104, 54), Vector2(111, 74), Vector2(120, 50)], ink, 2.0)
		_: # Glossy Plump
			_draw_ellipse(img, Vector2(88, 56), 34.0, 18.0, Color(0.92, 0.34, 0.46, 0.88))
			_draw_poly(img, [Vector2(50, 52), Vector2(78, 46), Vector2(88, 51), Vector2(98, 46), Vector2(126, 52)], ink, 2.6)
			_draw_ellipse(img, Vector2(94, 64), 14.0, 4.5, Color(1.0, 0.98, 0.99, 0.92))
	var _unused: Color = accent


static func _draw_nose_thumb(img: Image, idx: int, ink: Color, accent: Color) -> void:
	var sh_c: Color = Color(0.76, 0.54, 0.56, 0.68)
	# Subtle anime side/3-4 nose shadow + crisp genga line
	match idx:
		0: # Shojo Dot
			_draw_ellipse(img, Vector2(94, 58), 7.0, 10.0, sh_c * Color(1, 1, 1, 0.55))
			_draw_disc(img, Vector2(88, 58), 3.6, ink)
		1: # Classic Wedge
			_draw_poly(img, [Vector2(90, 26), Vector2(78, 72), Vector2(98, 72)], sh_c, 6.5)
			_draw_poly(img, [Vector2(90, 24), Vector2(80, 72), Vector2(98, 74)], ink, 2.8)
		2: # Pixie Upturned
			_draw_poly(img, [Vector2(92, 24), Vector2(86, 52), Vector2(68, 66), Vector2(92, 74)], sh_c, 5.5)
			_draw_poly(img, [Vector2(92, 22), Vector2(86, 50), Vector2(68, 66), Vector2(92, 74)], ink, 3.0)
			_draw_disc(img, Vector2(78, 62), 3.8, Color(1, 0.98, 0.96, 0.9))
		3: # Noble Bridge
			_draw_poly(img, [Vector2(94, 18), Vector2(74, 78), Vector2(98, 80)], sh_c, 7.0)
			_draw_poly(img, [Vector2(94, 16), Vector2(74, 78), Vector2(98, 80)], ink, 3.0)
		4: # Valkyrie Regal
			_draw_poly(img, [Vector2(96, 16), Vector2(74, 44), Vector2(76, 76), Vector2(98, 82)], sh_c, 7.0)
			_draw_poly(img, [Vector2(96, 16), Vector2(74, 44), Vector2(76, 76), Vector2(98, 82)], ink, 3.2)
		_: # Soft Natural
			_draw_ellipse(img, Vector2(88, 66), 16.0, 9.0, sh_c * Color(1, 1, 1, 0.65))
			_draw_poly(img, [Vector2(88, 28), Vector2(84, 66)], ink, 2.4)
			_draw_seg(img, Vector2(70, 72), Vector2(80, 70), ink, 2.4)
			_draw_seg(img, Vector2(96, 70), Vector2(106, 72), ink, 2.4)
	var _unused: Color = accent


static func _draw_eye_thumb(img: Image, idx: int, ink: Color, accent: Color) -> void:
	# Multi-colored anime eye illustration on peach skin card!
	var sclera_rx: float = 42.0
	var sclera_ry: float = 20.0 if (idx == 4 or idx == 5) else (28.0 if (idx == 1 or idx == 6) else 24.0)
	_draw_ellipse(img, Vector2(88, 56), sclera_rx, sclera_ry, Color(0.98, 0.98, 1.0, 1.0))
	var iris_r: float = 13.0 if idx == 7 else (22.0 if idx == 1 else 19.0)
	var iris_cy: float = 52.0 if idx == 7 else 56.0
	_draw_disc(img, Vector2(88, iris_cy), iris_r, accent.darkened(0.25))
	_draw_ellipse(img, Vector2(88, iris_cy + iris_r * 0.34), iris_r * 0.72, iris_r * 0.44, accent.lightened(0.35))
	_draw_disc(img, Vector2(88, iris_cy), iris_r * 0.42, ink)
	_draw_disc(img, Vector2(88 - iris_r * 0.38, iris_cy - iris_r * 0.34), iris_r * 0.28, Color(1, 1, 1, 1))
	_draw_disc(img, Vector2(88 + iris_r * 0.36, iris_cy + iris_r * 0.34), iris_r * 0.14, Color(1, 1, 1, 0.95))
	match idx:
		0: # Classic Royal
			_draw_poly(img, [Vector2(42, 54), Vector2(88, 28), Vector2(136, 48)], ink, 5.2)
		1: # Shoujo Doe
			_draw_poly(img, [Vector2(42, 58), Vector2(88, 24), Vector2(134, 58)], ink, 5.5)
			_draw_disc(img, Vector2(114, 82), 3.2, ink)
			_draw_disc(img, Vector2(124, 76), 3.0, ink)
		2: # Sharp Tsurime
			_draw_poly(img, [Vector2(42, 66), Vector2(88, 34), Vector2(142, 26)], ink, 5.5)
		3: # Droopy Tareme
			_draw_poly(img, [Vector2(42, 38), Vector2(88, 30), Vector2(138, 68)], ink, 5.2)
		4: # Cool Jitome
			_draw_seg(img, Vector2(36, 42), Vector2(140, 42), ink, 6.2)
		5: # Fox Kitsune
			_draw_poly(img, [Vector2(34, 58), Vector2(88, 38), Vector2(144, 32)], ink, 5.2)
			_draw_poly(img, [Vector2(44, 62), Vector2(88, 72), Vector2(132, 50)], ink, 2.8)
		6: # Gyaru Lash
			_draw_poly(img, [Vector2(42, 54), Vector2(88, 26), Vector2(138, 48)], ink, 5.6)
			for lx: float in [62.0, 88.0, 114.0]:
				_draw_seg(img, Vector2(lx, 78), Vector2(lx + (lx - 88.0) * 0.25, 92), ink, 2.8)
		_: # Fierce Sanpaku
			_draw_poly(img, [Vector2(42, 48), Vector2(88, 30), Vector2(136, 44)], ink, 5.0)
			_draw_poly(img, [Vector2(46, 68), Vector2(88, 82), Vector2(130, 68)], ink, 2.8)


static func _draw_iris_thumb(img: Image, idx: int, ink: Color, accent: Color) -> void:
	_draw_disc(img, Vector2(88, 52), 34.0, ink)
	_draw_disc(img, Vector2(88, 52), 30.0, accent.darkened(0.28))
	_draw_ellipse(img, Vector2(88, 64), 22.0, 13.0, accent.lightened(0.36))
	if idx == 2:
		_draw_ellipse(img, Vector2(88, 52), 5.0, 22.0, ink)
	else:
		_draw_disc(img, Vector2(88, 52), 11.5, ink)
	if idx == 1:
		_draw_seg(img, Vector2(96, 64), Vector2(110, 64), Color(1, 1, 1, 1), 2.8)
		_draw_seg(img, Vector2(103, 57), Vector2(103, 71), Color(1, 1, 1, 1), 2.8)
	elif idx == 3:
		_draw_disc(img, Vector2(102, 64), 6.0, Color(1.0, 0.88, 0.94, 0.95))
	elif idx == 4:
		_draw_circle(img, Vector2(88, 52), 20.0, Color(1, 1, 1, 0.85), 2.4)
	_draw_disc(img, Vector2(74, 38), 7.5, Color(1, 1, 1, 1))


static func _draw_brow_thumb(img: Image, idx: int, ink: Color) -> void:
	match idx:
		0:
			_draw_poly(img, [Vector2(34, 62), Vector2(88, 36), Vector2(142, 52)], ink, 5.2)
		1:
			_draw_poly(img, [Vector2(34, 58), Vector2(88, 44), Vector2(142, 58)], ink, 9.0)
		2:
			_draw_poly(img, [Vector2(34, 66), Vector2(102, 28), Vector2(142, 48)], ink, 4.8)
		_:
			_draw_seg(img, Vector2(34, 52), Vector2(142, 48), ink, 6.0)


static func _draw_blush_thumb(img: Image, idx: int, ink: Color, accent: Color) -> void:
	var rosy: Color = Color(0.96, 0.44, 0.54, 0.72)
	match idx:
		0:
			_draw_ellipse(img, Vector2(52, 56), 24.0, 16.0, rosy)
			_draw_ellipse(img, Vector2(124, 56), 24.0, 16.0, rosy)
		1:
			_draw_seg(img, Vector2(36, 52), Vector2(140, 52), rosy, 14.0)
		2:
			_draw_seg(img, Vector2(32, 68), Vector2(62, 38), rosy, 10.0)
			_draw_seg(img, Vector2(144, 68), Vector2(114, 38), rosy, 10.0)
		_:
			for ox: float in [42.0, 54.0, 66.0, 110.0, 122.0, 134.0]:
				_draw_seg(img, Vector2(ox - 5.0, 68.0), Vector2(ox + 5.0, 38.0), accent, 3.0)
	_draw_disc(img, Vector2(88, 52), 2.5, ink)


static func _draw_freckle_thumb(img: Image, idx: int, ink: Color, accent: Color) -> void:
	if idx == 0:
		_draw_circle(img, Vector2(88, 52), 22.0, ink, 3.0)
		_draw_seg(img, Vector2(72, 68), Vector2(104, 36), accent, 3.4)
		return
	var fc: Color = Color(0.56, 0.30, 0.18, 0.90)
	var pts: Array[Vector2] = [Vector2(76, 50), Vector2(88, 46), Vector2(100, 50), Vector2(82, 58), Vector2(94, 58)]
	if idx >= 2:
		pts.append_array([Vector2(48, 54), Vector2(58, 46), Vector2(118, 46), Vector2(128, 54), Vector2(54, 64), Vector2(122, 64)])
	if idx >= 3:
		pts.append_array([Vector2(34, 52), Vector2(40, 66), Vector2(136, 52), Vector2(142, 66), Vector2(68, 66), Vector2(108, 66)])
	for p: Vector2 in pts:
		_draw_disc(img, p, 3.4, fc)


static func _draw_jaw_thumb(img: Image, idx: int, ink: Color) -> void:
	var pts: Array[Vector2]
	match idx:
		0: pts = [Vector2(44, 16), Vector2(54, 58), Vector2(88, 90), Vector2(122, 58), Vector2(132, 16)]
		1: pts = [Vector2(40, 16), Vector2(60, 62), Vector2(88, 86), Vector2(116, 62), Vector2(136, 16)]
		2: pts = [Vector2(40, 20), Vector2(50, 68), Vector2(88, 86), Vector2(126, 68), Vector2(136, 20)]
		3: pts = [Vector2(44, 16), Vector2(48, 76), Vector2(88, 86), Vector2(128, 76), Vector2(132, 16)]
		_: pts = [Vector2(50, 16), Vector2(56, 66), Vector2(88, 88), Vector2(120, 66), Vector2(126, 16)]
	_draw_poly(img, pts, ink, 3.8)


static func _draw_under_top_thumb(img: Image, idx: int, ink: Color, accent: Color) -> void:
	var bot_y: float = 68.0 if idx >= 4 else 88.0
	_draw_ellipse(img, Vector2(88, (32.0 + bot_y) * 0.5), 32.0, (bot_y - 28.0) * 0.52, accent.lightened(0.32))
	_draw_poly(img, [Vector2(56, 32), Vector2(52, bot_y), Vector2(124, bot_y), Vector2(120, 32)], ink, 3.2)
	if idx != 6:
		_draw_seg(img, Vector2(62, 12), Vector2(62, 34), ink, 3.2)
		_draw_seg(img, Vector2(114, 12), Vector2(114, 34), ink, 3.2)
	_draw_poly(img, [Vector2(56, 34), Vector2(88, 46), Vector2(120, 34)], accent, 3.4)


static func _draw_under_bot_thumb(img: Image, idx: int, ink: Color, accent: Color) -> void:
	_draw_ellipse(img, Vector2(88, 52), 36.0, 22.0, accent.lightened(0.32))
	_draw_seg(img, Vector2(48, 26), Vector2(128, 26), accent, 4.6)
	if idx < 4:
		_draw_poly(img, [Vector2(48, 26), Vector2(44, 80), Vector2(80, 80), Vector2(88, 56), Vector2(96, 80), Vector2(132, 80), Vector2(128, 26)], ink, 3.2)
	else:
		_draw_poly(img, [Vector2(48, 26), Vector2(78, 80), Vector2(98, 80), Vector2(128, 26)], ink, 3.2)


static func _draw_hair_thumb(img: Image, idx: int, ink: Color, accent: Color) -> void:
	_draw_disc(img, Vector2(88, 40), 26.0, accent.darkened(0.18))
	_draw_circle(img, Vector2(88, 40), 26.0, ink, 2.8)
	match idx:
		0:
			_draw_seg(img, Vector2(62, 42), Vector2(56, 94), accent, 7.0)
			_draw_seg(img, Vector2(114, 42), Vector2(120, 94), accent, 7.0)
		1:
			_draw_poly(img, [Vector2(62, 42), Vector2(52, 66), Vector2(64, 92)], accent, 7.0)
			_draw_poly(img, [Vector2(114, 42), Vector2(124, 66), Vector2(112, 92)], accent, 7.0)
		2:
			_draw_disc(img, Vector2(54, 72), 15.0, accent)
			_draw_disc(img, Vector2(122, 72), 15.0, accent)
		3:
			_draw_disc(img, Vector2(44, 28), 20.0, accent)
			_draw_disc(img, Vector2(132, 28), 20.0, accent)
		4:
			_draw_poly(img, [Vector2(60, 28), Vector2(36, 56), Vector2(40, 94)], accent, 8.0)
			_draw_poly(img, [Vector2(116, 28), Vector2(140, 56), Vector2(136, 94)], accent, 8.0)
		_:
			_draw_poly(img, [Vector2(60, 42), Vector2(50, 60), Vector2(62, 76), Vector2(52, 94)], accent, 6.5)
			_draw_poly(img, [Vector2(116, 42), Vector2(126, 60), Vector2(114, 76), Vector2(124, 94)], accent, 6.5)


static func _draw_body_thumb(img: Image, idx: int, ink: Color, accent: Color) -> void:
	_draw_disc(img, Vector2(88, 22), 10.0, accent.darkened(0.15))
	var waist_w: float = 12.0 if (idx == 1 or idx == 4) else (24.0 if (idx == 2 or idx == 5) else 16.0)
	var sh_w: float = 28.0 if idx == 3 else (18.0 if idx == 1 else 23.0)
	_draw_poly(img, [
		Vector2(88 - sh_w, 36), Vector2(88 - waist_w, 60), Vector2(88 - waist_w * 1.2, 94),
		Vector2(88 + waist_w * 1.2, 94), Vector2(88 + waist_w, 60), Vector2(88 + sh_w, 36),
		Vector2(88 - sh_w, 36)
	], accent, 5.0)
	_draw_circle(img, Vector2(88, 22), 10.0, ink, 2.2)


# =============================================================================
# V2 Unified "Refined Royal Glass" (Style 1) Shared Design Tokens & Factories
# Used identically by Royal Persona (character_creator.gd) & Royal Stables (mounts_configurator.gd)
# =============================================================================
const GLASS_PANEL_BG: Color = Color(0.10, 0.07, 0.13, 0.86)
const GLASS_DRAWER_BG: Color = Color(0.09, 0.06, 0.12, 0.92)
const GLASS_MODAL_BG: Color = Color(0.08, 0.05, 0.11, 0.96)
const GLASS_BORDER: Color = Color(0.84, 0.72, 0.48, 0.44)
const GLASS_CARD_BG: Color = Color(0.16, 0.11, 0.20, 0.80)
const GLASS_CARD_HOVER_BG: Color = Color(0.25, 0.15, 0.28, 0.90)
const GLASS_CARD_SEL_BG: Color = Color(0.46, 0.14, 0.26, 0.90)
const GLASS_CARD_BORDER: Color = Color(0.82, 0.70, 0.48, 0.25)
const GLASS_CARD_SEL_BORDER: Color = Color(0.96, 0.83, 0.50, 0.96)

const GLASS_PILL_IDLE_BG: Color = Color(0.17, 0.12, 0.21, 0.76)
const GLASS_PILL_HOVER_BG: Color = Color(0.30, 0.16, 0.28, 0.90)
const GLASS_PILL_ACT_BG: Color = Color(0.54, 0.15, 0.28, 0.94)
const GLASS_PILL_ACT_BORDER: Color = Color(0.96, 0.83, 0.50, 0.94)

const GLASS_TAB_WASH: Color = Color(0.52, 0.14, 0.26, 0.30)
const GLASS_TAB_HOVER_WASH: Color = Color(0.36, 0.14, 0.24, 0.22)
const GLASS_GOLD_LINE: Color = Color(0.95, 0.82, 0.50, 1.0)
const GLASS_DIVIDER: Color = Color(0.84, 0.72, 0.48, 0.20)

const GLASS_TEXT_MAIN: Color = Color(0.97, 0.95, 0.93, 1.0)
const GLASS_TEXT_GOLD: Color = Color(0.99, 0.91, 0.70, 1.0)
const GLASS_TEXT_MUTED: Color = Color(0.76, 0.70, 0.75, 1.0)
const GLASS_TEXT_LOCKED: Color = Color(0.56, 0.51, 0.58, 0.86)
const GLASS_SEC_LABEL: Color = Color(0.89, 0.77, 0.54, 0.94)

const GLASS_CTA_BG: Color = Color(0.13, 0.48, 0.34, 0.96)
const GLASS_CTA_HOVER: Color = Color(0.16, 0.58, 0.41, 0.99)
const GLASS_CTA_PRESS: Color = Color(0.10, 0.38, 0.27, 0.98)
const GLASS_CTA_BORDER: Color = Color(0.78, 0.93, 0.74, 0.88)


static func make_glass_box(
	bg: Color,
	border: Color,
	bw: int = 1,
	rad: int = 8,
	pad_h: float = 10.0,
	pad_v: float = 6.0,
	shadow_sz: int = 0
) -> StyleBoxFlat:
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(bw)
	st.set_corner_radius_all(rad)
	st.content_margin_left = pad_h
	st.content_margin_right = pad_h
	st.content_margin_top = pad_v
	st.content_margin_bottom = pad_v
	if shadow_sz > 0:
		st.shadow_color = Color(0.03, 0.01, 0.05, 0.42)
		st.shadow_size = shadow_sz
		st.shadow_offset = Vector2(0, 3)
	return st


static func make_glass_panel_style(pad_h: float = 18.0, pad_v: float = 16.0, is_drawer: bool = false) -> StyleBoxFlat:
	return make_glass_box(
		GLASS_DRAWER_BG if is_drawer else GLASS_PANEL_BG,
		GLASS_BORDER,
		1,
		14,
		pad_h,
		pad_v,
		10
	)


static func apply_glass_pill_button(
	btn: Button,
	active: bool,
	font_sans: Font,
	font_sz: int = 12,
	transparent_idle: bool = false
) -> void:
	var idle_bg: Color = Color(0, 0, 0, 0) if transparent_idle else GLASS_PILL_IDLE_BG
	var idle_bd: Color = Color(0, 0, 0, 0) if transparent_idle else GLASS_CARD_BORDER
	var idle_bw: int = 0 if transparent_idle else 1
	var st_norm: StyleBoxFlat = make_glass_box(
		GLASS_PILL_ACT_BG if active else idle_bg,
		GLASS_PILL_ACT_BORDER if active else idle_bd,
		1 if active else idle_bw,
		7,
		9.0,
		4.0
	)
	var st_hov: StyleBoxFlat = make_glass_box(
		GLASS_PILL_ACT_BG.lightened(0.06) if active else GLASS_PILL_HOVER_BG,
		GLASS_GOLD_LINE,
		1,
		7,
		9.0,
		4.0
	)
	var st_prs: StyleBoxFlat = make_glass_box(
		GLASS_PILL_ACT_BG.darkened(0.10),
		GLASS_GOLD_LINE,
		1,
		7,
		9.0,
		4.0
	)
	var st_foc: StyleBoxFlat = make_glass_box(
		GLASS_PILL_ACT_BG if active else GLASS_PILL_HOVER_BG,
		GLASS_GOLD_LINE,
		2,
		7,
		9.0,
		4.0
	)
	btn.add_theme_stylebox_override("normal", st_norm)
	btn.add_theme_stylebox_override("hover", st_hov)
	btn.add_theme_stylebox_override("pressed", st_prs)
	btn.add_theme_stylebox_override("focus", st_foc)
	if font_sans != null:
		btn.add_theme_font_override("font", font_sans)
	btn.add_theme_font_size_override("font_size", font_sz)
	var fg: Color = GLASS_TEXT_GOLD if active else GLASS_TEXT_MAIN
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", GLASS_TEXT_GOLD)
	btn.add_theme_color_override("font_pressed_color", GLASS_TEXT_GOLD)
	btn.add_theme_color_override("font_focus_color", GLASS_TEXT_GOLD)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func apply_underline_subtab(
	btn: Button,
	active: bool,
	is_soon: bool,
	font_sans: Font,
	font_sz: int = 13
) -> void:
	var mk_ul: Callable = func(bg: Color, line_c: Color, line_h: int) -> StyleBoxFlat:
		var st: StyleBoxFlat = StyleBoxFlat.new()
		st.bg_color = bg
		st.border_color = line_c
		st.border_width_bottom = line_h
		st.corner_radius_top_left = 7
		st.corner_radius_top_right = 7
		st.content_margin_left = 10.0
		st.content_margin_right = 10.0
		st.content_margin_top = 6.0
		st.content_margin_bottom = 6.0
		return st

	var st_n: StyleBoxFlat = mk_ul.call(
		GLASS_TAB_WASH if active else Color(0, 0, 0, 0),
		GLASS_GOLD_LINE if active else GLASS_DIVIDER,
		3 if active else 1
	) as StyleBoxFlat
	var st_h: StyleBoxFlat = mk_ul.call(
		GLASS_TAB_WASH if active else GLASS_TAB_HOVER_WASH,
		GLASS_GOLD_LINE,
		3 if active else 2
	) as StyleBoxFlat
	var st_f: StyleBoxFlat = mk_ul.call(
		GLASS_TAB_WASH if active else GLASS_TAB_HOVER_WASH,
		GLASS_GOLD_LINE,
		3
	) as StyleBoxFlat
	btn.add_theme_stylebox_override("normal", st_n)
	btn.add_theme_stylebox_override("hover", st_h)
	btn.add_theme_stylebox_override("pressed", st_f)
	btn.add_theme_stylebox_override("focus", st_f)
	if font_sans != null:
		btn.add_theme_font_override("font", font_sans)
	btn.add_theme_font_size_override("font_size", font_sz)
	var col: Color = GLASS_TEXT_GOLD if active else (GLASS_TEXT_LOCKED if is_soon else GLASS_TEXT_MUTED)
	btn.add_theme_color_override("font_color", col)
	btn.add_theme_color_override("font_hover_color", GLASS_TEXT_GOLD if not is_soon else GLASS_TEXT_MAIN)
	btn.add_theme_color_override("font_focus_color", GLASS_TEXT_GOLD)
	btn.add_theme_color_override("font_pressed_color", GLASS_TEXT_GOLD)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func apply_emerald_cta_button(btn: Button, font_sans: Font, font_sz: int = 13) -> void:
	btn.add_theme_stylebox_override("normal", make_glass_box(GLASS_CTA_BG, GLASS_CTA_BORDER, 1, 8, 14.0, 6.0))
	btn.add_theme_stylebox_override("hover", make_glass_box(GLASS_CTA_HOVER, GLASS_GOLD_LINE, 1, 8, 14.0, 6.0))
	btn.add_theme_stylebox_override("pressed", make_glass_box(GLASS_CTA_PRESS, GLASS_GOLD_LINE, 1, 8, 14.0, 6.0))
	btn.add_theme_stylebox_override("focus", make_glass_box(GLASS_CTA_HOVER, GLASS_GOLD_LINE, 2, 8, 14.0, 6.0))
	if font_sans != null:
		btn.add_theme_font_override("font", font_sans)
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.add_theme_color_override("font_color", Color(0.99, 0.99, 0.96, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	btn.add_theme_color_override("font_focus_color", GLASS_TEXT_GOLD)
	btn.add_theme_color_override("font_pressed_color", GLASS_TEXT_GOLD)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func style_glass_slider(sl: HSlider) -> void:
	var bg: StyleBoxFlat = make_glass_box(Color(0.20, 0.14, 0.25, 0.92), GLASS_CARD_BORDER, 1, 4, 0.0, 3.0)
	var fill: StyleBoxFlat = make_glass_box(GLASS_GOLD_LINE * Color(1, 1, 1, 0.88), Color(0, 0, 0, 0), 0, 4, 0.0, 3.0)
	sl.add_theme_stylebox_override("slider", bg)
	sl.add_theme_stylebox_override("grabber_area", fill)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill)
	var knob_tex: Texture2D = _get_clean_slider_knob()
	if knob_tex != null:
		sl.add_theme_icon_override("grabber", knob_tex)
		sl.add_theme_icon_override("grabber_highlight", knob_tex)


static func _get_clean_slider_knob() -> Texture2D:
	if _icon_cache.has("glass_slider_knob"):
		return _icon_cache["glass_slider_knob"] as Texture2D
	var sz: int = 16
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c: Vector2 = Vector2(7.5, 7.5)
	for y: int in range(sz):
		for x: int in range(sz):
			var d: float = Vector2(float(x), float(y)).distance_to(c)
			if d <= 5.6:
				var a: float = clampf((5.8 - d) * 1.4, 0.0, 1.0)
				var col: Color = Color(0.99, 0.92, 0.72, a) if d < 4.3 else Color(0.16, 0.10, 0.18, a)
				img.set_pixel(x, y, col)
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_icon_cache["glass_slider_knob"] = tex
	return tex


static func get_flat_swatch_tex(c1: Color, c2: Color, split_dual: bool) -> Texture2D:
	var key: String = "flat_dot:%s:%s:%d" % [c1.to_html(false), c2.to_html(false), 1 if split_dual else 0]
	if _icon_cache.has(key):
		return _icon_cache[key] as Texture2D
	var sz: int = 44
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var center: Vector2 = Vector2(21.5, 21.5)
	var r_max: float = 19.5
	for y: int in range(sz):
		for x: int in range(sz):
			var dv: Vector2 = Vector2(float(x), float(y)) - center
			var dist: float = dv.length()
			if dist > r_max + 1.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var col: Color = c1
			if split_dual:
				var diag: float = (dv.x + dv.y) * 0.7071
				col = c1.lerp(c2, clampf(0.5 + diag * 0.45, 0.0, 1.0))
			var edge_a: float = clampf(r_max + 0.6 - dist, 0.0, 1.0)
			# Subtle 1px inner border so very dark obsidian or very bright ivory swatches read crisply
			if dist > r_max - 1.3:
				col = col.lerp(Color(1.0, 1.0, 1.0, 1.0), 0.22)
			col.a = edge_a
			img.set_pixel(x, y, col)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_icon_cache[key] = tex
	return tex


static func get_custom_picker_ring_tex() -> Texture2D:
	if _icon_cache.has("glass_custom_ring"):
		return _icon_cache["glass_custom_ring"] as Texture2D
	var sz: int = 56
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var center: Vector2 = Vector2(27.5, 27.5)
	var r_out: float = 25.5
	var r_in: float = 19.0
	for y: int in range(sz):
		for x: int in range(sz):
			var dv: Vector2 = Vector2(float(x), float(y)) - center
			var d: float = dv.length()
			if d > r_out + 0.8 or d < r_in - 0.8:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var ang: float = fposmod(atan2(dv.y, dv.x) / TAU + 1.0, 1.0)
			var col: Color = Color.from_hsv(ang, 0.78, 0.96, 1.0)
			var a_out: float = clampf(r_out + 0.5 - d, 0.0, 1.0)
			var a_in: float = clampf(d - (r_in - 0.5), 0.0, 1.0)
			col.a = a_out * a_in
			img.set_pixel(x, y, col)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_icon_cache["glass_custom_ring"] = tex
	return tex


static func make_flat_color_dot(
	c1: Color,
	c2: Color,
	split_dual: bool,
	is_selected: bool,
	tip: String,
	on_click: Callable,
	dot_sz: int = 30
) -> Control:
	var wrap: Control = Control.new()
	wrap.custom_minimum_size = Vector2(dot_sz, dot_sz)

	var ring: Panel = Panel.new()
	ring.name = "SelRing"
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var r_rad: int = dot_sz / 2
	ring.add_theme_stylebox_override(
		"panel",
		make_glass_box(Color(0, 0, 0, 0), GLASS_GOLD_LINE if is_selected else Color(0, 0, 0, 0), 2 if is_selected else 0, r_rad, 0.0, 0.0)
	)
	wrap.add_child(ring)

	var disc: TextureRect = TextureRect.new()
	disc.texture = get_flat_swatch_tex(c1, c2, split_dual)
	disc.set_anchors_preset(Control.PRESET_FULL_RECT)
	disc.offset_left = 3.0
	disc.offset_top = 3.0
	disc.offset_right = -3.0
	disc.offset_bottom = -3.0
	disc.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	disc.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(disc)

	var hit: Button = Button.new()
	hit.set_anchors_preset(Control.PRESET_FULL_RECT)
	hit.flat = true
	hit.tooltip_text = tip
	hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var hov_st: StyleBoxFlat = make_glass_box(Color(1, 1, 1, 0.08), GLASS_GOLD_LINE, 2, r_rad, 0.0, 0.0)
	hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	hit.add_theme_stylebox_override("hover", hov_st)
	hit.add_theme_stylebox_override("pressed", hov_st)
	hit.add_theme_stylebox_override("focus", hov_st)
	hit.pressed.connect(on_click)
	wrap.add_child(hit)
	return wrap


static func make_custom_color_dot(
	initial_col: Color,
	tip: String,
	on_change: Callable,
	dot_sz: int = 30
) -> Dictionary:
	var wrap: Control = Control.new()
	wrap.custom_minimum_size = Vector2(dot_sz, dot_sz)

	var hue_ring: TextureRect = TextureRect.new()
	hue_ring.texture = get_custom_picker_ring_tex()
	hue_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	hue_ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hue_ring.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hue_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(hue_ring)

	var core: Panel = Panel.new()
	core.set_anchors_preset(Control.PRESET_FULL_RECT)
	core.offset_left = 6.0
	core.offset_top = 6.0
	core.offset_right = -6.0
	core.offset_bottom = -6.0
	core.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var core_st: StyleBoxFlat = make_glass_box(initial_col, Color(1, 1, 1, 0.45), 1, maxi(6, (dot_sz - 12) / 2), 0.0, 0.0)
	core.add_theme_stylebox_override("panel", core_st)
	wrap.add_child(core)

	var cp: ColorPickerButton = ColorPickerButton.new()
	cp.set_anchors_preset(Control.PRESET_FULL_RECT)
	cp.flat = true
	cp.edit_alpha = false
	cp.color = initial_col
	cp.tooltip_text = tip
	cp.modulate = Color(1, 1, 1, 0.01)
	cp.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cp.color_changed.connect(func(c: Color) -> void:
		core_st.bg_color = c
		on_change.call(c)
	)
	wrap.add_child(cp)
	return {"wrap": wrap, "picker": cp, "core_style": core_st}


static func make_hairline_divider() -> ColorRect:
	var cr: ColorRect = ColorRect.new()
	cr.color = GLASS_DIVIDER
	cr.custom_minimum_size = Vector2(0, 1)
	return cr


static func make_section_header(title: String, font_sans: Font, right_hint: String = "") -> Control:
	if right_hint.is_empty():
		var l: Label = Label.new()
		l.text = title
		if font_sans != null:
			l.add_theme_font_override("font", font_sans)
		l.add_theme_font_size_override("font_size", 12)
		l.add_theme_color_override("font_color", GLASS_SEC_LABEL)
		return l
	var hb: HBoxContainer = HBoxContainer.new()
	var l1: Label = Label.new()
	l1.text = title
	l1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if font_sans != null:
		l1.add_theme_font_override("font", font_sans)
	l1.add_theme_font_size_override("font_size", 12)
	l1.add_theme_color_override("font_color", GLASS_SEC_LABEL)
	hb.add_child(l1)
	var l2: Label = Label.new()
	l2.text = right_hint
	if font_sans != null:
		l2.add_theme_font_override("font", font_sans)
	l2.add_theme_font_size_override("font_size", 11)
	l2.add_theme_color_override("font_color", GLASS_TEXT_MUTED)
	hb.add_child(l2)
	return hb


static func build_unified_top_nav(
	parent: Control,
	font_serif: Font,
	font_sans: Font,
	is_persona_active: bool,
	on_back: Callable,
	on_switch_other: Callable
) -> Dictionary:
	var top_hb: HBoxContainer = HBoxContainer.new()
	top_hb.anchor_left = 0.0
	top_hb.anchor_top = 0.0
	top_hb.anchor_right = 0.335
	top_hb.anchor_bottom = 0.0
	top_hb.offset_left = 26.0
	top_hb.offset_top = 16.0
	top_hb.offset_right = 0.0
	top_hb.offset_bottom = 54.0
	top_hb.add_theme_constant_override("separation", 10)
	parent.add_child(top_hb)

	var back_btn: Button = Button.new()
	back_btn.text = "←  Back"
	back_btn.custom_minimum_size = Vector2(102, 38)
	back_btn.tooltip_text = "Return to Main Menu (Esc)"
	apply_glass_pill_button(back_btn, false, font_sans, 13, false)
	back_btn.add_theme_stylebox_override("normal", make_glass_box(GLASS_PANEL_BG, GLASS_BORDER, 1, 9, 14.0, 5.0, 6))
	back_btn.pressed.connect(on_back)
	top_hb.add_child(back_btn)

	var sw_panel: PanelContainer = PanelContainer.new()
	sw_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sw_panel.add_theme_stylebox_override("panel", make_glass_box(GLASS_PANEL_BG, GLASS_BORDER, 1, 10, 4.0, 3.0, 6))
	top_hb.add_child(sw_panel)

	var sw_hb: HBoxContainer = HBoxContainer.new()
	sw_hb.add_theme_constant_override("separation", 4)
	sw_panel.add_child(sw_hb)

	var btn_persona: Button = Button.new()
	btn_persona.text = "Royal Persona"
	btn_persona.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_persona.custom_minimum_size = Vector2(0, 30)
	apply_glass_pill_button(btn_persona, is_persona_active, font_serif if font_serif != null else font_sans, 14, not is_persona_active)
	if not is_persona_active:
		btn_persona.add_theme_color_override("font_color", GLASS_TEXT_MUTED)
		btn_persona.pressed.connect(on_switch_other)
	sw_hb.add_child(btn_persona)

	var btn_stables: Button = Button.new()
	btn_stables.text = "Royal Stables"
	btn_stables.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_stables.custom_minimum_size = Vector2(0, 30)
	apply_glass_pill_button(btn_stables, not is_persona_active, font_serif if font_serif != null else font_sans, 14, is_persona_active)
	if is_persona_active:
		btn_stables.add_theme_color_override("font_color", GLASS_TEXT_MUTED)
		btn_stables.pressed.connect(on_switch_other)
	sw_hb.add_child(btn_stables)

	back_btn.focus_neighbor_right = back_btn.get_path_to(btn_persona)
	btn_persona.focus_neighbor_left = btn_persona.get_path_to(back_btn)
	btn_persona.focus_neighbor_right = btn_persona.get_path_to(btn_stables)
	btn_stables.focus_neighbor_left = btn_stables.get_path_to(btn_persona)

	return {
		"bar": top_hb,
		"back_btn": back_btn,
		"persona_btn": btn_persona,
		"stables_btn": btn_stables,
	}


static func build_armory_soon_panel(
	parent: VBoxContainer,
	font_serif: Font,
	font_sans: Font,
	is_mount_armory: bool
) -> void:
	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", make_glass_box(GLASS_CARD_BG, GLASS_BORDER, 1, 10, 16.0, 16.0))
	parent.add_child(card)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var title_lbl: Label = Label.new()
	title_lbl.text = "Mount Combat Barding — Coming Soon" if is_mount_armory else "Princess Tournament Armory — Coming Soon"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font_serif != null:
		title_lbl.add_theme_font_override("font", font_serif)
	title_lbl.add_theme_font_size_override("font_size", 15)
	title_lbl.add_theme_color_override("font_color", GLASS_TEXT_GOLD)
	vb.add_child(title_lbl)

	var desc_lbl: Label = Label.new()
	desc_lbl.text = (
		"Outfitting slots for articulated mount barding, chanfron head-plates, and wing/flank armor will unlock in the Combat Armory milestone."
		if is_mount_armory
		else "Outfitting slots for royal lances, rapiers, arcane halberds, parry crests, and tournament plate armor will unlock in the Combat Armory milestone."
	)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font_sans != null:
		desc_lbl.add_theme_font_override("font", font_sans)
	desc_lbl.add_theme_font_size_override("font_size", 12)
	desc_lbl.add_theme_color_override("font_color", GLASS_TEXT_MUTED)
	vb.add_child(desc_lbl)

	var slot_grid: GridContainer = GridContainer.new()
	slot_grid.columns = 2
	slot_grid.add_theme_constant_override("h_separation", 8)
	slot_grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(slot_grid)

	var slots: PackedStringArray = (
		PackedStringArray(["Chanfron (Head Plate)", "Crinet (Neck Guard)", "Peytral (Chest Barding)", "Flanchards & Wing Guards"])
		if is_mount_armory
		else PackedStringArray(["Primary Tournament Weapon", "Off-Hand & Parry Crest", "Pauldrons & Vambraces", "Cuirass & Combat Tassets"])
	)
	for sl_txt: String in slots:
		var sp: PanelContainer = PanelContainer.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp.custom_minimum_size = Vector2(0, 62)
		sp.add_theme_stylebox_override("panel", make_glass_box(Color(0.13, 0.09, 0.17, 0.72), GLASS_DIVIDER, 1, 8, 10.0, 10.0))
		slot_grid.add_child(sp)
		var svb: VBoxContainer = VBoxContainer.new()
		svb.alignment = BoxContainer.ALIGNMENT_CENTER
		svb.add_theme_constant_override("separation", 2)
		sp.add_child(svb)
		var l1: Label = Label.new()
		l1.text = sl_txt
		l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if font_sans != null:
			l1.add_theme_font_override("font", font_sans)
		l1.add_theme_font_size_override("font_size", 12)
		l1.add_theme_color_override("font_color", GLASS_TEXT_MAIN)
		svb.add_child(l1)
		var l2: Label = Label.new()
		l2.text = "Unlocks in Combat Milestone"
		l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if font_sans != null:
			l2.add_theme_font_override("font", font_sans)
		l2.add_theme_font_size_override("font_size", 10)
		l2.add_theme_color_override("font_color", GLASS_TEXT_LOCKED)
		svb.add_child(l2)


static func build_unsaved_confirm_modal(
	parent: Control,
	font_serif: Font,
	font_sans: Font,
	on_save_and_continue: Callable,
	on_discard_and_continue: Callable
) -> Control:
	var backdrop: ColorRect = ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.03, 0.02, 0.05, 0.62)
	backdrop.visible = false
	parent.add_child(backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(center)

	var dlg: PanelContainer = PanelContainer.new()
	dlg.custom_minimum_size = Vector2(420, 0)
	dlg.add_theme_stylebox_override("panel", make_glass_box(GLASS_MODAL_BG, GLASS_GOLD_LINE, 1, 14, 22.0, 20.0, 16))
	center.add_child(dlg)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	dlg.add_child(vb)

	var ttl: Label = Label.new()
	ttl.text = "Unsaved Changes"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font_serif != null:
		ttl.add_theme_font_override("font", font_serif)
	ttl.add_theme_font_size_override("font_size", 17)
	ttl.add_theme_color_override("font_color", GLASS_TEXT_GOLD)
	vb.add_child(ttl)

	var msg: Label = Label.new()
	msg.text = "You have unsaved customization changes. Would you like to save before leaving?"
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font_sans != null:
		msg.add_theme_font_override("font", font_sans)
	msg.add_theme_font_size_override("font_size", 13)
	msg.add_theme_color_override("font_color", GLASS_TEXT_MAIN)
	vb.add_child(msg)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	vb.add_child(hb)

	var b_cancel: Button = Button.new()
	b_cancel.text = "Cancel"
	b_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_cancel.custom_minimum_size = Vector2(0, 38)
	apply_glass_pill_button(b_cancel, false, font_sans, 12)
	b_cancel.pressed.connect(func() -> void: backdrop.visible = false)
	hb.add_child(b_cancel)

	var b_discard: Button = Button.new()
	b_discard.text = "Discard"
	b_discard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_discard.custom_minimum_size = Vector2(0, 38)
	apply_glass_pill_button(b_discard, false, font_sans, 12)
	b_discard.pressed.connect(func() -> void:
		backdrop.visible = false
		on_discard_and_continue.call()
	)
	hb.add_child(b_discard)

	var b_save: Button = Button.new()
	b_save.text = "Save & Leave"
	b_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_save.size_flags_stretch_ratio = 1.25
	b_save.custom_minimum_size = Vector2(0, 38)
	apply_emerald_cta_button(b_save, font_sans, 13)
	b_save.pressed.connect(func() -> void:
		backdrop.visible = false
		on_save_and_continue.call()
	)
	hb.add_child(b_save)

	return backdrop

