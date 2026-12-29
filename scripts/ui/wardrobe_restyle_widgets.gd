class_name WardrobeRestyleWidgets
extends RefCounted

## Custom Procedural 2D Visual Widgets for Locked Option C ("Style Your <Piece>" Floating Paintbox):
##   1. MagicThemePieCanvas — 3-slice color-pie circles (Main 50% / Pattern 25% / Trim 25%) + gold active ring
##   2. ClothFeelOrbCanvas  — 6 tactile shaded material spheres (Silk, Plush Velvet, Brocade, Fairy Sheer, Leather, Armor)
##   3. FunPatternTileCanvas — 8 live-dyed graphic pattern swatch tiles (Plain, Royal Plaid, Polka Dots, Stars, Hearts, Lace, Diamonds, Stripes)

const MAGIC_COLOR_THEMES: Array[Dictionary] = [
	{
		"name": "Emerald Court",
		"colors": [Color(0.08, 0.40, 0.27, 1.0), Color(0.20, 0.58, 0.40, 1.0), Color(0.92, 0.76, 0.34, 1.0)],
	},
	{
		"name": "Strawberry",
		"colors": [Color(0.94, 0.46, 0.60, 1.0), Color(1.0, 0.94, 0.90, 1.0), Color(0.94, 0.76, 0.42, 1.0)],
	},
	{
		"name": "Starlight",
		"colors": [Color(0.38, 0.46, 0.88, 1.0), Color(0.84, 0.88, 1.0, 1.0), Color(0.96, 0.84, 0.44, 1.0)],
	},
	{
		"name": "Royal Ruby",
		"colors": [Color(0.68, 0.12, 0.24, 1.0), Color(0.98, 0.94, 0.89, 1.0), Color(0.93, 0.76, 0.34, 1.0)],
	},
	{
		"name": "Sunlit Gold",
		"colors": [Color(0.90, 0.72, 0.28, 1.0), Color(1.0, 0.96, 0.88, 1.0), Color(0.56, 0.34, 0.14, 1.0)],
	},
	{
		"name": "Midnight",
		"colors": [Color(0.14, 0.13, 0.22, 1.0), Color(0.76, 0.82, 0.92, 1.0), Color(0.88, 0.74, 0.38, 1.0)],
	},
]

const CLOTH_FEEL_OPTIONS: Array[Dictionary] = [
	{"id": 0, "label": "Silk"},
	{"id": 2, "label": "Plush Velvet"},
	{"id": 1, "label": "Brocade"},
	{"id": 5, "label": "Fairy Sheer"},
	{"id": 3, "label": "Leather"},
	{"id": 4, "label": "Armor"},
]

const FUN_PATTERN_OPTIONS: Array[Dictionary] = [
	{"id": 0, "label": "Plain"},
	{"id": 1, "label": "Royal Plaid"},
	{"id": 6, "label": "Polka Dots"},
	{"id": 7, "label": "Stars"},
	{"id": 8, "label": "Hearts"},
	{"id": 2, "label": "Lace"},
	{"id": 4, "label": "Diamonds"},
	{"id": 9, "label": "Stripes"},
]

const ROYAL_JEWEL_THEMES: Array[Dictionary] = [
	{
		"name": "Ruby & Gold",
		"short": "Ruby",
		"colors": [Color(0.95, 0.77, 0.28, 1.0), Color(0.84, 0.10, 0.24, 1.0), Color(1.0, 0.94, 0.80, 1.0)],
		"mats": [0, 1, 0],
	},
	{
		"name": "Sapphire & Silver",
		"short": "Sapphire",
		"colors": [Color(0.84, 0.88, 0.95, 1.0), Color(0.12, 0.38, 0.92, 1.0), Color(0.94, 0.97, 1.0, 1.0)],
		"mats": [0, 1, 1],
	},
	{
		"name": "Rose Pearl",
		"short": "Pearl",
		"colors": [Color(0.92, 0.65, 0.62, 1.0), Color(0.98, 0.95, 0.93, 1.0), Color(0.96, 0.76, 0.82, 1.0)],
		"mats": [0, 2, 2],
	},
	{
		"name": "Elven Emerald",
		"short": "Emerald",
		"colors": [Color(0.90, 0.75, 0.32, 1.0), Color(0.08, 0.72, 0.42, 1.0), Color(0.76, 0.96, 0.82, 1.0)],
		"mats": [0, 1, 0],
	},
	{
		"name": "Starlight Opal",
		"short": "Opal",
		"colors": [Color(0.88, 0.90, 0.98, 1.0), Color(0.86, 0.90, 1.0, 1.0), Color(0.96, 0.84, 0.48, 1.0)],
		"mats": [0, 3, 1],
	},
	{
		"name": "Gothic Amethyst",
		"short": "Amethyst",
		"colors": [Color(0.22, 0.22, 0.28, 1.0), Color(0.58, 0.20, 0.88, 1.0), Color(0.90, 0.78, 0.98, 1.0)],
		"mats": [0, 1, 4],
	},
]

const JEWEL_SWATCHES: Array[Dictionary] = [
	{"name": "24K Royal Gold", "color": Color(0.95, 0.77, 0.28, 1.0)},
	{"name": "Rose Gold", "color": Color(0.92, 0.64, 0.60, 1.0)},
	{"name": "Sterling Silver", "color": Color(0.85, 0.89, 0.95, 1.0)},
	{"name": "Obsidian Steel", "color": Color(0.20, 0.20, 0.26, 1.0)},
	{"name": "Pigeon-Blood Ruby", "color": Color(0.84, 0.10, 0.24, 1.0)},
	{"name": "Royal Sapphire", "color": Color(0.12, 0.38, 0.92, 1.0)},
	{"name": "Elven Emerald", "color": Color(0.08, 0.72, 0.42, 1.0)},
	{"name": "Imperial Amethyst", "color": Color(0.58, 0.22, 0.88, 1.0)},
	{"name": "Pink Tourmaline", "color": Color(0.96, 0.38, 0.66, 1.0)},
	{"name": "Sunlit Citrine", "color": Color(0.98, 0.72, 0.16, 1.0)},
	{"name": "Sky Aquamarine", "color": Color(0.32, 0.86, 0.92, 1.0)},
	{"name": "Moon Pearl Ivory", "color": Color(0.98, 0.95, 0.92, 1.0)},
]

const JEWEL_FINISH_OPTIONS: Array[Dictionary] = [
	{"id": 0, "label": "Shiny Metal", "short": "Metal"},
	{"id": 1, "label": "Faceted Gem", "short": "Gem"},
	{"id": 2, "label": "Smooth Pearl", "short": "Pearl"},
	{"id": 3, "label": "Rainbow Opal", "short": "Opal"},
	{"id": 4, "label": "Glossy Enamel", "short": "Enamel"},
]


class MagicThemePieCanvas extends Control:
	var c0: Color = Color(0.08, 0.40, 0.27)
	var c1: Color = Color(0.20, 0.58, 0.40)
	var c2: Color = Color(0.92, 0.76, 0.34)
	var is_active: bool = false
	var is_hovered: bool = false

	func _draw() -> void:
		var center: Vector2 = size * 0.5
		var rad: float = minf(size.x, size.y) * 0.5 - 4.0
		_draw_sector(center, rad, PI * 0.5, PI * 1.5, c0)
		_draw_sector(center, rad, -PI * 0.5, 0.0, c2)
		_draw_sector(center, rad, 0.0, PI * 0.5, c1)
		draw_arc(center, rad, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.35), 1.2, true)
		if is_active:
			draw_arc(center, rad + 2.6, 0.0, TAU, 44, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 2.2, true)
		elif is_hovered:
			draw_arc(center, rad + 2.2, 0.0, TAU, 44, Color(0.96, 0.86, 0.62, 0.65), 1.5, true)

	func _draw_sector(center: Vector2, r: float, a0: float, a1: float, col: Color) -> void:
		var pts: PackedVector2Array = PackedVector2Array()
		pts.append(center)
		var steps: int = 16
		for i: int in range(steps + 1):
			var a: float = lerpf(a0, a1, float(i) / float(steps))
			pts.append(center + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, col)


class ClothFeelOrbCanvas extends Control:
	var fabric_id: int = 0
	var tint_col: Color = Color(0.85, 0.25, 0.38)
	var is_active: bool = false
	var is_hovered: bool = false

	func _draw() -> void:
		var center: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.5 - 4.0

		match fabric_id:
			0: # Silk — smooth ivory-rose satin sphere with crisp curved specular ribbon
				draw_circle(center, r, Color(0.88, 0.83, 0.80))
				draw_circle(center + Vector2(-r * 0.16, -r * 0.16), r * 0.72, Color(0.97, 0.94, 0.91))
				draw_arc(center + Vector2(0.0, r * 0.08), r * 0.62, -PI * 0.82, -PI * 0.18, 20, Color(1.0, 1.0, 1.0, 0.88), 3.0, true)
			2: # Plush Velvet — rich deep jewel core with glowing soft grazing peach-fuzz rim
				var base_v: Color = Color(0.06, 0.34, 0.24)
				draw_circle(center, r, base_v.darkened(0.45))
				draw_circle(center + Vector2(r * 0.10, r * 0.10), r * 0.78, base_v)
				draw_arc(center, r * 0.82, -PI * 0.92, PI * 0.15, 28, Color(0.26, 0.78, 0.56, 0.85), 3.6, true)
			1: # Royal Brocade — warm champagne-gold sphere with woven damask diamond lattice
				draw_circle(center, r, Color(0.76, 0.58, 0.26))
				draw_circle(center - Vector2(r * 0.14, r * 0.14), r * 0.74, Color(0.93, 0.78, 0.42))
				for o: float in [-0.42, 0.0, 0.42]:
					draw_line(center + Vector2(-r * 0.55, o * r), center + Vector2(r * 0.55, (o + 0.32) * r), Color(1.0, 0.94, 0.70, 0.55), 1.3, true)
					draw_line(center + Vector2(-r * 0.55, (o + 0.32) * r), center + Vector2(r * 0.55, o * r), Color(1.0, 0.94, 0.70, 0.55), 1.3, true)
			5: # Fairy Sheer — gossamer translucent lavender-pearl bubble with twin airy veil folds
				draw_circle(center, r, Color(0.24, 0.20, 0.34, 0.55))
				draw_circle(center - Vector2(r * 0.16, r * 0.18), r * 0.65, Color(0.84, 0.86, 1.0, 0.46))
				draw_circle(center + Vector2(r * 0.18, r * 0.14), r * 0.54, Color(0.98, 0.84, 0.96, 0.42))
				draw_arc(center, r * 0.88, -PI * 0.85, -PI * 0.15, 22, Color(1.0, 0.98, 1.0, 0.90), 2.2, true)
			3: # Leather — warm saddle-brown sphere with stitched seam line & satin highlight
				draw_circle(center, r, Color(0.36, 0.21, 0.13))
				draw_circle(center - Vector2(r * 0.16, r * 0.18), r * 0.68, Color(0.54, 0.34, 0.22))
				draw_circle(center - Vector2(r * 0.28, r * 0.28), r * 0.22, Color(0.76, 0.56, 0.40, 0.65))
				draw_arc(center, r * 0.64, PI * 0.15, PI * 0.85, 10, Color(0.90, 0.74, 0.44, 0.75), 1.3, true)
			4: # Armor — gleaming silver-steel metallic MatCap breastplate orb
				draw_circle(center, r, Color(0.32, 0.36, 0.44))
				draw_circle(center - Vector2(r * 0.12, r * 0.16), r * 0.74, Color(0.68, 0.74, 0.82))
				draw_circle(center - Vector2(r * 0.26, r * 0.28), r * 0.30, Color(0.98, 0.99, 1.0))
				draw_arc(center, r * 0.78, PI * 0.20, PI * 0.80, 18, Color(0.92, 0.78, 0.42, 0.85), 2.0, true)

		draw_arc(center, r, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.32), 1.1, true)
		if is_active:
			draw_arc(center, r + 2.6, 0.0, TAU, 44, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 2.3, true)
		elif is_hovered:
			draw_arc(center, r + 2.2, 0.0, TAU, 44, Color(0.96, 0.86, 0.62, 0.65), 1.5, true)


class JewelFinishOrbCanvas extends Control:
	var finish_id: int = 0 # 0=Shiny Metal, 1=Faceted Gem, 2=Smooth Pearl, 3=Rainbow Opal, 4=Glossy Enamel
	var tint_col: Color = Color(0.84, 0.12, 0.26)
	var is_active: bool = false
	var is_hovered: bool = false

	func _draw() -> void:
		var center: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.5 - 4.0

		match finish_id:
			0: # Shiny Metal — gleaming gold/silver dual-band anime metallic sphere
				var m_col: Color = Color(0.94, 0.76, 0.28)
				draw_circle(center, r, m_col.darkened(0.52))
				draw_circle(center - Vector2(r * 0.12, r * 0.14), r * 0.78, m_col)
				draw_line(center + Vector2(-r * 0.56, r * 0.16), center + Vector2(r * 0.56, -r * 0.22), m_col.darkened(0.45), 3.2, true)
				draw_circle(center - Vector2(r * 0.26, r * 0.28), r * 0.30, Color(1.0, 0.99, 0.90))
			1: # Faceted Gem — octagonal ruby/gem prism with lower caustic glow & crisp star catchlight
				var g_col: Color = tint_col if tint_col.s > 0.25 else Color(0.86, 0.12, 0.28)
				_draw_ngon(center, r, 8, g_col.darkened(0.48))
				_draw_ngon(center + Vector2(0.0, r * 0.12), r * 0.76, 8, g_col.lightened(0.26))
				_draw_ngon(center, r * 0.54, 8, g_col)
				draw_circle(center - Vector2(r * 0.26, r * 0.28), r * 0.16, Color.WHITE)
				draw_line(center - Vector2(r * 0.44, r * 0.28), center - Vector2(r * 0.08, r * 0.28), Color.WHITE, 1.4, true)
				draw_line(center - Vector2(r * 0.26, r * 0.46), center - Vector2(r * 0.26, r * 0.10), Color.WHITE, 1.4, true)
			2: # Smooth Pearl — creamy ivory sphere with rose-pink & cyan orient Fresnel halo
				draw_circle(center, r, Color(0.88, 0.84, 0.86))
				draw_circle(center - Vector2(r * 0.10, r * 0.12), r * 0.80, Color(0.98, 0.96, 0.94))
				draw_arc(center, r * 0.82, PI * 0.10, PI * 0.95, 22, Color(1.0, 0.76, 0.88, 0.80), 2.8, true)
				draw_arc(center, r * 0.82, -PI * 0.90, -PI * 0.10, 22, Color(0.76, 0.96, 1.0, 0.75), 2.4, true)
				draw_circle(center - Vector2(r * 0.26, r * 0.28), r * 0.20, Color.WHITE)
			3: # Rainbow Opal — milky cabochon with pastel pink, mint & sky-blue spectral fire
				draw_circle(center, r, Color(0.86, 0.88, 0.98))
				draw_circle(center - Vector2(r * 0.20, -r * 0.12), r * 0.52, Color(1.0, 0.72, 0.88, 0.85))
				draw_circle(center + Vector2(r * 0.22, r * 0.16), r * 0.48, Color(0.66, 0.98, 0.86, 0.85))
				draw_circle(center + Vector2(r * 0.06, -r * 0.24), r * 0.46, Color(0.68, 0.86, 1.0, 0.85))
				draw_circle(center - Vector2(r * 0.26, r * 0.26), r * 0.19, Color.WHITE)
			_: # Glossy Enamel — saturated royal cloisonné sphere with crisp curved white cel ribbon
				var e_col: Color = tint_col if tint_col.s > 0.20 else Color(0.46, 0.18, 0.76)
				draw_circle(center, r, e_col.darkened(0.32))
				draw_circle(center - Vector2(r * 0.08, r * 0.10), r * 0.84, e_col)
				draw_arc(center, r * 0.66, -PI * 0.82, -PI * 0.26, 18, Color.WHITE, 3.0, true)

		draw_arc(center, r, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.36), 1.1, true)
		if is_active:
			draw_arc(center, r + 2.6, 0.0, TAU, 44, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 2.3, true)
		elif is_hovered:
			draw_arc(center, r + 2.2, 0.0, TAU, 44, Color(0.96, 0.86, 0.62, 0.65), 1.5, true)

	func _draw_ngon(c: Vector2, rad: float, sides: int, col: Color) -> void:
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(sides):
			var a: float = TAU * float(i) / float(sides) - PI * 0.125
			pts.append(c + Vector2(cos(a), sin(a)) * rad)
		draw_colored_polygon(pts, col)


class FunPatternTileCanvas extends Control:
	var pattern_id: int = 0
	var col_main: Color = Color(0.16, 0.38, 0.28)
	var col_pat: Color = Color(0.96, 0.92, 0.86)
	var col_trim: Color = Color(0.94, 0.78, 0.36)
	var is_active: bool = false
	var is_hovered: bool = false

	func _draw() -> void:
		var pad: float = 3.0
		var r: Rect2 = Rect2(Vector2(pad, pad), size - Vector2(pad * 2.0, pad * 2.0))
		draw_rect(r, col_main, true)

		var cx: float = r.position.x + r.size.x * 0.5
		var cy: float = r.position.y + r.size.y * 0.5

		match pattern_id:
			1: # Royal Plaid
				var c_band: Color = Color(col_pat.r, col_pat.g, col_pat.b, 0.55)
				draw_rect(Rect2(r.position.x + r.size.x * 0.22, r.position.y, r.size.x * 0.20, r.size.y), c_band, true)
				draw_rect(Rect2(r.position.x, r.position.y + r.size.y * 0.24, r.size.x, r.size.y * 0.20), c_band, true)
				draw_line(Vector2(r.position.x + r.size.x * 0.68, r.position.y), Vector2(r.position.x + r.size.x * 0.68, r.end.y), col_trim, 1.6)
				draw_line(Vector2(r.position.x, r.position.y + r.size.y * 0.70), Vector2(r.end.x, r.position.y + r.size.y * 0.70), col_trim, 1.6)
			6: # Polka Dots
				for dy: int in range(3):
					var row_shift: float = 0.17 if (dy % 2 == 1) else 0.0
					for dx: int in range(3):
						var px: float = r.position.x + r.size.x * (0.20 + float(dx) * 0.30 + row_shift)
						var py: float = r.position.y + r.size.y * (0.22 + float(dy) * 0.28)
						if px > r.position.x + 4.0 and px < r.end.x - 4.0:
							draw_circle(Vector2(px, py), 3.6, col_pat)
			7: # Stars
				for pt: Vector2 in [Vector2(0.30, 0.32), Vector2(0.72, 0.30), Vector2(0.50, 0.68), Vector2(0.24, 0.74), Vector2(0.78, 0.72)]:
					var sp: Vector2 = r.position + Vector2(r.size.x * pt.x, r.size.y * pt.y)
					_draw_star4(sp, 5.2 if pt.y < 0.70 else 3.6, col_trim)
			8: # Hearts
				for pt2: Vector2 in [Vector2(0.30, 0.34), Vector2(0.70, 0.34), Vector2(0.50, 0.70)]:
					var hp: Vector2 = r.position + Vector2(r.size.x * pt2.x, r.size.y * pt2.y)
					_draw_heart(hp, 4.6, col_pat)
			2: # Lace
				var lace_c: Color = Color(col_pat.r, col_pat.g, col_pat.b, 0.80)
				for ly: float in [0.28, 0.56, 0.82]:
					for lx: float in [0.22, 0.50, 0.78]:
						draw_arc(r.position + Vector2(r.size.x * lx, r.size.y * ly), 5.5, PI, TAU, 10, lace_c, 1.4, true)
			4: # Diamonds
				for dy2: int in range(2):
					for dx2: int in range(2):
						var dp: Vector2 = r.position + Vector2(r.size.x * (0.30 + float(dx2) * 0.40), r.size.y * (0.30 + float(dy2) * 0.40))
						var dpts: PackedVector2Array = PackedVector2Array([
							dp + Vector2(0.0, -6.5), dp + Vector2(5.5, 0.0), dp + Vector2(0.0, 6.5), dp + Vector2(-5.5, 0.0)
						])
						draw_colored_polygon(dpts, col_pat if ((dx2 + dy2) % 2 == 0) else col_trim)
			9: # Stripes
				for sx_f: float in [0.18, 0.46, 0.74]:
					draw_rect(Rect2(r.position.x + r.size.x * sx_f, r.position.y, r.size.x * 0.14, r.size.y), col_pat, true)
					draw_line(Vector2(r.position.x + r.size.x * (sx_f - 0.04), r.position.y), Vector2(r.position.x + r.size.x * (sx_f - 0.04), r.end.y), col_trim, 1.1)
			_: # Plain — subtle diagonal sheen line
				draw_line(Vector2(cx - 8.0, cy + 8.0), Vector2(cx + 8.0, cy - 8.0), Color(1.0, 1.0, 1.0, 0.16), 2.0, true)

		var border_c: Color = RoyalAtelierThemeBuilder.GLASS_GOLD_LINE if is_active else (Color(0.96, 0.86, 0.62, 0.75) if is_hovered else RoyalAtelierThemeBuilder.GLASS_CARD_BORDER)
		draw_rect(r, border_c, false, 2.2 if is_active else 1.2)

	func _draw_star4(c: Vector2, rad: float, col: Color) -> void:
		var inner: float = rad * 0.34
		var pts: PackedVector2Array = PackedVector2Array([
			c + Vector2(0.0, -rad), c + Vector2(inner, -inner),
			c + Vector2(rad, 0.0), c + Vector2(inner, inner),
			c + Vector2(0.0, rad), c + Vector2(-inner, inner),
			c + Vector2(-rad, 0.0), c + Vector2(-inner, -inner),
		])
		draw_colored_polygon(pts, col)

	func _draw_heart(c: Vector2, s: float, col: Color) -> void:
		draw_circle(c + Vector2(-s * 0.45, -s * 0.25), s * 0.52, col)
		draw_circle(c + Vector2(s * 0.45, -s * 0.25), s * 0.52, col)
		var tri: PackedVector2Array = PackedVector2Array([
			c + Vector2(-s * 0.94, -s * 0.05),
			c + Vector2(s * 0.94, -s * 0.05),
			c + Vector2(0.0, s * 0.95),
		])
		draw_colored_polygon(tri, col)


static func make_labeled_visual_button(
	canvas_ctrl: Control,
	canvas_size: Vector2,
	caption: String,
	is_active: bool,
	font: Font,
	tooltip: String,
	on_click: Callable
) -> Control:
	var wrap: Control = Control.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.custom_minimum_size = Vector2(maxf(canvas_size.x + 6.0, 52.0), canvas_size.y + 20.0)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 3)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(vb)

	canvas_ctrl.custom_minimum_size = canvas_size
	canvas_ctrl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	canvas_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(canvas_ctrl)

	var lbl: Label = Label.new()
	lbl.text = caption
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if font != null:
		lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override(
		"font_color",
		RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD if is_active else RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN
	)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(lbl)

	var btn: Button = Button.new()
	btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	btn.flat = true
	btn.tooltip_text = tooltip
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	var foc_st: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(Color(1, 1, 1, 0.04), RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 6, 0.0, 0.0)
	btn.add_theme_stylebox_override("focus", foc_st)
	btn.mouse_entered.connect(func() -> void:
		canvas_ctrl.set("is_hovered", true)
		canvas_ctrl.queue_redraw()
	)
	btn.mouse_exited.connect(func() -> void:
		canvas_ctrl.set("is_hovered", false)
		canvas_ctrl.queue_redraw()
	)
	btn.pressed.connect(on_click)
	wrap.add_child(btn)
	return wrap
