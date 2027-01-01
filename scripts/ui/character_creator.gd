extends Node3D

const MAIN_MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"
const MOUNTS_CONFIGURATOR_SCENE: String = "res://scenes/ui/mounts_configurator.tscn"
const PRINCESS_CHAR_SCENE: PackedScene = preload("res://scenes/entities/princess_character.tscn")
const UI_ART_DIR: String = "res://scenes/ui/art"
const UI_CARDS_DIR: String = "res://scenes/ui/art/cards"
const UI_SLOTS_DIR: String = "res://scenes/ui/art/slots"
const FONT_SERIF_PATH: String = "res://scenes/ui/fonts/Cinzel-Bold.ttf"
const FONT_SANS_PATH: String = "res://scenes/ui/fonts/Nunito-SemiBold.ttf"
const MAX_UNDO_STEPS: int = 20

const SLOT_SILHOUETTE_FILENAMES: Dictionary = {
	"OUTER_COAT": "icon_slot_outer_coat.png",
	"MID_TOP": "icon_slot_mid_top.png",
	"INNER_TOP": "icon_slot_inner_top.png",
	"BOTTOM": "icon_slot_bottom.png",
	"DRESS": "icon_slot_dress.png",
	"LEGWEAR": "icon_slot_legwear.png",
	"SHOES": "icon_slot_shoes.png",
	"GLOVES": "icon_slot_gloves.png",
	"CROWN": "icon_slot_crown.png",
	"HAT": "icon_slot_hat.png",
	"__BASE__": "icon_slot_base.png",
	"EYEWEAR": "icon_slot_eyewear.png",
	"EARRINGS": "icon_slot_earrings.png",
	"NECKLACE": "icon_slot_necklace.png",
	"BRACELETS": "icon_slot_bracelets.png",
	"RINGS": "icon_slot_rings.png",
}

const COL_GOLD_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_GOLD
const COL_GOLD_ACCENT: Color = RoyalAtelierThemeBuilder.GLASS_GOLD_LINE
const COL_IVORY_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_MAIN
const COL_MUTED_TEXT: Color = RoyalAtelierThemeBuilder.GLASS_TEXT_MUTED
const COL_PLUM_DARK: Color = RoyalAtelierThemeBuilder.GLASS_PANEL_BG
const COL_CARD_BG: Color = RoyalAtelierThemeBuilder.GLASS_CARD_BG
const COL_GOLD_LINE: Color = RoyalAtelierThemeBuilder.GLASS_BORDER

# Legacy 9-category metadata retained for select_tab(0..8, sub_idx) compatibility
const CATEGORY_META: Array[Dictionary] = [
	{"name": "Body", "subs": ["Archetypes"]},
	{"name": "Face", "subs": ["Jawline", "Nose", "Mouth"]},
	{"name": "Eyes", "subs": ["Eye Style", "Iris Jewel", "Eyebrows"]},
	{"name": "Makeup", "subs": ["Blush & Freckles", "Shadow & Lips"]},
	{"name": "Skin", "subs": ["Skin Tones"]},
	{"name": "Hair", "subs": ["Crown", "Bangs", "Back"]},
	{"name": "Lingerie", "subs": ["Tops (8)", "Bottoms (8)"]},
	{"name": "Outfits", "subs": ["Inner Tops", "Corsets & Vests", "Coats & Mantles", "Skirts & Pants", "Legwear", "Gloves", "Hats"]},
	{"name": "Jewels", "subs": ["Shoes", "Crowns", "Eyewear", "Earrings", "Bracelets", "Rings"]},
]

const PERSONA_SECTIONS: Array[Dictionary] = [
	{"name": "Body & Skin", "subs": []},
	{"name": "Face", "subs": ["Jawline", "Nose", "Mouth"]},
	{"name": "Eyes", "subs": ["Eye & Lash", "Jewel Iris", "Eyebrows"]},
	{"name": "Hair & Makeup", "subs": ["Crown", "Bangs", "Back", "Makeup & Marks"]},
]

# 16-Tile Visual Paperdoll Matrix (4x4): 14 modular garment/accessory slots + Dresses + Base Undergarment layer.
# Dresses share the BOTTOM slot; "one_piece" and "tile" keep the two tiles apart.
const PAPERDOLL_SLOTS: Array[Dictionary] = [
	{"short": "Coat", "title": "Coats & Mantles", "slot_key": "OUTER_COAT", "slot": GarmentData.GarmentSlot.OUTER_COAT, "cam": "full"},
	{"short": "Corset", "title": "Corsets & Vests", "slot_key": "MID_TOP", "slot": GarmentData.GarmentSlot.MID_TOP, "cam": "upper"},
	{"short": "Top", "title": "Inner Tops", "slot_key": "INNER_TOP", "slot": GarmentData.GarmentSlot.INNER_TOP, "cam": "upper"},
	{"short": "Dress", "title": "Dresses", "slot_key": "BOTTOM", "slot": GarmentData.GarmentSlot.BOTTOM, "cam": "full", "tile": "DRESS", "one_piece": true},
	{"short": "Skirt", "title": "Skirts & Breeches", "slot_key": "BOTTOM", "slot": GarmentData.GarmentSlot.BOTTOM, "cam": "full"},
	{"short": "Base", "title": "Base Layer & Lace", "slot_key": "__BASE__", "slot": -1, "cam": "full"},
	{"short": "Legs", "title": "Legwear", "slot_key": "LEGWEAR", "slot": GarmentData.GarmentSlot.LEGWEAR, "cam": "full"},
	{"short": "Boots", "title": "Boots & Heels", "slot_key": "SHOES", "slot": GarmentData.GarmentSlot.SHOES, "cam": "footwear"},
	{"short": "Gloves", "title": "Gloves & Gauntlets", "slot_key": "GLOVES", "slot": GarmentData.GarmentSlot.GLOVES, "cam": "hands"},
	{"short": "Hat", "title": "Hats & Headwear", "slot_key": "HAT", "slot": GarmentData.GarmentSlot.HAT, "cam": "hat"},
	{"short": "Crown", "title": "Royal Crowns & Tiaras", "slot_key": "CROWN", "slot": GarmentData.GarmentSlot.CROWN, "cam": "hat"},
	{"short": "Glasses", "title": "Eyewear", "slot_key": "EYEWEAR", "slot": GarmentData.GarmentSlot.EYEWEAR, "cam": "face"},
	{"short": "Ears", "title": "Earrings", "slot_key": "EARRINGS", "slot": GarmentData.GarmentSlot.EARRINGS, "cam": "face"},
	{"short": "Neck", "title": "Necklaces & Chokers", "slot_key": "NECKLACE", "slot": GarmentData.GarmentSlot.NECKLACE, "cam": "upper"},
	{"short": "Wrists", "title": "Bracelets & Cuffs", "slot_key": "BRACELETS", "slot": GarmentData.GarmentSlot.BRACELETS, "cam": "hands"},
	{"short": "Rings", "title": "Royal Rings", "slot_key": "RINGS", "slot": GarmentData.GarmentSlot.RINGS, "cam": "hands"},
]

const WARDROBE_SUB_SLOTS: Array[GarmentData.GarmentSlot] = [
	GarmentData.GarmentSlot.INNER_TOP,
	GarmentData.GarmentSlot.MID_TOP,
	GarmentData.GarmentSlot.OUTER_COAT,
	GarmentData.GarmentSlot.BOTTOM,
	GarmentData.GarmentSlot.LEGWEAR,
	GarmentData.GarmentSlot.GLOVES,
	GarmentData.GarmentSlot.HAT,
]

const ACCESSORY_SUB_SLOTS: Array[GarmentData.GarmentSlot] = [
	GarmentData.GarmentSlot.SHOES,
	GarmentData.GarmentSlot.CROWN,
	GarmentData.GarmentSlot.EYEWEAR,
	GarmentData.GarmentSlot.EARRINGS,
	GarmentData.GarmentSlot.NECKLACE,
	GarmentData.GarmentSlot.BRACELETS,
	GarmentData.GarmentSlot.RINGS,
]

const WARDROBE_ROYAL_SWATCHES: Array[Dictionary] = [
	{"name": "Royal Crimson", "p": Color(0.76, 0.14, 0.26, 1.0), "s": Color(0.97, 0.94, 0.89, 1.0), "t": Color(0.92, 0.76, 0.32, 1.0)},
	{"name": "Ivory Gold", "p": Color(0.96, 0.94, 0.88, 1.0), "s": Color(0.84, 0.76, 0.66, 1.0), "t": Color(0.92, 0.76, 0.32, 1.0)},
	{"name": "Sapphire Court", "p": Color(0.16, 0.30, 0.68, 1.0), "s": Color(0.90, 0.94, 0.98, 1.0), "t": Color(0.94, 0.80, 0.38, 1.0)},
	{"name": "Emerald Crown", "p": Color(0.12, 0.46, 0.34, 1.0), "s": Color(0.94, 0.92, 0.86, 1.0), "t": Color(0.94, 0.80, 0.38, 1.0)},
	{"name": "Obsidian Gold", "p": Color(0.14, 0.12, 0.18, 1.0), "s": Color(0.32, 0.18, 0.28, 1.0), "t": Color(0.92, 0.76, 0.34, 1.0)},
	{"name": "Sakura Silk", "p": Color(0.96, 0.74, 0.84, 1.0), "s": Color(0.99, 0.96, 0.97, 1.0), "t": Color(0.90, 0.64, 0.74, 1.0)},
	{"name": "Amethyst Gala", "p": Color(0.42, 0.22, 0.62, 1.0), "s": Color(0.88, 0.82, 0.96, 1.0), "t": Color(0.92, 0.78, 0.42, 1.0)},
	{"name": "Silver Valkyrie", "p": Color(0.84, 0.87, 0.92, 1.0), "s": Color(0.28, 0.32, 0.44, 1.0), "t": Color(0.94, 0.80, 0.40, 1.0)},
	{"name": "Saddle Leather", "p": Color(0.42, 0.24, 0.14, 1.0), "s": Color(0.76, 0.62, 0.44, 1.0), "t": Color(0.88, 0.70, 0.30, 1.0)},
	{"name": "Celestial Azure", "p": Color(0.34, 0.68, 0.94, 1.0), "s": Color(0.96, 0.98, 1.0, 1.0), "t": Color(0.94, 0.82, 0.42, 1.0)},
	{"name": "Burgundy Velvet", "p": Color(0.46, 0.10, 0.20, 1.0), "s": Color(0.18, 0.10, 0.16, 1.0), "t": Color(0.92, 0.76, 0.34, 1.0)},
	{"name": "Forest Ranger", "p": Color(0.20, 0.38, 0.24, 1.0), "s": Color(0.48, 0.32, 0.20, 1.0), "t": Color(0.86, 0.72, 0.36, 1.0)},
]

const QUICK_ROYAL_OUTFIT_SETS: Array[Dictionary] = [
	{
		"label": "Cavalier",
		"full_label": "Royal Cavalier",
		"slots": {
			"INNER_TOP": &"inner_01a_royal_jabot_poet",
			"MID_TOP": &"mid_01a_royal_brocade_corset",
			"OUTER_COAT": &"outer_01a_open_cavalier_longcoat",
			"BOTTOM": &"bottom_04b_aristocrat_knee_breeches",
			"LEGWEAR": &"leg_03b_goldpiped_velvet_tights",
			"GLOVES": &"glove_02b_cuffed_falconer_gauntlets",
			"SHOES": &"shoe_01a_courser_buckled_boots",
			"HAT": &"hat_01b_cavalier_tricorne",
		},
	},
	{
		"label": "Valkyrie",
		"full_label": "Valkyrie Knight",
		"slots": {
			"INNER_TOP": &"inner_05b_knight_flared_doublet",
			"MID_TOP": &"mid_03b_valkyrie_engraved_cuirass",
			"OUTER_COAT": &"outer_08a_valkyrie_winged_surcoat",
			"BOTTOM": &"bottom_06a_armored_tasset_skirt",
			"LEGWEAR": &"leg_08a_knight_maille_chausses",
			"GLOVES": &"glove_03b_valkyrie_demi_gauntlets",
			"SHOES": &"shoe_02a_valkyrie_winged_sabatons",
			"CROWN": &"crown_02b_winged_swan_tiara",
		},
	},
	{
		"label": "Court Rose",
		"full_label": "Court Rose",
		"slots": {
			"INNER_TOP": &"inner_03a_pastoral_offshoulder",
			"MID_TOP": &"mid_01a_royal_brocade_corset",
			"OUTER_COAT": &"outer_06a_gossamer_fairy_shawl",
			"BOTTOM": &"bottom_01a_highlow_ballgown_skirt",
			"LEGWEAR": &"leg_01b_twinbow_thigh_highs",
			"GLOVES": &"glove_01b_bridal_lace_sleeves",
			"SHOES": &"shoe_03a_court_ribbon_heels",
			"CROWN": &"crown_01a_sovereign_imperial",
			"EARRINGS": &"earring_01a_bow_pearl_teardrop",
		},
		"palettes": {
			"INNER_TOP": [Color(1.0, 0.965, 0.949, 1.0), Color(0.992, 0.918, 0.937, 1.0), Color(0.898, 0.722, 0.357, 1.0)],
			"MID_TOP": [Color(0.545, 0.102, 0.220, 1.0), Color(0.973, 0.894, 0.910, 1.0), Color(0.933, 0.761, 0.369, 1.0)],
			"OUTER_COAT": [Color(0.980, 0.831, 0.886, 1.0), Color(1.0, 0.961, 0.973, 1.0), Color(0.933, 0.761, 0.369, 1.0)],
			"BOTTOM": [Color(0.545, 0.102, 0.220, 1.0), Color(1.0, 0.969, 0.949, 1.0), Color(0.898, 0.722, 0.357, 1.0)],
			"LEGWEAR": [Color(1.0, 0.961, 0.957, 1.0), Color(0.969, 0.839, 0.878, 1.0), Color(0.898, 0.722, 0.357, 1.0)],
			"GLOVES": [Color(1.0, 0.961, 0.957, 1.0), Color(0.980, 0.863, 0.902, 1.0), Color(0.898, 0.722, 0.357, 1.0)],
			"SHOES": [Color(0.651, 0.133, 0.275, 1.0), Color(0.980, 0.831, 0.886, 1.0), Color(0.933, 0.761, 0.369, 1.0)],
			"CROWN": [Color(0.933, 0.761, 0.369, 1.0), Color(1.0, 0.973, 0.941, 1.0), Color(0.769, 0.141, 0.298, 1.0)],
			"EARRINGS": [Color(1.0, 0.973, 0.949, 1.0), Color(0.973, 0.863, 0.902, 1.0), Color(0.933, 0.761, 0.369, 1.0)],
		},
	},
]

const SINGLE_CHANNEL_DYE_SWATCHES: Array[Dictionary] = [
	{"name": "Royal Crimson", "color": Color(0.545, 0.102, 0.220, 1.0)},
	{"name": "Rose Blush", "color": Color(0.957, 0.635, 0.737, 1.0)},
	{"name": "Ivory Silk", "color": Color(1.0, 0.965, 0.941, 1.0)},
	{"name": "Midnight Navy", "color": Color(0.102, 0.141, 0.337, 1.0)},
	{"name": "Emerald Velvet", "color": Color(0.078, 0.400, 0.282, 1.0)},
	{"name": "Royal Amethyst", "color": Color(0.357, 0.173, 0.525, 1.0)},
	{"name": "Obsidian Black", "color": Color(0.102, 0.094, 0.133, 1.0)},
	{"name": "Sovereign Gold", "color": Color(0.902, 0.722, 0.298, 1.0)},
	{"name": "Sterling Silver", "color": Color(0.804, 0.839, 0.894, 1.0)},
	{"name": "Saddle Leather", "color": Color(0.420, 0.240, 0.140, 1.0)},
]

const SKIN_SWATCHES: Array[Dictionary] = [
	{"name": "Porcelain", "color": Color(1.0, 0.96, 0.94, 1.0)},
	{"name": "Fair Ivory", "color": Color(0.99, 0.92, 0.88, 1.0)},
	{"name": "Warm Ivory", "color": Color(0.97, 0.89, 0.82, 1.0)},
	{"name": "Rosy Peach", "color": Color(0.98, 0.85, 0.78, 1.0)},
	{"name": "Warm Cream", "color": Color(0.95, 0.82, 0.70, 1.0)},
	{"name": "Sunlit Honey", "color": Color(0.90, 0.73, 0.58, 1.0)},
	{"name": "Warm Tan", "color": Color(0.84, 0.65, 0.49, 1.0)},
	{"name": "Olive Bronze", "color": Color(0.79, 0.60, 0.44, 1.0)},
	{"name": "Golden Amber", "color": Color(0.76, 0.53, 0.38, 1.0)},
	{"name": "Caramel", "color": Color(0.70, 0.48, 0.34, 1.0)},
	{"name": "Rich Umber", "color": Color(0.66, 0.42, 0.28, 1.0)},
	{"name": "Velvet Ebony", "color": Color(0.46, 0.29, 0.23, 1.0)},
]

const EYE_SWATCHES: Array[Dictionary] = [
	{"name": "Royal Brown", "top": Color(0.28, 0.14, 0.09, 1.0), "bot": Color(0.84, 0.56, 0.26, 1.0)},
	{"name": "Sapphire", "top": Color(0.08, 0.22, 0.62, 1.0), "bot": Color(0.36, 0.78, 0.98, 1.0)},
	{"name": "Emerald", "top": Color(0.06, 0.38, 0.22, 1.0), "bot": Color(0.38, 0.92, 0.58, 1.0)},
	{"name": "Golden Amber", "top": Color(0.56, 0.28, 0.04, 1.0), "bot": Color(0.99, 0.84, 0.24, 1.0)},
	{"name": "Amethyst", "top": Color(0.30, 0.12, 0.58, 1.0), "bot": Color(0.76, 0.54, 0.98, 1.0)},
	{"name": "Rose Quartz", "top": Color(0.68, 0.16, 0.40, 1.0), "bot": Color(1.0, 0.66, 0.82, 1.0)},
	{"name": "Ruby Crimson", "top": Color(0.56, 0.08, 0.16, 1.0), "bot": Color(0.98, 0.42, 0.46, 1.0)},
	{"name": "Aqua Teal", "top": Color(0.05, 0.36, 0.44, 1.0), "bot": Color(0.42, 0.95, 0.92, 1.0)},
	{"name": "Silver Mist", "top": Color(0.28, 0.32, 0.42, 1.0), "bot": Color(0.78, 0.84, 0.94, 1.0)},
	{"name": "Obsidian", "top": Color(0.10, 0.10, 0.14, 1.0), "bot": Color(0.42, 0.40, 0.52, 1.0)},
]

const HAIR_SWATCHES: Array[Dictionary] = [
	{"name": "Chestnut", "root": Color(0.45, 0.25, 0.14, 1.0), "tip": Color(0.86, 0.62, 0.34, 1.0)},
	{"name": "Royal Blonde", "root": Color(0.86, 0.64, 0.22, 1.0), "tip": Color(1.0, 0.92, 0.58, 1.0)},
	{"name": "Raven Black", "root": Color(0.12, 0.11, 0.19, 1.0), "tip": Color(0.30, 0.32, 0.50, 1.0)},
	{"name": "Moon Silver", "root": Color(0.64, 0.68, 0.78, 1.0), "tip": Color(0.96, 0.97, 1.0, 1.0)},
	{"name": "Copper Flame", "root": Color(0.66, 0.24, 0.10, 1.0), "tip": Color(0.98, 0.58, 0.24, 1.0)},
	{"name": "Sakura Pink", "root": Color(0.84, 0.40, 0.58, 1.0), "tip": Color(1.0, 0.80, 0.88, 1.0)},
	{"name": "Lavender", "root": Color(0.50, 0.36, 0.78, 1.0), "tip": Color(0.84, 0.74, 0.98, 1.0)},
	{"name": "Mint Breeze", "root": Color(0.20, 0.64, 0.52, 1.0), "tip": Color(0.68, 0.96, 0.86, 1.0)},
	{"name": "Sky Azure", "root": Color(0.22, 0.50, 0.86, 1.0), "tip": Color(0.68, 0.88, 1.0, 1.0)},
	{"name": "Royal Indigo", "root": Color(0.16, 0.18, 0.48, 1.0), "tip": Color(0.46, 0.52, 0.88, 1.0)},
	{"name": "Crimson Rose", "root": Color(0.58, 0.10, 0.20, 1.0), "tip": Color(0.94, 0.36, 0.44, 1.0)},
	{"name": "Espresso", "root": Color(0.22, 0.13, 0.09, 1.0), "tip": Color(0.48, 0.30, 0.20, 1.0)},
]

const EYESHADOW_SWATCHES: Array[Color] = [
	Color(0.76, 0.44, 0.58, 1.0), Color(0.46, 0.26, 0.68, 1.0), Color(0.24, 0.44, 0.76, 1.0),
	Color(0.20, 0.56, 0.48, 1.0), Color(0.82, 0.58, 0.28, 1.0), Color(0.72, 0.20, 0.30, 1.0),
]

const BLUSH_SWATCHES: Array[Color] = [
	Color(0.95, 0.48, 0.52, 1.0), Color(0.98, 0.58, 0.48, 1.0), Color(0.88, 0.36, 0.58, 1.0),
	Color(0.82, 0.24, 0.32, 1.0), Color(0.94, 0.62, 0.72, 1.0), Color(0.74, 0.44, 0.42, 1.0),
]

const LIP_SWATCHES: Array[Color] = [
	Color(0.91, 0.52, 0.58, 1.0), Color(0.86, 0.22, 0.34, 1.0), Color(0.96, 0.58, 0.48, 1.0),
	Color(0.72, 0.24, 0.48, 1.0), Color(0.56, 0.14, 0.24, 1.0), Color(0.84, 0.56, 0.54, 1.0),
]

const FRECKLE_SWATCHES: Array[Color] = [
	Color(0.88, 0.64, 0.44, 1.0), Color(0.86, 0.56, 0.42, 1.0), Color(0.85, 0.52, 0.46, 1.0),
	Color(0.90, 0.68, 0.48, 1.0), Color(0.76, 0.49, 0.35, 1.0),
]

const HAIR_ARCHETYPES: Array[Dictionary] = [
	{"key": "straight", "label": "Sleek Hime"},
	{"key": "wavy", "label": "Cascading Wavy"},
	{"key": "ringlets", "label": "Royal Ringlets"},
	{"key": "afro_puffs", "label": "Afro Puffs"},
	{"key": "twin_tails", "label": "Twin-Tails"},
	{"key": "royal_braids", "label": "Royal Braids"},
	{"key": "buzz_cut", "label": "Velvet Buzz"},
	{"key": "side_undercut", "label": "Side Undercut"},
	{"key": "valkyrie_crest", "label": "Mohawk Crest"},
	{"key": "wild_spikes", "label": "Shonen Spikes"},
	{"key": "wolf_shag", "label": "Wolf-Cut Shag"},
	{"key": "high_plume_tail", "label": "Samurai Plume"},
	{"key": "odango_undercut", "label": "Odango Undercut"},
	{"key": "clean_shaved", "label": "Clean Shaved"},
]

const LASH_STYLE_LABELS: PackedStringArray = ["Feathered Fan", "Idol Spikes", "Cat-Wing"]

const BODY_PRESETS: Array[Dictionary] = [
	{"label": "Balanced", "h": 1.63, "s": 0.0, "m": 0.0, "f": 0.0},
	{"label": "Short Petite", "h": 1.48, "s": -0.8, "m": 0.0, "f": 0.0},
	{"label": "Royal Curvy", "h": 1.62, "s": 0.15, "m": 0.0, "f": 0.92},
	{"label": "Valkyrie", "h": 1.72, "s": 0.35, "m": 0.92, "f": 0.0},
	{"label": "Tall Slender", "h": 1.78, "s": -1.0, "m": 0.0, "f": 0.0},
	{"label": "Short Stocky", "h": 1.48, "s": 1.0, "m": 0.35, "f": 0.25},
]

const JAW_PRESETS: Array[Dictionary] = [
	{"id": &"pointy", "label": "Pointy"},
	{"id": &"heart", "label": "Heart"},
	{"id": &"round", "label": "Round"},
	{"id": &"square", "label": "Square"},
	{"id": &"oval", "label": "Oval"},
]

const NOSE_STYLES: Array[Dictionary] = [
	{"idx": 0, "label": "Shojo Dot", "petite": 0.55, "bridge": -0.30, "upturned": 0.15, "aquiline": 0.0, "width": -0.30},
	{"idx": 1, "label": "Classic Wedge", "petite": 0.0, "bridge": 0.10, "upturned": 0.0, "aquiline": 0.0, "width": 0.0},
	{"idx": 2, "label": "Pixie Upturned", "petite": 0.25, "bridge": -0.10, "upturned": 0.78, "aquiline": 0.0, "width": -0.15},
	{"idx": 3, "label": "Noble Bridge", "petite": -0.25, "bridge": 0.85, "upturned": 0.0, "aquiline": 0.0, "width": -0.20},
	{"idx": 4, "label": "Valkyrie Regal", "petite": -0.35, "bridge": 0.55, "upturned": -0.20, "aquiline": 0.85, "width": 0.10},
	{"idx": 5, "label": "Soft Natural", "petite": 0.10, "bridge": 0.15, "upturned": 0.10, "aquiline": 0.0, "width": 0.45},
]

const MOUTH_STYLES: Array[Dictionary] = [
	{"idx": 0, "label": "Classic Line", "smile": 0.0, "cat": 0.0, "smirk": 0.0, "down": 0.0, "full": 0.15, "w": 0.0},
	{"idx": 1, "label": "Sweet Smile", "smile": 0.72, "cat": 0.0, "smirk": 0.0, "down": 0.0, "full": 0.20, "w": 0.15},
	{"idx": 2, "label": "Cat :3", "smile": 0.20, "cat": 0.90, "smirk": 0.0, "down": 0.0, "full": 0.10, "w": 0.10},
	{"idx": 3, "label": "Rosebud", "smile": 0.10, "cat": 0.0, "smirk": 0.0, "down": 0.0, "full": 0.45, "w": -0.35},
	{"idx": 4, "label": "Rival Smirk", "smile": 0.10, "cat": 0.0, "smirk": 0.88, "down": 0.0, "full": 0.18, "w": 0.12},
	{"idx": 5, "label": "Soft Pout", "smile": 0.0, "cat": 0.0, "smirk": 0.0, "down": 0.82, "full": 0.42, "w": -0.15},
	{"idx": 6, "label": "Cute Fang", "smile": 0.65, "cat": 0.15, "smirk": 0.0, "down": 0.0, "full": 0.22, "w": 0.18},
	{"idx": 7, "label": "Glossy Plump", "smile": 0.15, "cat": 0.0, "smirk": 0.0, "down": 0.0, "full": 0.88, "w": 0.10},
]

const EYE_STYLE_PRESETS: Array[Dictionary] = [
	{"idx": 0, "label": "Classic Royal", "size": 0.15, "up": 0.0, "down": 0.0, "half": 0.0, "jitome": 0.0, "kitsune": 0.0, "iris": 0.0, "lash": 0.35},
	{"idx": 1, "label": "Shoujo Doe", "size": 0.85, "up": 0.0, "down": 0.15, "half": 0.0, "jitome": 0.0, "kitsune": 0.0, "iris": 0.35, "lash": 0.65},
	{"idx": 2, "label": "Tsurime", "size": 0.10, "up": 0.88, "down": 0.0, "half": 0.15, "jitome": 0.0, "kitsune": 0.25, "iris": -0.10, "lash": 0.55},
	{"idx": 3, "label": "Tareme", "size": 0.35, "up": 0.0, "down": 0.88, "half": 0.10, "jitome": 0.0, "kitsune": 0.0, "iris": 0.15, "lash": 0.45},
	{"idx": 4, "label": "Cool Jitome", "size": -0.10, "up": 0.10, "down": 0.0, "half": 0.45, "jitome": 0.92, "kitsune": 0.0, "iris": -0.15, "lash": 0.40},
	{"idx": 5, "label": "Fox Kitsune", "size": -0.15, "up": 0.65, "down": 0.0, "half": 0.25, "jitome": 0.20, "kitsune": 0.92, "iris": -0.10, "lash": 0.60},
	{"idx": 6, "label": "Gyaru Lash", "size": 0.65, "up": 0.20, "down": 0.25, "half": 0.0, "jitome": 0.0, "kitsune": 0.0, "iris": 0.28, "lash": 0.95},
	{"idx": 7, "label": "Sanpaku", "size": 0.25, "up": 0.45, "down": 0.0, "half": 0.10, "jitome": 0.15, "kitsune": 0.20, "iris": -0.58, "lash": 0.50},
]

const IRIS_STYLE_LABELS: PackedStringArray = [
	"Classic Royal", "Starry Sparkle", "Cat-Slit", "Soft Blossom", "Mystic Rings", "Retro Cel"
]
const BROW_STYLE_LABELS: PackedStringArray = ["Classic Arch", "Thick Cute", "High Arch", "Straight"]
const BLUSH_STYLE_LABELS: PackedStringArray = ["Cheek Apples", "Igari Nose", "Cheek Sculpt", "Anime Slash"]
const FRECKLE_PATTERN_LABELS: PackedStringArray = ["None", "Light Bridge", "Medium Cheek", "Sun-Kissed"]
const MOLE_LABELS: PackedStringArray = ["None", "Under L Eye", "Under R Eye", "Lower Lip", "Cheekbone", "Dual Royal"]

const UNDER_TOP_STYLES: Array[Dictionary] = [
	{"idx": -1, "label": "None"},
	{"idx": 0, "label": "Ribbed Cami"}, {"idx": 1, "label": "Racerback"},
	{"idx": 2, "label": "Corset Tank"}, {"idx": 3, "label": "Empire Slip"},
	{"idx": 4, "label": "Lace Bralette"}, {"idx": 5, "label": "Cross-Strap"},
	{"idx": 6, "label": "Bandeau Wrap"}, {"idx": 7, "label": "Halter Bustier"},
	{"idx": 8, "label": "String Bikini"},
]

const UNDER_BOTTOM_STYLES: Array[Dictionary] = [
	{"idx": -1, "label": "None"},
	{"idx": 0, "label": "Boyshorts"}, {"idx": 1, "label": "Lace Bloomers"},
	{"idx": 2, "label": "Bike Shorts"}, {"idx": 3, "label": "Dolphin Shorts"},
	{"idx": 4, "label": "Royal Bikini"}, {"idx": 5, "label": "Lace Hipster"},
	{"idx": 6, "label": "Side-Tie"}, {"idx": 7, "label": "Culotte"},
	{"idx": 8, "label": "String Bikini"},
]

const UNDER_COLOR_PRESETS: Array[Dictionary] = [
	{"name": "Ivory Rose", "prim": Color(0.97, 0.94, 0.92, 1.0), "trim": Color(0.88, 0.62, 0.72, 1.0)},
	{"name": "Sakura Silk", "prim": Color(0.98, 0.80, 0.86, 1.0), "trim": Color(0.86, 0.36, 0.54, 1.0)},
	{"name": "Royal Crimson", "prim": Color(0.76, 0.14, 0.28, 1.0), "trim": Color(0.94, 0.78, 0.36, 1.0)},
	{"name": "Midnight Lace", "prim": Color(0.14, 0.12, 0.18, 1.0), "trim": Color(0.76, 0.28, 0.44, 1.0)},
	{"name": "Sky Ribbon", "prim": Color(0.74, 0.88, 0.98, 1.0), "trim": Color(0.28, 0.52, 0.86, 1.0)},
	{"name": "Lavender", "prim": Color(0.84, 0.76, 0.96, 1.0), "trim": Color(0.52, 0.34, 0.78, 1.0)},
	{"name": "Emerald", "prim": Color(0.14, 0.48, 0.36, 1.0), "trim": Color(0.92, 0.78, 0.38, 1.0)},
	{"name": "Champagne", "prim": Color(0.95, 0.86, 0.68, 1.0), "trim": Color(0.78, 0.54, 0.20, 1.0)},
]

@onready var _world_env: WorldEnvironment = %WorldEnvironment
@onready var _key_light: DirectionalLight3D = %KeyLight
@onready var _camera: Camera3D = %Camera3D
@onready var _stage_anchor: Node3D = %PrincessStageAnchor
@onready var _root_control: Control = %RootControl

var princess: PrincessCharacter = null
var profile: PrincessProfile = null

var _font_serif: Font = null
var _font_sans: Font = null
var _art_cache: Dictionary = {}

# V2 Unified Hierarchy State: Royal Persona -> Persona (0) | Wardrobe (1) | Armory (2)
var _main_mode: int = 0
var _persona_sec: int = 0 # 0 = Body & Skin, 1 = Face, 2 = Eyes, 3 = Hair & Makeup
var _persona_sub: int = 0
var _paperdoll_idx: int = 0 # 0..13 into PAPERDOLL_SLOTS
var _under_sub: int = 0 # 0 = Upper Tops (8), 1 = Lower Shorts (8)
var _wardrobe_tier_filter: String = "" # "" = All, or base|bronze|silver|gold|platinum

# Synchronized legacy index for Cholesky 3D Landmark Sculpting & select_tab() compatibility
var _active_cat: int = 0
var _active_sub: int = 0
var _active_wardrobe_color_channel: int = 0
var _active_cam_preset: String = "full"
var _ui_hidden: bool = false
var _ui_ready: bool = false

# 20-Step Undo History & Unsaved Dirty Guard
var _undo_stack: Array[Dictionary] = []
var _is_dirty: bool = false
var _pending_leave_scene: String = ""
var _unsaved_modal: Control = null

# Top-Left Unified Nav + Left Frosted-Glass Panel
var _top_nav_bar: Control = null
var _wizard_bar: CreationWizardBar = null
var _left_card: PanelContainer = null
var _mode_tab_btns: Array[Button] = []
var _persona_nav_wrap: VBoxContainer = null
var _persona_sec_btns: Array[Button] = []
var _persona_sub_row: HBoxContainer = null
var _persona_sub_btns: Array[Button] = []
var _content_scroll: ScrollContainer = null
var _content_vb: VBoxContainer = null
var _wardrobe_Host: VBoxContainer = null

# Footer Controls & Popovers
var _undo_btn: Button = null
var _rand_btn: Button = null
var _reset_btn: Button = null
var _save_btn: Button = null
var _rand_popover: PanelContainer = null
var _reset_popover: PanelContainer = null
var _mood_popover: PanelContainer = null

# Quiet 1-Row Top-Right Stage Bar & Unified 3-Tab Studio Drawer
var _stage_bar_panel: PanelContainer = null
var _cam_preset_btns: Dictionary = {}
var _pose_button: Button = null
var _mood_dropdown_btn: Button = null
var _studio_toggle_btn: Button = null
var _fps_pill: PanelContainer = null
var _fps_label: Label = null
var _show_fps_badge: bool = false
var _nameplate_panel: PanelContainer = null
var _name_edit: LineEdit = null
var _last_valid_princess_name: String = "Princess Aurelia"
var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_timer: float = 0.0
var _unhide_btn: Button = null

# Unified Right-Side Studio Drawer (0 = Lighting, 1 = Wind & Cloth, 2 = Graphics)
var _studio_drawer: PanelContainer = null
var _studio_tab: int = 0
var _studio_tab_btns: Array[Button] = []
var _studio_lighting_box: VBoxContainer = null
var _studio_wind_cloth_box: VBoxContainer = null
var _studio_graphics_box: VBoxContainer = null
var _studio_settings_panel: RoyalSettingsPanel = null
var _gfx_quality_btns: Array[Button] = []
var _gfx_shadows_cb: CheckBox = null
var _gfx_fps_cb: CheckBox = null

# Wind & Cloth / Hair Physics State
var _wind_strength_sl: HSlider = null
var _wind_horiz_sl: HSlider = null
var _wind_vert_sl: HSlider = null
var _wind_strength_lbl: Label = null
var _wind_horiz_lbl: Label = null
var _wind_vert_lbl: Label = null
var _wind_strength_val: float = 0.0
var _wind_horiz_val: float = 0.0
var _wind_vert_val: float = 0.0
var _physics_lab_tab: int = 0 # 0 = Cloth (6 Fabrics), 1 = Hair (5 Classes)
var _physics_lab_tab_btns: Array[Button] = []
var _cloth_lab_content: VBoxContainer = null
var _hair_lab_content: VBoxContainer = null
var _cloth_lab_class_idx: int = 1
var _cloth_lab_class_btns: Array[Button] = []
var _cloth_lab_preset_btns: Dictionary = {}
var _cloth_lab_preset_desc_lbl: Label = null
var _cloth_lab_scope_all: bool = true
var _cloth_lab_scope_btns: Array[Button] = []
var _cloth_lab_equipped_btns: Array[Button] = []
var _cloth_lab_wind_btns: Array[Button] = []
var _cloth_lab_adv_grid: GridContainer = null
var _cloth_lab_adv_btn: Button = null
var _cloth_lab_sliders: Dictionary = {}
var _cloth_lab_slider_lbls: Dictionary = {}
var _cloth_lab_debug_cb: CheckBox = null
var _hair_lab_class_idx: int = 0
var _hair_lab_class_btns: Array[Button] = []
var _hair_lab_sliders: Dictionary = {}
var _hair_lab_slider_lbls: Dictionary = {}

# Atmosphere & Cinematography State (1:1 Parity with Royal Stables)
var _atmo_preset_btns: Dictionary = {}
var _quick_mood_btns: Dictionary = {}
var _atmo_sliders: Dictionary = {}
var _atmo_slider_lbls: Dictionary = {}
var _stage_backdrop: RoyalStageBackdrop = null
var _atmo_is_twilight: bool = false
var _atmo_hemi_sky: Color = Color(0.82, 0.90, 1.0, 1.0)
var _atmo_hemi_ground: Color = Color(0.42, 0.36, 0.62, 1.0)
var _atmo_preset_id: String = "royal_rose_garden"
var _atmo_sun_yaw: float = 28.0
var _atmo_sun_pitch: float = 22.0
var _atmo_rim: float = 0.25
var _atmo_shade: float = 1.0
var _atmo_bloom: float = 0.15
var _atmo_dapple: float = 0.0
var _atmo_sun_color: Color = Color(1.0, 0.97, 0.93, 1.0)
var _atmo_shadow_color: Color = Color(0.90, 0.74, 0.70, 1.0)
var _atmo_rim_color: Color = Color(1.0, 0.93, 0.82, 1.0)
var _atmo_ambient_color: Color = Color(0.98, 0.92, 0.90, 1.0)
var _atmo_ambient_energy: float = 0.13
var _atmo_key_energy: float = 0.86
var _atmo_wall_color: Color = Color(0.19, 0.11, 0.20, 1.0)
var _atmo_sun_dots_row: HBoxContainer = null
var _atmo_shade_dots_row: HBoxContainer = null

# Active Dynamic Controls Registry
var _sliders: Dictionary = {}
var _slider_labels: Dictionary = {}
var _pickers: Dictionary = {}
var _hold_content_rebuild: bool = false
var _picker_core_styles: Dictionary = {}
var _card_overlays: Dictionary = {}
var _lash_style_btns: Array[Button] = []
var _match_brow_check: CheckBox = null
var _match_under_check: CheckBox = null

# Free Dolly / Orbit / Pan / Live-AABB Camera State
var _is_orbiting: bool = false
var _is_panning: bool = false
var _manual_orbited: bool = false
var _manual_panned: bool = false
var _turntable_yaw_deg: float = 180.0
var _turntable_yaw_target: float = 180.0
var _cam_pitch_deg: float = 2.0
var _cam_pitch_target: float = 2.0
var _cam_dist: float = 3.65
var _cam_dist_target: float = 3.65
var _focus_y: float = 0.88
var _focus_y_target: float = 0.88
var _h_offset_target: float = -0.30
var _smoothed_fps: float = 60.0
var _suppress_callbacks: bool = false

# 3D Direct Landmark Sculpting & Orthogonal Body Handle State
var _sculpt_3d_enabled: bool = true
var _sculpt_basis_ready: bool = false
var _sculpt_landmarks: Array[Dictionary] = []
var _sculpt_id_to_idx: Dictionary = {}
var _sculpt_pinned_ids: Dictionary = {}
var _sculpt_hovered_id: String = ""
var _sculpt_dragging_id: String = ""
var _sculpt_last_readout: String = ""
var _sculpt_stage_sep: ColorRect = null
var _sculpt_toggle_btn: Button = null
var _sculpt_pin_count_lbl: Label = null
var _sculpt_clear_pins_btn: Button = null
var _sculpt_overlay_canvas: Control = null
var _tailor_pins_card: PanelContainer = null
var _tailor_key_lbls: Dictionary = {}
var _tailor_val_lbls: Dictionary = {}

var _mannequin_peek_active: bool = false
var _base_show_outer_clothes: bool = false
var _mannequin_peek_btn: Button = null
var _stage_peek_btn: Button = null
var _focused_body_param: String = ""
var _body_readout_rows: Dictionary = {}
var _body_drag_anchor_px: Vector2 = Vector2.ZERO
var _body_drag_start_val: float = 0.0
var _body_drag_screen_axis: Vector2 = Vector2.RIGHT
var _body_drag_param_key: String = ""
var _stadiometer_x: float = -9999.0
var _stadiometer_center_x: float = 960.0
var _stadiometer_y_foot: float = 0.0
var _stadiometer_y_crown: float = 0.0
var _stadiometer_y_hips: float = 0.0
var _stadiometer_visible: bool = false
var _tone_pad_canvas: Control = null
var _tone_pad_dragging: bool = false
var _tone_pad_readout_lbl: Label = null
var _tone_pad_reset_btn: Button = null

# Option C — Floating "Style Your <Piece>" Paintbox & Live Boutique Card Baker State
var _restyle_paintbox: PanelContainer = null
var _restyle_paintbox_vb: VBoxContainer = null
var _restyle_paintbox_title_lbl: Label = null
var _restyle_paintbox_sub_lbl: Label = null
var _restyle_paintbox_default_btn: Button = null
var _restyle_paintbox_remix_btn: Button = null
var _restyle_paintbox_open: bool = true
var _card_baker: BoutiqueCardBaker = null
var _card_bake_busy: bool = false
var _card_bake_queued_gd: GarmentData = null
var _live_card_cache: Dictionary = {}
var _wardrobe_card_tex_rects: Dictionary = {}
var _paperdoll_tile_tex_rects: Dictionary = {}


func _ready() -> void:
	var loader: RoyalLoadingScreen = RoyalLoadingScreen.get_active(get_tree())
	if loader != null:
		loader.begin_scene_build(self)
		loader.set_stage("Preparing studio lighting...", 0.25, 0.35)
	_load_fonts()
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and gm.has_method("apply_anime_environment"):
		gm.call("apply_anime_environment", _world_env)
	else:
		var env: Environment = Environment.new()
		env.tonemap_mode = Environment.TONE_MAPPER_AGX
		_world_env.environment = env
	if _world_env.environment != null:
		_world_env.environment.background_mode = Environment.BG_COLOR
		_world_env.environment.background_color = Color(0.15, 0.09, 0.17, 1.0)
		_world_env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_world_env.environment.ambient_light_color = Color(0.98, 0.92, 0.90, 1.0)
		_world_env.environment.ambient_light_energy = 0.13
		_world_env.environment.tonemap_exposure = 0.95
	if _key_light != null:
		_key_light.rotation_degrees = Vector3(-22.0, 32.0, 0.0)
		_key_light.light_energy = 0.86
		_key_light.light_color = Color(1.0, 0.97, 0.93, 1.0)
		_key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_key_light.shadow_bias = 0.04
		_key_light.shadow_normal_bias = 1.4
		_key_light.shadow_blur = 1.2

	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("load_profile"):
		profile = sm.call("load_profile") as PrincessProfile
	else:
		profile = PrincessProfile.new()
	if profile != null and not profile.princess_name.strip_edges().is_empty():
		_last_valid_princess_name = profile.princess_name.strip_edges().left(CharacterRoster.MAX_NAME_LENGTH)

	if loader != null:
		loader.set_stage("Summoning Royal Princess...", 0.35, 0.55)
		if loader.should_yield():
			await loader.yield_frame()
	_spawn_princess()
	if loader != null:
		loader.set_stage("Setting atmosphere stage...", 0.55, 0.65)
		if loader.should_yield():
			await loader.yield_frame()
	_setup_atmosphere_stage()
	if loader != null:
		loader.set_stage("Building atelier interface...", 0.65, 0.78)
		if loader.should_yield():
			await loader.yield_frame()
	_build_shell_ui()
	if loader != null:
		loader.set_stage("Applying wardrobe & persona...", 0.78, 0.90)
		if loader.should_yield():
			await loader.yield_frame()
	_apply_profile_to_princess(true)
	if loader != null:
		loader.set_stage("Framing studio camera...", 0.90, 0.96)
		if loader.should_yield():
			await loader.yield_frame()

	var initial_atmo: String = "royal_rose_garden"
	if sm != null:
		var active_id: String = str(sm.get("active_atmosphere_id")).strip_edges()
		if not active_id.is_empty():
			initial_atmo = active_id
	elif profile != null and not profile.preferred_atmosphere_id.is_empty():
		initial_atmo = profile.preferred_atmosphere_id
	apply_atmosphere_preset(initial_atmo)

	var initial_mode: int = 0
	var req_creator_mode: int = CastleNav.consume_creator_mode()
	if _wizard_bar != null:
		initial_mode = 0 if _wizard_bar.get_step() == 2 else 1
	elif req_creator_mode >= 0:
		initial_mode = req_creator_mode
	select_main_mode(initial_mode)
	snap_camera_immediate()
	_undo_stack.clear()
	_mark_dirty(false)
	_ui_ready = true
	if loader != null:
		loader.finish_scene_build()
	if OS.get_cmdline_user_args().has("--quit"):
		call_deferred("_on_quit_cli")


func _on_quit_cli() -> void:
	get_tree().quit(0)


func _load_fonts() -> void:
	if ResourceLoader.exists(FONT_SERIF_PATH):
		_font_serif = ResourceLoader.load(FONT_SERIF_PATH) as Font
	if ResourceLoader.exists(FONT_SANS_PATH):
		_font_sans = ResourceLoader.load(FONT_SANS_PATH) as Font


func _art(fname: String) -> Texture2D:
	if _art_cache.has(fname):
		return _art_cache[fname] as Texture2D
	var path: String = UI_ART_DIR.path_join(fname)
	var tex: Texture2D = ResourceLoader.load(path) as Texture2D if ResourceLoader.exists(path) else null
	if tex != null:
		_art_cache[fname] = tex
	return tex


func _card_tex(fname: String) -> Texture2D:
	var key: String = "card:" + fname
	if _art_cache.has(key):
		return _art_cache[key] as Texture2D
	var path: String = UI_CARDS_DIR.path_join(fname)
	var tex: Texture2D = ResourceLoader.load(path) as Texture2D if ResourceLoader.exists(path) else null
	if tex != null:
		_art_cache[key] = tex
	return tex


func _icon_tex(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _art_cache.has(path):
		return _art_cache[path] as Texture2D
	var tex: Texture2D = ResourceLoader.load(path) as Texture2D if (path.begins_with("res://") and ResourceLoader.exists(path)) else null
	if tex != null:
		_art_cache[path] = tex
	return tex


func _slot_silhouette_tex(slot_key: String) -> Texture2D:
	var fname: String = String(SLOT_SILHOUETTE_FILENAMES.get(slot_key, ""))
	if fname.is_empty():
		return null
	return _icon_tex(UI_SLOTS_DIR.path_join(fname))


func _compute_garment_style_sig(gd: GarmentData) -> String:
	if gd == null or profile == null:
		return "DEFAULT"
	var pal: PackedColorArray = profile.get_item_palette(gd.id, gd.default_palette)
	var def_p: PackedColorArray = gd.default_palette
	var eff_fab: int = profile.resolve_effective_fabric(gd.id, gd)
	var eff_pat: int = profile.resolve_effective_pattern(gd.id, gd)
	var st: Dictionary = profile.get_item_style(gd.id)
	var sc_idx: int = clampi(int(st.get("scale", 1)), 0, 2)
	var spk: bool = profile.resolve_item_sparkle(gd.id)
	var is_jewel: bool = GarmentData.is_jewelry_slot(gd.slot)
	var def_jm: Vector3i = PrincessProfile.resolve_default_jewel_mats(gd)
	var eff_jm: Vector3i = profile.resolve_effective_jewel_mats(gd.id, gd) if is_jewel else def_jm
	var jm_is_def: bool = (not is_jewel) or (eff_jm == def_jm)
	var pal_is_def: bool = (
		pal.size() >= 3
		and def_p.size() >= 3
		and _colors_close(pal[0], def_p[0])
		and _colors_close(pal[1], def_p[1])
		and _colors_close(pal[2], def_p[2])
	)
	if pal_is_def and eff_fab == int(gd.fabric_class) and eff_pat == gd.pattern_id and sc_idx == 1 and (not spk) and jm_is_def:
		return "DEFAULT"
	var c0_s: String = pal[0].to_html(false) if pal.size() > 0 else "ffffff"
	var c1_s: String = pal[1].to_html(false) if pal.size() > 1 else "ffffff"
	var c2_s: String = pal[2].to_html(false) if pal.size() > 2 else "ffffff"
	return "%s_%s_%s|%d|%d|%d|%d|%d_%d_%d" % [c0_s, c1_s, c2_s, eff_fab, eff_pat, sc_idx, 1 if spk else 0, eff_jm.x, eff_jm.y, eff_jm.z]


func _resolve_garment_card_tex(gd: GarmentData) -> Texture2D:
	if gd == null:
		return null
	var sig: String = _compute_garment_style_sig(gd)
	if sig == "DEFAULT":
		_live_card_cache.erase(gd.id)
		return _icon_tex(gd.icon_path)
	if _live_card_cache.has(gd.id):
		var entry: Dictionary = _live_card_cache[gd.id] as Dictionary
		if String(entry.get("sig", "")) == sig:
			return entry["tex"] as Texture2D
	_request_live_card_bake(gd)
	if _live_card_cache.has(gd.id):
		return (_live_card_cache[gd.id] as Dictionary)["tex"] as Texture2D
	return _icon_tex(gd.icon_path)


func _apply_updated_card_tex_to_ui(gd: GarmentData, tex: Texture2D) -> void:
	if gd == null or tex == null:
		return
	if _wardrobe_card_tex_rects.has(gd.id):
		var tr_c: TextureRect = _wardrobe_card_tex_rects[gd.id] as TextureRect
		if is_instance_valid(tr_c):
			tr_c.texture = tex
	var skey: String = GarmentData.slot_to_key(gd.slot)
	var tile_key: String = "DRESS" if gd.one_piece else skey
	if profile != null and profile.get_equipped_item(skey) == gd.id and _paperdoll_tile_tex_rects.has(tile_key):
		var tr_s: TextureRect = _paperdoll_tile_tex_rects[tile_key] as TextureRect
		if is_instance_valid(tr_s):
			tr_s.texture = tex
			tr_s.modulate = Color.WHITE


func _request_live_card_bake(gd: GarmentData) -> void:
	if gd == null or DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	if _card_bake_busy:
		_card_bake_queued_gd = gd
		return
	_run_live_card_bake_loop(gd)


func _run_live_card_bake_loop(initial_gd: GarmentData) -> void:
	_card_bake_busy = true
	var next_gd: GarmentData = initial_gd
	while next_gd != null and is_inside_tree():
		var cur_gd: GarmentData = next_gd
		_card_bake_queued_gd = null
		var sig: String = _compute_garment_style_sig(cur_gd)
		if sig == "DEFAULT":
			_live_card_cache.erase(cur_gd.id)
			_apply_updated_card_tex_to_ui(cur_gd, _icon_tex(cur_gd.icon_path))
		else:
			if _card_baker == null:
				_card_baker = BoutiqueCardBaker.new()
				_card_baker.name = "LiveBoutiqueCardBaker"
				add_child(_card_baker)
			var pal: PackedColorArray = profile.get_item_palette(cur_gd.id, cur_gd.default_palette)
			var st: Dictionary = profile.get_item_style(cur_gd.id)
			var jm_eff: Vector3i = profile.resolve_effective_jewel_mats(cur_gd.id, cur_gd)
			var st_ov: Dictionary = {
				"fabric": profile.resolve_effective_fabric(cur_gd.id, cur_gd),
				"pattern": profile.resolve_effective_pattern(cur_gd.id, cur_gd),
				"scale": clampi(int(st.get("scale", 1)), 0, 2),
				"sparkle": profile.resolve_item_sparkle(cur_gd.id),
				"jewel_mats": [jm_eff.x, jm_eff.y, jm_eff.z],
			}
			var img: Image = await _card_baker.render_garment_sticker_image(cur_gd, pal, st_ov)
			if not is_inside_tree():
				break
			if img != null and not img.is_empty():
				var itex: ImageTexture = ImageTexture.create_from_image(img)
				_live_card_cache[cur_gd.id] = {"sig": sig, "tex": itex}
				_apply_updated_card_tex_to_ui(cur_gd, itex)
		next_gd = _card_bake_queued_gd
	_card_bake_busy = false


static func _colors_close(a: Color, b: Color, eps: float = 0.032) -> bool:
	return absf(a.r - b.r) <= eps and absf(a.g - b.g) <= eps and absf(a.b - b.b) <= eps


func _process(delta: float) -> void:
	if not _ui_ready:
		return
	if delta > 0.0005:
		_smoothed_fps = lerpf(_smoothed_fps, clampf(1.0 / delta, 1.0, 240.0), 0.18)
	if _fps_label != null and _show_fps_badge:
		_fps_label.text = "%d FPS" % int(roundf(_smoothed_fps))

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_panel != null:
			if _toast_timer <= 0.0:
				_toast_panel.visible = false
				_toast_panel.modulate.a = 1.0
			elif _toast_timer < 0.40:
				_toast_panel.modulate.a = clampf(_toast_timer / 0.40, 0.0, 1.0)
			else:
				_toast_panel.modulate.a = 1.0

	if _camera != null:
		var t: float = minf(1.0, delta * 12.0)
		_cam_dist = lerpf(_cam_dist, _cam_dist_target, t)
		_focus_y = lerpf(_focus_y, _focus_y_target, t)
		_cam_pitch_deg = lerpf(_cam_pitch_deg, _cam_pitch_target, t)
		if not _is_orbiting:
			_turntable_yaw_deg = lerpf(_turntable_yaw_deg, _turntable_yaw_target, minf(1.0, delta * 8.0))
			if _stage_anchor != null:
				_stage_anchor.rotation_degrees.y = _turntable_yaw_deg
		_update_h_offset()
		_camera.h_offset = lerpf(_camera.h_offset, _h_offset_target, t)
		_apply_camera_transform()
	_update_sculpt_3d_overlay()


func _apply_camera_transform() -> void:
	if _camera == null:
		return
	var pitch_rad: float = deg_to_rad(_cam_pitch_deg)
	var horiz: float = _cam_dist * cos(pitch_rad)
	var vert: float = _cam_dist * sin(pitch_rad)
	_camera.look_at_from_position(Vector3(0.0, _focus_y + vert, horiz), Vector3(0.0, _focus_y, 0.0), Vector3.UP)
	if _stage_backdrop != null:
		var face_excl: Vector4 = princess.get_face_crease_exclusion_sphere() if (princess != null and princess.has_method("get_face_crease_exclusion_sphere")) else Vector4(0.0, -99.0, 0.0, 0.0)
		_stage_backdrop.update_camera_framing(_camera, _cam_dist, _focus_y, _turntable_yaw_deg, face_excl)


func _update_h_offset() -> void:
	if _ui_hidden:
		_h_offset_target = 0.0
		if _nameplate_panel != null:
			_nameplate_panel.anchor_left = 0.5
			_nameplate_panel.anchor_right = 0.5
		if _toast_panel != null:
			_toast_panel.anchor_left = 0.5
			_toast_panel.anchor_right = 0.5
		return
	var right_drawer_open: bool = (_studio_drawer != null and _studio_drawer.visible) or (_restyle_paintbox != null and _restyle_paintbox.visible)
	var fov_rad: float = deg_to_rad(_camera.fov if _camera != null else 29.0)
	var half_h: float = _cam_dist * tan(fov_rad * 0.5)
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = vp_sz.x / maxf(vp_sz.y, 1.0)
	if right_drawer_open:
		_h_offset_target = -0.11 * half_h * aspect
		if _nameplate_panel != null:
			_nameplate_panel.anchor_left = 0.555
			_nameplate_panel.anchor_right = 0.555
		if _toast_panel != null:
			_toast_panel.anchor_left = 0.555
			_toast_panel.anchor_right = 0.555
	else:
		_h_offset_target = -0.32 * half_h * aspect
		if _nameplate_panel != null:
			_nameplate_panel.anchor_left = 0.667
			_nameplate_panel.anchor_right = 0.667
		if _toast_panel != null:
			_toast_panel.anchor_left = 0.667
			_toast_panel.anchor_right = 0.667


func _close_popovers() -> bool:
	var closed: bool = false
	if _studio_settings_panel != null and _studio_settings_panel.has_open_dropdown():
		_studio_settings_panel.close_dropdown()
		closed = true
	for pop: PanelContainer in [_rand_popover, _reset_popover, _mood_popover]:
		if pop != null and pop.visible:
			pop.visible = false
			closed = true
	return closed


func _unhandled_input(event: InputEvent) -> void:
	if not _ui_ready:
		return
	if _wizard_bar != null and _wizard_bar.is_cancel_modal_open():
		if event.is_action_pressed("ui_cancel"):
			_wizard_bar.close_cancel_modal()
			get_viewport().set_input_as_handled()
		return
	if _unsaved_modal != null and _unsaved_modal.visible:
		if event.is_action_pressed("ui_cancel"):
			_unsaved_modal.visible = false
			get_viewport().set_input_as_handled()
		return

	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			var focus_owner: Control = get_viewport().gui_get_focus_owner()
			var typing_text: bool = (focus_owner is LineEdit)
			if ke.keycode == KEY_Z and ke.ctrl_pressed and not typing_text:
				undo_last_change()
				get_viewport().set_input_as_handled()
				return
			if ke.keycode == KEY_ESCAPE:
				if _ui_hidden:
					_set_ui_hidden(false)
				elif _close_popovers():
					pass
				elif _studio_drawer != null and _studio_drawer.visible:
					set_studio_drawer_open(false)
				elif _restyle_paintbox != null and _restyle_paintbox.visible:
					set_restyle_paintbox_open(false)
				else:
					_on_back_requested()
				get_viewport().set_input_as_handled()
				return
			if not typing_text and not ke.ctrl_pressed and not ke.alt_pressed:
				if ke.keycode == KEY_F8 and _stage_backdrop != null:
					var mode_lbl: String = _stage_backdrop.cycle_backdrop_mode()
					_apply_camera_transform()
					_set_toast("Backdrop (F8): %s" % mode_lbl)
					get_viewport().set_input_as_handled()
					return
				if ke.keycode == KEY_Q and _wizard_bar == null:
					select_main_mode((_main_mode + 2) % 3)
					get_viewport().set_input_as_handled()
					return
				if ke.keycode == KEY_E and _wizard_bar == null:
					select_main_mode((_main_mode + 1) % 3)
					get_viewport().set_input_as_handled()
					return
	elif event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		if jb.pressed:
			if jb.button_index == JOY_BUTTON_B:
				if _ui_hidden:
					_set_ui_hidden(false)
				elif _close_popovers():
					pass
				elif _studio_drawer != null and _studio_drawer.visible:
					set_studio_drawer_open(false)
				elif _restyle_paintbox != null and _restyle_paintbox.visible:
					set_restyle_paintbox_open(false)
				else:
					_on_back_requested()
				get_viewport().set_input_as_handled()
				return
			if jb.button_index == JOY_BUTTON_LEFT_SHOULDER and _wizard_bar == null:
				select_main_mode((_main_mode + 2) % 3)
				get_viewport().set_input_as_handled()
				return
			if jb.button_index == JOY_BUTTON_RIGHT_SHOULDER and _wizard_bar == null:
				select_main_mode((_main_mode + 1) % 3)
				get_viewport().set_input_as_handled()
				return

	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	var left_edge: float = 0.0 if _ui_hidden else vp_sz.x * 0.345
	var right_edge: float = vp_sz.x
	if not _ui_hidden:
		if _studio_drawer != null and _studio_drawer.visible:
			right_edge = vp_sz.x - 462.0
		elif _restyle_paintbox != null and _restyle_paintbox.visible:
			right_edge = vp_sz.x - 442.0

	if _handle_sculpt_3d_input(event, left_edge):
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		var on_stage: bool = (mb.position.x >= left_edge and mb.position.x <= right_edge)
		if mb.pressed and on_stage:
			_close_popovers()
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_is_orbiting = mb.pressed and on_stage
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_is_panning = mb.pressed and on_stage
		elif mb.pressed and on_stage and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam_dist_target = clampf(_cam_dist_target * 0.88, 0.42, 4.60)
			if _cam_dist_target < 1.35 and not _manual_panned:
				_focus_y_target = lerpf(_focus_y_target, _get_face_y(), 0.35)
		elif mb.pressed and on_stage and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam_dist_target = clampf(_cam_dist_target / 0.88, 0.42, 4.60)
			if _cam_dist_target > 2.40 and not _manual_panned:
				var b: Vector2 = _get_live_bounds()
				_focus_y_target = lerpf(_focus_y_target, (b.x + b.y) * 0.5, 0.25)
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _is_orbiting:
			_manual_orbited = true
			_turntable_yaw_deg += mm.relative.x * 0.55
			_turntable_yaw_target = _turntable_yaw_deg
			_cam_pitch_target = clampf(_cam_pitch_target + mm.relative.y * 0.22, -14.0, 24.0)
			if _stage_anchor != null:
				_stage_anchor.rotation_degrees.y = _turntable_yaw_deg
			_sync_sun_to_princess()
		elif _is_panning:
			_manual_panned = true
			var pan_scale: float = clampf(_cam_dist * 0.0014, 0.0008, 0.0055)
			_focus_y_target = clampf(_focus_y_target + mm.relative.y * pan_scale, 0.12, 2.05)


func _get_live_bounds() -> Vector2:
	return princess.get_visual_bounds_y() if princess != null else Vector2(0.0, 1.72)


func _get_face_y() -> float:
	var h_ratio: float = profile.height_meters / 1.63 if profile != null else 1.0
	return 1.46 * h_ratio


func set_camera_preset(preset: String) -> void:
	_manual_panned = false
	var bounds: Vector2 = _get_live_bounds()
	var y_min: float = bounds.x
	var y_max: float = maxf(bounds.y, 1.50)
	var span_y: float = y_max - y_min
	var fov_rad: float = deg_to_rad(_camera.fov if _camera != null else 29.0)
	var d_fit: float = (span_y * 1.18) / (2.0 * tan(fov_rad * 0.5))
	match preset:
		"full":
			_active_cam_preset = "full"
			_focus_y_target = (y_min + y_max) * 0.5
			_cam_dist_target = clampf(d_fit, 2.85, 4.60)
			_cam_pitch_target = 2.0
		"bust", "torso", "upper":
			_active_cam_preset = "upper"
			_focus_y_target = lerpf(y_min, y_max, 0.72)
			_cam_dist_target = clampf(d_fit * 0.44, 1.35, 2.05)
			_cam_pitch_target = 2.0
		"face":
			_active_cam_preset = "face"
			_focus_y_target = _get_face_y()
			_cam_dist_target = 0.72
			_cam_pitch_target = 1.5
		"crown", "hat":
			_active_cam_preset = "face"
			_focus_y_target = _get_face_y() + 0.08
			_cam_dist_target = 1.18
			_cam_pitch_target = 12.0
		"hands":
			_active_cam_preset = "upper"
			_focus_y_target = lerpf(y_min, y_max, 0.50)
			_cam_dist_target = 2.25
			_cam_pitch_target = 6.0
		"footwear":
			_active_cam_preset = "full"
			_focus_y_target = lerpf(y_min, y_max, 0.16)
			_cam_dist_target = 1.42
			_cam_pitch_target = 8.0
		"free":
			_set_toast("Scroll wheel to zoom (0.42m..4.60m), L-Drag Orbit, R-Drag Pan")
	_refresh_stage_cam_pills()
	_update_h_offset()


func _refresh_stage_cam_pills() -> void:
	for k: Variant in _cam_preset_btns.keys():
		var ks: String = String(k)
		var btn: Button = _cam_preset_btns[ks] as Button
		if is_instance_valid(btn):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(btn, ks == _active_cam_preset, _font_sans, 12, ks != _active_cam_preset)


func get_stage_anchor() -> Node3D:
	return _stage_anchor


func get_princess() -> PrincessCharacter:
	return princess


func set_camera_zoom(close_up: bool) -> void:
	set_camera_preset("face" if close_up else "full")


func snap_camera_immediate() -> void:
	_cam_dist = _cam_dist_target
	_focus_y = _focus_y_target
	_cam_pitch_deg = _cam_pitch_target
	_turntable_yaw_deg = _turntable_yaw_target
	if _stage_anchor != null:
		_stage_anchor.rotation_degrees.y = _turntable_yaw_deg
	_update_h_offset()
	if _camera != null:
		_camera.h_offset = _h_offset_target
	_apply_camera_transform()


func set_theme_skin(_skin_id: int) -> void:
	pass


func _spawn_princess() -> void:
	princess = PRINCESS_CHAR_SCENE.instantiate() as PrincessCharacter
	_stage_anchor.add_child(princess)
	_stage_anchor.rotation_degrees = Vector3(0.0, _turntable_yaw_deg, 0.0)
	princess.ensure_initialized()
	princess.living_face.head_follows = false # so that her face holds still while it is shaped
	princess.set_pose_mode(PrincessCharacter.PoseMode.POSE_ROYAL_IDLE)


func _sync_sun_to_princess() -> void:
	if princess != null and _key_light != null:
		princess.set_sun_direction(-_key_light.global_transform.basis.z)


func _apply_profile_to_princess(reload_hair: bool = false) -> void:
	if princess != null and profile != null:
		princess.apply_profile(profile, reload_hair)
		_sync_sun_to_princess()


# =============================================================================
# Undo History, Dirty Tracking & Unified Navigation
# =============================================================================
func _push_undo_snapshot() -> void:
	if profile == null or _suppress_callbacks:
		return
	var snap: Dictionary = profile.to_dict()
	_undo_stack.append(snap)
	while _undo_stack.size() > MAX_UNDO_STEPS:
		_undo_stack.remove_at(0)
	_refresh_undo_button()


func _mark_dirty(dirty: bool) -> void:
	if _suppress_callbacks and dirty:
		return
	_is_dirty = dirty
	if _save_btn != null:
		_save_btn.text = "Save Persona •" if _is_dirty else "Save Persona"


func _refresh_undo_button() -> void:
	if _undo_btn == null:
		return
	var has_steps: bool = not _undo_stack.is_empty()
	_undo_btn.disabled = not has_steps
	_undo_btn.modulate.a = 1.0 if has_steps else 0.46
	_undo_btn.tooltip_text = ("Undo last change (%d step%s) — Ctrl+Z" % [_undo_stack.size(), "" if _undo_stack.size() == 1 else "s"]) if has_steps else "Nothing to undo (Ctrl+Z)"


func undo_last_change() -> void:
	if _undo_stack.is_empty():
		_set_toast("Nothing to undo.")
		return
	var snap: Dictionary = _undo_stack.pop_back()
	profile = PrincessProfile.from_dict(snap)
	_apply_profile_to_princess(true)
	_populate_active_content()
	_sync_ui_from_profile()
	_refresh_undo_button()
	_mark_dirty(not _undo_stack.is_empty())
	_set_toast("Undid last change (%d remaining)" % _undo_stack.size())


func _request_leave_to(scene_path: String) -> void:
	_close_popovers()
	if _is_dirty and _unsaved_modal != null:
		_pending_leave_scene = scene_path
		_unsaved_modal.visible = true
		return
	RoyalLoadingScreen.change_to(get_tree(), scene_path)


func _on_back_requested() -> void:
	if _wizard_bar != null:
		_wizard_bar.trigger_back()
		return
	_request_leave_to(MAIN_MENU_SCENE)


func _on_switch_to_stables_requested() -> void:
	if _wizard_bar != null:
		return
	_request_leave_to(MOUNTS_CONFIGURATOR_SCENE)


# =============================================================================
# Mode, Section, Paperdoll & Legacy select_tab() Routing
# =============================================================================
func _sync_legacy_active_cat() -> void:
	if _main_mode == 0:
		match _persona_sec:
			0:
				_active_cat = 0
				_active_sub = 0
			1:
				_active_cat = 1
				_active_sub = _persona_sub
			2:
				_active_cat = 2
				_active_sub = _persona_sub
			3:
				if _persona_sub <= 2:
					_active_cat = 5
					_active_sub = _persona_sub
				else:
					_active_cat = 3
					_active_sub = 0
	elif _main_mode == 1:
		_active_cat = 7
		_active_sub = _paperdoll_idx
	else:
		_active_cat = 9
		_active_sub = 0


func _sync_base_lingerie_auto_peek() -> void:
	if princess == null or not princess.has_method("set_base_lingerie_preview"):
		return
	var on_base_slot: bool = (_main_mode == 1 and _paperdoll_idx >= 0 and _paperdoll_idx < PAPERDOLL_SLOTS.size() and String(PAPERDOLL_SLOTS[_paperdoll_idx]["slot_key"]) == "__BASE__")
	princess.set_base_lingerie_preview(on_base_slot and (not _base_show_outer_clothes))


func _wizard_locked_main_mode() -> int:
	if _wizard_bar == null:
		return -1
	return 0 if _wizard_bar.get_step() == 2 else 1


func select_main_mode(mode_idx: int) -> void:
	var locked_mode: int = _wizard_locked_main_mode()
	if locked_mode >= 0 and mode_idx != locked_mode:
		return
	_close_popovers()
	_main_mode = clampi(mode_idx, 0, 2)
	if (_main_mode != 0 or _persona_sec != 0) and _mannequin_peek_active:
		set_mannequin_peek_enabled(false)
	_sync_base_lingerie_auto_peek()
	_sync_legacy_active_cat()
	_refresh_mode_tabs()
	if _persona_nav_wrap != null:
		_persona_nav_wrap.visible = (_main_mode == 0)
	if _content_scroll != null:
		_content_scroll.visible = (_main_mode != 1)
	if _wardrobe_Host != null:
		_wardrobe_Host.visible = (_main_mode == 1)
	_rebuild_persona_nav()
	_populate_active_content()
	_sync_ui_from_profile()
	_auto_frame_for_current_view()
	_refresh_sculpt_3d_visibility()


func select_persona_section(sec_idx: int, sub_idx: int = 0) -> void:
	var locked_mode: int = _wizard_locked_main_mode()
	if locked_mode >= 0 and locked_mode != 0:
		return
	_close_popovers()
	_main_mode = 0
	_persona_sec = clampi(sec_idx, 0, PERSONA_SECTIONS.size() - 1)
	if _persona_sec != 0 and _mannequin_peek_active:
		set_mannequin_peek_enabled(false)
	_sync_base_lingerie_auto_peek()
	var subs: Array = PERSONA_SECTIONS[_persona_sec]["subs"] as Array
	_persona_sub = clampi(sub_idx, 0, maxi(0, subs.size() - 1))
	_sync_legacy_active_cat()
	_refresh_mode_tabs()
	if _persona_nav_wrap != null:
		_persona_nav_wrap.visible = true
	if _content_scroll != null:
		_content_scroll.visible = true
	if _wardrobe_Host != null:
		_wardrobe_Host.visible = false
	_rebuild_persona_nav()
	_populate_active_content()
	_sync_ui_from_profile()
	_auto_frame_for_current_view()
	_refresh_sculpt_3d_visibility()


func select_paperdoll_tile(tile_idx: int) -> void:
	var locked_mode: int = _wizard_locked_main_mode()
	if locked_mode >= 0 and locked_mode != 1:
		return
	_close_popovers()
	_main_mode = 1
	if _mannequin_peek_active:
		set_mannequin_peek_enabled(false)
	_paperdoll_idx = clampi(tile_idx, 0, PAPERDOLL_SLOTS.size() - 1)
	_sync_base_lingerie_auto_peek()
	_sync_legacy_active_cat()
	_refresh_mode_tabs()
	if _persona_nav_wrap != null:
		_persona_nav_wrap.visible = false
	if _content_scroll != null:
		_content_scroll.visible = false
	if _wardrobe_Host != null:
		_wardrobe_Host.visible = true
	_populate_active_content()
	_sync_ui_from_profile()
	var cam_target: String = String(PAPERDOLL_SLOTS[_paperdoll_idx]["cam"])
	set_camera_preset(cam_target)
	_refresh_sculpt_3d_visibility()


## The piece a paperdoll tile stands for: the Skirt and Dress tiles share the BOTTOM slot.
func _tile_equipped_id(meta: Dictionary) -> StringName:
	var skey: String = String(meta["slot_key"])
	var eq_id: StringName = profile.get_equipped_item(skey)
	if skey == "BOTTOM" and GarmentData.is_one_piece_id(eq_id) != bool(meta.get("one_piece", false)):
		return &""
	return eq_id


func _tile_items(meta: Dictionary, wdb: Node) -> Array[GarmentData]:
	var out: Array[GarmentData] = []
	if wdb == null or not wdb.has_method("get_garments_by_slot"):
		return out
	for gd: GarmentData in wdb.call("get_garments_by_slot", int(meta["slot"])) as Array[GarmentData]:
		if gd.one_piece == bool(meta.get("one_piece", false)):
			out.append(gd)
	return out


func _find_paperdoll_idx_for_slot(slot_enum: int) -> int:
	for i: int in range(PAPERDOLL_SLOTS.size()):
		if int(PAPERDOLL_SLOTS[i]["slot"]) == slot_enum and not bool(PAPERDOLL_SLOTS[i].get("one_piece", false)):
			return i
	return 0


func select_tab(tab_idx: int, sub_idx: int = 0) -> void:
	var clamped_cat: int = clampi(tab_idx, 0, CATEGORY_META.size() - 1)
	match clamped_cat:
		0, 4:
			select_persona_section(0, 0)
		1:
			select_persona_section(1, clampi(sub_idx, 0, 2))
		2:
			select_persona_section(2, clampi(sub_idx, 0, 2))
		3:
			select_persona_section(3, 3)
		5:
			select_persona_section(3, clampi(sub_idx, 0, 2))
		6:
			_under_sub = clampi(sub_idx, 0, 1)
			select_paperdoll_tile(_find_paperdoll_idx_for_slot(-1))
		7:
			var w_slot: GarmentData.GarmentSlot = WARDROBE_SUB_SLOTS[clampi(sub_idx, 0, WARDROBE_SUB_SLOTS.size() - 1)]
			select_paperdoll_tile(_find_paperdoll_idx_for_slot(int(w_slot)))
		8:
			var a_slot: GarmentData.GarmentSlot = ACCESSORY_SUB_SLOTS[clampi(sub_idx, 0, ACCESSORY_SUB_SLOTS.size() - 1)]
			select_paperdoll_tile(_find_paperdoll_idx_for_slot(int(a_slot)))


func _auto_frame_for_current_view() -> void:
	if _main_mode == 0:
		match _persona_sec:
			0:
				set_camera_preset("full")
				if not _manual_orbited:
					_turntable_yaw_target = 202.0
			1:
				set_camera_preset("face")
				if _persona_sub == 1 and not _manual_orbited:
					_turntable_yaw_target = 204.0
				elif not _manual_orbited:
					_turntable_yaw_target = 180.0
			2:
				set_camera_preset("face")
				if not _manual_orbited:
					_turntable_yaw_target = 180.0
			3:
				set_camera_preset("face" if _persona_sub == 3 else "upper")
	elif _main_mode == 1:
		set_camera_preset(String(PAPERDOLL_SLOTS[_paperdoll_idx]["cam"]))
	else:
		set_camera_preset("full")


# =============================================================================
# Style 1 — "Refined Royal Glass" Shell UI Builder
# =============================================================================
func _build_shell_ui() -> void:
	for ch: Node in _root_control.get_children():
		_root_control.remove_child(ch)
		ch.queue_free()
	_mode_tab_btns.clear()
	_persona_sec_btns.clear()
	_persona_sub_btns.clear()
	_cam_preset_btns.clear()

	# 1. TOP-LEFT UNIFIED NAVIGATION BAR: [ ← Back ] + [ Royal Persona | Royal Stables ]
	var nav_info: Dictionary = RoyalAtelierThemeBuilder.build_unified_top_nav(
		_root_control,
		_font_serif,
		_font_sans,
		true,
		_on_back_requested,
		_on_switch_to_stables_requested
	)
	_top_nav_bar = nav_info["bar"] as Control

	# 2. LEFT FROSTED DARK-PLUM GLASS PANEL (33.5% width, 1px champagne hairline, zero heavy crown banners)
	_left_card = PanelContainer.new()
	_left_card.anchor_left = 0.0
	_left_card.anchor_top = 0.0
	_left_card.anchor_right = 0.335
	_left_card.anchor_bottom = 1.0
	_left_card.offset_left = 26.0
	_left_card.offset_top = 62.0
	_left_card.offset_right = 0.0
	_left_card.offset_bottom = -18.0
	_left_card.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_panel_style(16.0, 14.0, false))
	_root_control.add_child(_left_card)

	var main_vb: VBoxContainer = VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", 9)
	_left_card.add_child(main_vb)

	# 3 Underline Sub-Tabs: Persona | Wardrobe | Armory [Soon]
	var tab_row: HBoxContainer = HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 4)
	main_vb.add_child(tab_row)
	var mode_labels: PackedStringArray = PackedStringArray(["Persona", "Wardrobe", "Armory  [Soon]"])
	for mi: int in range(mode_labels.size()):
		var cap_mi: int = mi
		var tb: Button = Button.new()
		tb.text = mode_labels[mi]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 34)
		tb.pressed.connect(func() -> void: select_main_mode(cap_mi))
		tab_row.add_child(tb)
		_mode_tab_btns.append(tb)
	_wire_horizontal_focus(_mode_tab_btns)

	# Persona Section Pills + Contextual Sub-Chips (visible only in Persona mode)
	_persona_nav_wrap = VBoxContainer.new()
	_persona_nav_wrap.add_theme_constant_override("separation", 6)
	main_vb.add_child(_persona_nav_wrap)

	var sec_row: HBoxContainer = HBoxContainer.new()
	sec_row.add_theme_constant_override("separation", 5)
	_persona_nav_wrap.add_child(sec_row)
	for si: int in range(PERSONA_SECTIONS.size()):
		var cap_si: int = si
		var sb: Button = Button.new()
		sb.text = String(PERSONA_SECTIONS[si]["name"])
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 30)
		sb.pressed.connect(func() -> void: select_persona_section(cap_si, 0))
		sec_row.add_child(sb)
		_persona_sec_btns.append(sb)
	_wire_horizontal_focus(_persona_sec_btns)

	_persona_sub_row = HBoxContainer.new()
	_persona_sub_row.add_theme_constant_override("separation", 5)
	_persona_nav_wrap.add_child(_persona_sub_row)

	# Scrollable Interior for Persona & Armory Modes
	_content_scroll = ScrollContainer.new()
	_content_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main_vb.add_child(_content_scroll)

	_content_vb = VBoxContainer.new()
	_content_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vb.add_theme_constant_override("separation", 10)
	_content_scroll.add_child(_content_vb)

	# Non-nested Expanding Host for Wardrobe Paperdoll Mode (so the item grid gets SIZE_EXPAND_FILL!)
	_wardrobe_Host = VBoxContainer.new()
	_wardrobe_Host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wardrobe_Host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wardrobe_Host.add_theme_constant_override("separation", 8)
	_wardrobe_Host.visible = false
	main_vb.add_child(_wardrobe_Host)

	main_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	# Sticky Footer Bar: [ ↶ Undo ] [ Randomize ▾ ] [ Reset ▾ ] [ Save Persona ]
	var cta_row: HBoxContainer = HBoxContainer.new()
	cta_row.add_theme_constant_override("separation", 7)
	main_vb.add_child(cta_row)

	_undo_btn = Button.new()
	_undo_btn.text = "↶ Undo"
	_undo_btn.custom_minimum_size = Vector2(78, 38)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_undo_btn, false, _font_sans, 12)
	_undo_btn.pressed.connect(undo_last_change)
	cta_row.add_child(_undo_btn)

	_rand_btn = Button.new()
	_rand_btn.text = "Randomize ▾"
	_rand_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rand_btn.custom_minimum_size = Vector2(0, 38)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_rand_btn, false, _font_sans, 12)
	_rand_btn.pressed.connect(func() -> void:
		var show_now: bool = not _rand_popover.visible
		_close_popovers()
		_rand_popover.visible = show_now
	)
	cta_row.add_child(_rand_btn)

	_reset_btn = Button.new()
	_reset_btn.text = "Reset ▾"
	_reset_btn.custom_minimum_size = Vector2(78, 38)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_reset_btn, false, _font_sans, 12)
	_reset_btn.pressed.connect(func() -> void:
		var show_now: bool = not _reset_popover.visible
		_close_popovers()
		_reset_popover.visible = show_now
	)
	cta_row.add_child(_reset_btn)

	_save_btn = Button.new()
	_save_btn.text = "Save Persona"
	_save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_btn.size_flags_stretch_ratio = 1.35
	_save_btn.custom_minimum_size = Vector2(0, 38)
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(_save_btn, _font_sans, 13)
	_save_btn.pressed.connect(_on_save_pressed)
	cta_row.add_child(_save_btn)

	var footer_btns: Array[Button] = [_undo_btn, _rand_btn, _reset_btn, _save_btn]
	_wire_horizontal_focus(footer_btns)

	_build_footer_popovers()

	# 3. SINGLE-ROW QUIET TOP-RIGHT STAGE BAR
	_build_quiet_stage_bar()

	# 4. BOTTOM-CENTER GLASS NAMEPLATE CAPSULE & FLOATING TOAST
	_nameplate_panel = PanelContainer.new()
	_nameplate_panel.anchor_left = 0.667
	_nameplate_panel.anchor_top = 1.0
	_nameplate_panel.anchor_right = 0.667
	_nameplate_panel.anchor_bottom = 1.0
	_nameplate_panel.offset_left = -168.0
	_nameplate_panel.offset_top = -62.0
	_nameplate_panel.offset_right = 168.0
	_nameplate_panel.offset_bottom = -18.0
	_nameplate_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 11, 14.0, 5.0, 8)
	)
	_root_control.add_child(_nameplate_panel)

	var np_hb: HBoxContainer = HBoxContainer.new()
	np_hb.add_theme_constant_override("separation", 6)
	_nameplate_panel.add_child(np_hb)

	_name_edit = LineEdit.new()
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_edit.max_length = CharacterRoster.MAX_NAME_LENGTH
	_name_edit.placeholder_text = "Enter Princess Name..."
	_name_edit.tooltip_text = "Click to rename your Princess"
	if _font_serif != null:
		_name_edit.add_theme_font_override("font", _font_serif)
	_name_edit.add_theme_font_size_override("font_size", 16)
	_name_edit.add_theme_color_override("font_color", COL_GOLD_TEXT)
	_name_edit.add_theme_color_override("caret_color", COL_GOLD_ACCENT)
	var le_idle: StyleBoxEmpty = StyleBoxEmpty.new()
	var le_foc: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(Color(1, 1, 1, 0.05), RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 6, 6.0, 2.0)
	_name_edit.add_theme_stylebox_override("normal", le_idle)
	_name_edit.add_theme_stylebox_override("focus", le_foc)
	_name_edit.focus_entered.connect(func() -> void: _push_undo_snapshot())
	_name_edit.text_changed.connect(func(txt: String) -> void:
		if not _suppress_callbacks and profile != null:
			profile.princess_name = txt
			_mark_dirty(true)
	)
	np_hb.add_child(_name_edit)

	var edit_hint: Label = Label.new()
	edit_hint.text = "✎"
	edit_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_sans(edit_hint, 12, COL_MUTED_TEXT)
	np_hb.add_child(edit_hint)

	_toast_panel = PanelContainer.new()
	_toast_panel.anchor_left = 0.667
	_toast_panel.anchor_top = 1.0
	_toast_panel.anchor_right = 0.667
	_toast_panel.anchor_bottom = 1.0
	_toast_panel.offset_left = -220.0
	_toast_panel.offset_top = -98.0
	_toast_panel.offset_right = 220.0
	_toast_panel.offset_bottom = -68.0
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_DRAWER_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 10, 14.0, 4.0, 6)
	)
	_toast_panel.visible = false
	_root_control.add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_sans(_toast_label, 12, COL_GOLD_TEXT)
	_toast_panel.add_child(_toast_label)

	# Floating Show UI pill (visible only when UI is hidden)
	_unhide_btn = Button.new()
	_unhide_btn.text = "Show UI"
	_unhide_btn.anchor_left = 1.0
	_unhide_btn.anchor_top = 0.0
	_unhide_btn.anchor_right = 1.0
	_unhide_btn.anchor_bottom = 0.0
	_unhide_btn.offset_left = -124.0
	_unhide_btn.offset_top = 16.0
	_unhide_btn.offset_right = -24.0
	_unhide_btn.offset_bottom = 54.0
	_unhide_btn.visible = false
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_unhide_btn, false, _font_sans, 12)
	_unhide_btn.add_theme_stylebox_override(
		"normal",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 9, 14.0, 5.0, 6)
	)
	_unhide_btn.pressed.connect(func() -> void: _set_ui_hidden(false))
	_root_control.add_child(_unhide_btn)

	# 5. 3D LANDMARK SCULPT OVERLAY & TAILORING READOUT CARD
	_build_sculpt_3d_ui()

	# 6. UNIFIED 3-TAB RIGHT-SIDE STUDIO DRAWER & OPTION C FLOATING RESTYLE PAINTBOX
	_build_studio_drawer()
	_build_restyle_paintbox_shell()

	# 7. UNSAVED CHANGES CONFIRMATION MODAL
	var on_confirm_save: Callable = func() -> void:
		_on_save_pressed()
		if not _pending_leave_scene.is_empty():
			RoyalLoadingScreen.change_to(get_tree(), _pending_leave_scene)
	var on_confirm_discard: Callable = func() -> void:
		_is_dirty = false
		var sm_disc: Node = get_node_or_null("/root/SaveManager")
		if sm_disc != null and sm_disc.has_method("load_profile"):
			profile = sm_disc.call("load_profile") as PrincessProfile
		if not _pending_leave_scene.is_empty():
			RoyalLoadingScreen.change_to(get_tree(), _pending_leave_scene)
	_unsaved_modal = RoyalAtelierThemeBuilder.build_unsaved_confirm_modal(
		_root_control,
		_font_serif,
		_font_sans,
		on_confirm_save,
		on_confirm_discard
	)
	_setup_creation_wizard_if_active()
	_refresh_undo_button()


func _setup_creation_wizard_if_active() -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm == null or not sm.has_method("is_creation_wizard_active") or not bool(sm.call("is_creation_wizard_active")):
		_wizard_bar = null
		return
	_wizard_bar = CreationWizardBar.new()
	_wizard_bar.attach(self, _root_control, _font_serif, _font_sans)
	if _top_nav_bar != null:
		_top_nav_bar.visible = false
	if _save_btn != null:
		_save_btn.visible = false
	if not _mode_tab_btns.is_empty():
		var tab_parent: Control = _mode_tab_btns[0].get_parent() as Control
		if tab_parent != null:
			tab_parent.visible = false


func save_for_creation_wizard(show_toast_now: bool = true) -> String:
	if profile != null:
		var clean_name: String = profile.princess_name.strip_edges().left(CharacterRoster.MAX_NAME_LENGTH)
		if clean_name.is_empty():
			clean_name = _last_valid_princess_name if not _last_valid_princess_name.is_empty() else "Princess Aurelia"
		profile.princess_name = clean_name
	var sm: Node = get_node_or_null("/root/SaveManager")
	var err: Error = sm.call("save_profile", profile) if (sm != null and sm.has_method("save_profile")) else ERR_UNAVAILABLE
	var unsaved_msg: String = ""
	if err == OK:
		_mark_dirty(false)
		var rejected: Array[String] = sm.get("last_unsaved_wardrobe_ids") as Array[String]
		if not rejected.is_empty():
			_apply_profile_to_princess(true)
			_populate_active_content()
			_sync_ui_from_profile()
			unsaved_msg = String(sm.call("format_unsaved_wardrobe_toast", rejected))
			if show_toast_now and not unsaved_msg.is_empty():
				_set_toast(unsaved_msg)
	return unsaved_msg


func _build_footer_popovers() -> void:
	_rand_popover = PanelContainer.new()
	_rand_popover.anchor_left = 0.0
	_rand_popover.anchor_top = 1.0
	_rand_popover.anchor_right = 0.0
	_rand_popover.anchor_bottom = 1.0
	_rand_popover.offset_left = 112.0
	_rand_popover.offset_top = -196.0
	_rand_popover.offset_right = 336.0
	_rand_popover.offset_bottom = -66.0
	_rand_popover.visible = false
	_rand_popover.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 10.0, 10.0, 12)
	)
	_root_control.add_child(_rand_popover)

	var rvb: VBoxContainer = VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 5)
	_rand_popover.add_child(rvb)
	for pair: Array in [
		["Randomize Active View", "section"],
		["Randomize Outfit Colors", "colors"],
		["Randomize Entire Persona", "all"],
	]:
		var scope_id: String = String(pair[1])
		var b: Button = Button.new()
		b.text = String(pair[0])
		b.custom_minimum_size = Vector2(0, 30)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(b, false, _font_sans, 12)
		b.pressed.connect(func() -> void:
			_rand_popover.visible = false
			_randomize_scoped(scope_id)
		)
		rvb.add_child(b)

	_reset_popover = PanelContainer.new()
	_reset_popover.anchor_left = 0.0
	_reset_popover.anchor_top = 1.0
	_reset_popover.anchor_right = 0.0
	_reset_popover.anchor_bottom = 1.0
	_reset_popover.offset_left = 200.0
	_reset_popover.offset_top = -196.0
	_reset_popover.offset_right = 430.0
	_reset_popover.offset_bottom = -66.0
	_reset_popover.visible = false
	_reset_popover.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 10.0, 10.0, 12)
	)
	_root_control.add_child(_reset_popover)

	var xvb: VBoxContainer = VBoxContainer.new()
	xvb.add_theme_constant_override("separation", 5)
	_reset_popover.add_child(xvb)
	for pair: Array in [
		["Reset Active View", "section"],
		["Unequip All Wardrobe", "wardrobe"],
		["Reset Entire Persona", "all"],
	]:
		var scope_id: String = String(pair[1])
		var b: Button = Button.new()
		b.text = String(pair[0])
		b.custom_minimum_size = Vector2(0, 30)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(b, false, _font_sans, 12)
		b.pressed.connect(func() -> void:
			_reset_popover.visible = false
			_reset_scoped(scope_id)
		)
		xvb.add_child(b)


func _build_quiet_stage_bar() -> void:
	_stage_bar_panel = PanelContainer.new()
	_stage_bar_panel.anchor_left = 1.0
	_stage_bar_panel.anchor_top = 0.0
	_stage_bar_panel.anchor_right = 1.0
	_stage_bar_panel.anchor_bottom = 0.0
	_stage_bar_panel.offset_top = 16.0
	_stage_bar_panel.offset_right = -24.0
	_stage_bar_panel.offset_bottom = 54.0
	_stage_bar_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_stage_bar_panel.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 10, 8.0, 4.0, 6)
	)
	_root_control.add_child(_stage_bar_panel)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	_stage_bar_panel.add_child(hb)

	for cp: Array in [["Full", "full"], ["Upper", "upper"], ["Face", "face"]]:
		var lbl_s: String = String(cp[0])
		var key_s: String = String(cp[1])
		var cb: Button = Button.new()
		cb.text = lbl_s
		cb.custom_minimum_size = Vector2(50, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(cb, key_s == _active_cam_preset, _font_sans, 12, key_s != _active_cam_preset)
		cb.pressed.connect(func() -> void: set_camera_preset(key_s))
		hb.add_child(cb)
		_cam_preset_btns[key_s] = cb

	hb.add_child(_make_v_divider())

	_pose_button = Button.new()
	_pose_button.text = "Pose: Idle"
	_pose_button.custom_minimum_size = Vector2(82, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_pose_button, false, _font_sans, 12, true)
	_pose_button.pressed.connect(_on_toggle_pose)
	hb.add_child(_pose_button)

	# Contextual 3D Sculpt Toggle & Unpin Pills (inline inside quiet stage bar!)
	_sculpt_stage_sep = _make_v_divider()
	hb.add_child(_sculpt_stage_sep)

	_sculpt_toggle_btn = Button.new()
	_sculpt_toggle_btn.text = "Sculpt: ON"
	_sculpt_toggle_btn.custom_minimum_size = Vector2(86, 28)
	_sculpt_toggle_btn.tooltip_text = "Toggle 3D direct-manipulation handles on the Princess stage"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_sculpt_toggle_btn, true, _font_sans, 12, false)
	_sculpt_toggle_btn.pressed.connect(func() -> void: set_sculpt_3d_enabled(not _sculpt_3d_enabled))
	hb.add_child(_sculpt_toggle_btn)

	_stage_peek_btn = Button.new()
	_stage_peek_btn.text = "Mannequin Peek: OFF"
	_stage_peek_btn.custom_minimum_size = Vector2(132, 28)
	_stage_peek_btn.tooltip_text = "Temporarily hide outer Wardrobe garments while sculpting body handles"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_stage_peek_btn, false, _font_sans, 11, true)
	_stage_peek_btn.pressed.connect(func() -> void: set_mannequin_peek_enabled(not _mannequin_peek_active))
	hb.add_child(_stage_peek_btn)

	_sculpt_clear_pins_btn = Button.new()
	_sculpt_clear_pins_btn.text = "Unpin"
	_sculpt_clear_pins_btn.custom_minimum_size = Vector2(54, 28)
	_sculpt_clear_pins_btn.visible = false
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_sculpt_clear_pins_btn, false, _font_sans, 11, false)
	_sculpt_clear_pins_btn.pressed.connect(clear_sculpt_pins)
	hb.add_child(_sculpt_clear_pins_btn)

	hb.add_child(_make_v_divider())

	_mood_dropdown_btn = Button.new()
	_mood_dropdown_btn.text = "Rose ▾"
	_mood_dropdown_btn.custom_minimum_size = Vector2(78, 28)
	_mood_dropdown_btn.tooltip_text = "Quick lighting mood preset"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_mood_dropdown_btn, false, _font_sans, 12, true)
	_mood_dropdown_btn.pressed.connect(func() -> void:
		var show_now: bool = not _mood_popover.visible
		_close_popovers()
		_mood_popover.visible = show_now
	)
	hb.add_child(_mood_dropdown_btn)

	_studio_toggle_btn = Button.new()
	_studio_toggle_btn.text = "Studio ▾"
	_studio_toggle_btn.custom_minimum_size = Vector2(78, 28)
	_studio_toggle_btn.tooltip_text = "Lighting, Wind & Cloth Physics, and Graphics Quality"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_studio_toggle_btn, false, _font_sans, 12, true)
	_studio_toggle_btn.pressed.connect(func() -> void:
		if _studio_drawer != null:
			set_studio_drawer_open(not _studio_drawer.visible)
	)
	hb.add_child(_studio_toggle_btn)

	hb.add_child(_make_v_divider())

	var hide_b: Button = Button.new()
	hide_b.text = "Hide"
	hide_b.custom_minimum_size = Vector2(50, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(hide_b, false, _font_sans, 12, true)
	hide_b.pressed.connect(func() -> void: _set_ui_hidden(true))
	hb.add_child(hide_b)

	_fps_pill = PanelContainer.new()
	_fps_pill.visible = _show_fps_badge
	_fps_pill.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(Color(0.14, 0.09, 0.18, 0.85), RoyalAtelierThemeBuilder.GLASS_DIVIDER, 1, 6, 8.0, 2.0)
	)
	hb.add_child(_fps_pill)
	_fps_label = Label.new()
	_fps_label.text = "60 FPS"
	_apply_sans(_fps_label, 11, COL_GOLD_TEXT)
	_fps_pill.add_child(_fps_label)

	# Quick Mood Dropdown Popover under Mood pill
	_mood_popover = PanelContainer.new()
	_mood_popover.anchor_left = 1.0
	_mood_popover.anchor_top = 0.0
	_mood_popover.anchor_right = 1.0
	_mood_popover.anchor_bottom = 0.0
	_mood_popover.offset_left = -336.0
	_mood_popover.offset_top = 58.0
	_mood_popover.offset_right = -112.0
	_mood_popover.offset_bottom = 176.0
	_mood_popover.visible = false
	_mood_popover.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_MODAL_BG, RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 10.0, 10.0, 12)
	)
	_root_control.add_child(_mood_popover)

	var mg: GridContainer = GridContainer.new()
	mg.columns = 2
	mg.add_theme_constant_override("h_separation", 6)
	mg.add_theme_constant_override("v_separation", 6)
	_mood_popover.add_child(mg)
	_quick_mood_btns.clear()
	for qm: Dictionary in RoyalStageBackdrop.QUICK_MOOD_PRESETS:
		var qid: String = String(qm["id"])
		var qpill: String = String(qm["pill"])
		var qb: Button = Button.new()
		qb.text = qpill
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qb.custom_minimum_size = Vector2(96, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(qb, false, _font_sans, 12)
		qb.pressed.connect(func() -> void:
			_mood_popover.visible = false
			apply_atmosphere_preset(qid)
		)
		mg.add_child(qb)
		_quick_mood_btns[qid] = qb


func _make_v_divider() -> ColorRect:
	var cr: ColorRect = ColorRect.new()
	cr.color = RoyalAtelierThemeBuilder.GLASS_DIVIDER
	cr.custom_minimum_size = Vector2(1, 18)
	cr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return cr


# =============================================================================
# Unified 3-Tab Right-Side Studio Drawer (1:1 Parity with Royal Stables)
# =============================================================================
func _setup_atmosphere_stage() -> void:
	_stage_backdrop = RoyalStageBackdrop.new()
	_stage_backdrop.name = "RoyalStageBackdrop"
	add_child(_stage_backdrop)
	_stage_backdrop.configure_stage(-0.125, Vector2(0.0, 0.0), Vector3(0.0, 0.0, 0.90))
	if _camera != null:
		_stage_backdrop.attach_screen_crease_pass(_camera)


func _build_studio_drawer() -> void:
	_studio_drawer = PanelContainer.new()
	_studio_drawer.anchor_left = 1.0
	_studio_drawer.anchor_top = 0.0
	_studio_drawer.anchor_right = 1.0
	_studio_drawer.anchor_bottom = 1.0
	_studio_drawer.offset_left = -456.0
	_studio_drawer.offset_top = 62.0
	_studio_drawer.offset_right = -24.0
	_studio_drawer.offset_bottom = -18.0
	_studio_drawer.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_panel_style(16.0, 14.0, true))
	_studio_drawer.visible = false
	_root_control.add_child(_studio_drawer)

	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 9)
	_studio_drawer.add_child(root_vb)

	# Drawer Header + 3 Underline Sub-Tabs: Lighting | Wind & Cloth | Graphics
	var hdr_hb: HBoxContainer = HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 4)
	root_vb.add_child(hdr_hb)
	_studio_tab_btns.clear()
	var st_labels: PackedStringArray = PackedStringArray(["Lighting", "Wind & Cloth", "Graphics"])
	for sti: int in range(st_labels.size()):
		var cap_sti: int = sti
		var sb: Button = Button.new()
		sb.text = st_labels[sti]
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 32)
		sb.pressed.connect(func() -> void: set_studio_tab(cap_sti))
		hdr_hb.add_child(sb)
		_studio_tab_btns.append(sb)

	var close_b: Button = Button.new()
	close_b.text = "✕"
	close_b.custom_minimum_size = Vector2(30, 30)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(close_b, false, _font_sans, 12, true)
	close_b.pressed.connect(func() -> void: set_studio_drawer_open(false))
	hdr_hb.add_child(close_b)

	var dscroll: ScrollContainer = ScrollContainer.new()
	dscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vb.add_child(dscroll)

	var body_vb: VBoxContainer = VBoxContainer.new()
	body_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_vb.add_theme_constant_override("separation", 10)
	dscroll.add_child(body_vb)

	# --- STUDIO TAB 0: LIGHTING & 9 ROYAL WORLDS ---
	_studio_lighting_box = VBoxContainer.new()
	_studio_lighting_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_studio_lighting_box.add_theme_constant_override("separation", 9)
	body_vb.add_child(_studio_lighting_box)

	_studio_lighting_box.add_child(RoyalAtelierThemeBuilder.make_section_header("Atmosphere Worlds (9)", _font_sans))
	var pgrid: GridContainer = GridContainer.new()
	pgrid.columns = 2
	pgrid.add_theme_constant_override("h_separation", 6)
	pgrid.add_theme_constant_override("v_separation", 6)
	_studio_lighting_box.add_child(pgrid)
	_atmo_preset_btns.clear()
	for pr: Dictionary in RoyalStageBackdrop.WORLD_PRESETS:
		var pid: String = String(pr["id"])
		var pbtn: Button = Button.new()
		pbtn.text = String(pr["short_label"])
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.custom_minimum_size = Vector2(0, 30)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(pbtn, false, _font_sans, 12)
		pbtn.pressed.connect(func() -> void: apply_atmosphere_preset(pid))
		pgrid.add_child(pbtn)
		_atmo_preset_btns[pid] = pbtn

	_studio_lighting_box.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_studio_lighting_box.add_child(RoyalAtelierThemeBuilder.make_section_header("Cinematography", _font_sans))
	var sgrid: GridContainer = _make_slider_grid()
	_studio_lighting_box.add_child(sgrid)
	_atmo_sliders.clear()
	_atmo_slider_lbls.clear()
	_add_atmo_slider(sgrid, "sun_yaw", "Sun Angle", -180.0, 180.0, 1.0, func(v: float) -> void:
		_atmo_sun_yaw = v
		_apply_atmosphere_state()
	)
	_add_atmo_slider(sgrid, "sun_pitch", "Sun Elevation", -5.0, 70.0, 1.0, func(v: float) -> void:
		_atmo_sun_pitch = v
		_apply_atmosphere_state()
	)
	_add_atmo_slider(sgrid, "rim", "Rim Backlight", 0.0, 1.6, 0.02, func(v: float) -> void:
		_atmo_rim = v
		_apply_atmosphere_state()
	)
	_add_atmo_slider(sgrid, "shade", "Shade Contrast", 0.3, 1.4, 0.02, func(v: float) -> void:
		_atmo_shade = v
		_apply_atmosphere_state()
	)
	_add_atmo_slider(sgrid, "bloom", "Dreamy Bloom", 0.0, 1.0, 0.02, func(v: float) -> void:
		_atmo_bloom = v
		_apply_atmosphere_state()
	)
	_add_atmo_slider(sgrid, "dapple", "Dappled Komorebi", 0.0, 1.0, 0.02, func(v: float) -> void:
		_atmo_dapple = v
		_apply_atmosphere_state()
	)

	_studio_lighting_box.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_studio_lighting_box.add_child(RoyalAtelierThemeBuilder.make_section_header("Sunlight & Shadow Tints", _font_sans))
	_atmo_sun_dots_row = HBoxContainer.new()
	_atmo_sun_dots_row.add_theme_constant_override("separation", 7)
	_studio_lighting_box.add_child(_atmo_sun_dots_row)

	_atmo_shade_dots_row = HBoxContainer.new()
	_atmo_shade_dots_row.add_theme_constant_override("separation", 7)
	_studio_lighting_box.add_child(_atmo_shade_dots_row)
	_rebuild_atmo_tint_rows()

	# --- STUDIO TAB 1: 3D WIND + CLOTH & HAIR PHYSICS LAB ---
	_studio_wind_cloth_box = VBoxContainer.new()
	_studio_wind_cloth_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_studio_wind_cloth_box.add_theme_constant_override("separation", 8)
	_studio_wind_cloth_box.visible = false
	body_vb.add_child(_studio_wind_cloth_box)
	_build_wind_and_cloth_tab(_studio_wind_cloth_box)

	# --- STUDIO TAB 2: GRAPHICS & PERFORMANCE (1:1 GraphicsManager Parity) ---
	_studio_graphics_box = VBoxContainer.new()
	_studio_graphics_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_studio_graphics_box.add_theme_constant_override("separation", 10)
	_studio_graphics_box.visible = false
	body_vb.add_child(_studio_graphics_box)
	_build_graphics_tab(_studio_graphics_box)

	set_studio_tab(0)


func _rebuild_atmo_tint_rows() -> void:
	if _atmo_sun_dots_row != null:
		for ch: Node in _atmo_sun_dots_row.get_children():
			_atmo_sun_dots_row.remove_child(ch)
			ch.queue_free()
		var slbl: Label = Label.new()
		slbl.text = "Sun"
		slbl.custom_minimum_size = Vector2(52, 0)
		_apply_sans(slbl, 12, COL_MUTED_TEXT)
		_atmo_sun_dots_row.add_child(slbl)
		for sw: Dictionary in RoyalStageBackdrop.SUN_TINT_SWATCHES:
			var sc: Color = sw["col"] as Color
			var is_sel: bool = _colors_close(sc, _atmo_sun_color)
			_atmo_sun_dots_row.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(
				sc, sc, false, is_sel, String(sw["name"]),
				func() -> void:
					_atmo_sun_color = sc
					_atmo_rim_color = sc.lerp(Color(1.0, 0.96, 0.90, 1.0), 0.35)
					_apply_atmosphere_state()
					_rebuild_atmo_tint_rows()
			))
	if _atmo_shade_dots_row != null:
		for ch: Node in _atmo_shade_dots_row.get_children():
			_atmo_shade_dots_row.remove_child(ch)
			ch.queue_free()
		var shlbl: Label = Label.new()
		shlbl.text = "Shade"
		shlbl.custom_minimum_size = Vector2(52, 0)
		_apply_sans(shlbl, 12, COL_MUTED_TEXT)
		_atmo_shade_dots_row.add_child(shlbl)
		for sw: Dictionary in RoyalStageBackdrop.SHADOW_MOOD_SWATCHES:
			var shc: Color = sw["col"] as Color
			var is_sel: bool = _colors_close(shc, _atmo_shadow_color)
			_atmo_shade_dots_row.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(
				shc, shc, false, is_sel, String(sw["name"]),
				func() -> void:
					_atmo_shadow_color = shc
					_apply_atmosphere_state()
					_rebuild_atmo_tint_rows()
			))


func _build_wind_and_cloth_tab(parent: VBoxContainer) -> void:
	parent.add_child(RoyalAtelierThemeBuilder.make_section_header("Stage 3D Wind Vector", _font_sans))

	var qw_hb: HBoxContainer = HBoxContainer.new()
	qw_hb.add_theme_constant_override("separation", 5)
	parent.add_child(qw_hb)
	_cloth_lab_wind_btns.clear()
	for wp: Array in [["Calm", 0.0, 0.0], ["Breeze", 10.0, 12.0], ["Gale", 18.0, 18.0], ["Storm", 25.0, 24.0]]:
		var wtitle: String = String(wp[0])
		var wspd: float = float(wp[1])
		var whor: float = float(wp[2])
		var wb: Button = Button.new()
		wb.text = wtitle
		wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wb.custom_minimum_size = Vector2(0, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(wb, false, _font_sans, 11)
		wb.pressed.connect(func() -> void:
			set_wind_vector_ui(wspd, whor, 0.0)
			_sync_cloth_lab_ui()
		)
		qw_hb.add_child(wb)
		_cloth_lab_wind_btns.append(wb)

	var jump_btn: Button = Button.new()
	jump_btn.text = "Jump Billow"
	jump_btn.custom_minimum_size = Vector2(92, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(jump_btn, false, _font_sans, 11)
	jump_btn.pressed.connect(func() -> void:
		if princess != null:
			princess.trigger_jump_billow()
			_set_toast("Jump billow test triggered!")
	)
	qw_hb.add_child(jump_btn)

	var wind_grid: GridContainer = GridContainer.new()
	wind_grid.columns = 3
	wind_grid.add_theme_constant_override("h_separation", 8)
	parent.add_child(wind_grid)

	# 1) Wind Strength (0..28 m/s)
	var str_vb: VBoxContainer = VBoxContainer.new()
	str_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	str_vb.add_theme_constant_override("separation", 2)
	wind_grid.add_child(str_vb)
	_wind_strength_lbl = Label.new()
	_wind_strength_lbl.text = "Wind: 0.0 m/s"
	_apply_sans(_wind_strength_lbl, 11, COL_IVORY_TEXT)
	str_vb.add_child(_wind_strength_lbl)
	_wind_strength_sl = HSlider.new()
	_wind_strength_sl.min_value = 0.0
	_wind_strength_sl.max_value = 28.0
	_wind_strength_sl.step = 0.5
	_wind_strength_sl.value = 0.0
	_wind_strength_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RoyalAtelierThemeBuilder.style_glass_slider(_wind_strength_sl)
	_wind_strength_sl.value_changed.connect(func(v: float) -> void:
		_wind_strength_val = v
		_apply_wind_vector_sliders()
	)
	str_vb.add_child(_wind_strength_sl)

	# 2) Horizontal Angle
	var hor_vb: VBoxContainer = VBoxContainer.new()
	hor_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hor_vb.add_theme_constant_override("separation", 2)
	wind_grid.add_child(hor_vb)
	_wind_horiz_lbl = Label.new()
	_wind_horiz_lbl.text = "Horiz: +0°"
	_apply_sans(_wind_horiz_lbl, 11, COL_IVORY_TEXT)
	hor_vb.add_child(_wind_horiz_lbl)
	_wind_horiz_sl = HSlider.new()
	_wind_horiz_sl.min_value = -180.0
	_wind_horiz_sl.max_value = 180.0
	_wind_horiz_sl.step = 5.0
	_wind_horiz_sl.value = 0.0
	_wind_horiz_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RoyalAtelierThemeBuilder.style_glass_slider(_wind_horiz_sl)
	_wind_horiz_sl.value_changed.connect(func(v: float) -> void:
		_wind_horiz_val = v
		_apply_wind_vector_sliders()
	)
	hor_vb.add_child(_wind_horiz_sl)

	# 3) Vertical Angle
	var vrt_vb: VBoxContainer = VBoxContainer.new()
	vrt_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vrt_vb.add_theme_constant_override("separation", 2)
	wind_grid.add_child(vrt_vb)
	_wind_vert_lbl = Label.new()
	_wind_vert_lbl.text = "Vert: +0°"
	_apply_sans(_wind_vert_lbl, 11, COL_IVORY_TEXT)
	vrt_vb.add_child(_wind_vert_lbl)
	_wind_vert_sl = HSlider.new()
	_wind_vert_sl.min_value = -45.0
	_wind_vert_sl.max_value = 45.0
	_wind_vert_sl.step = 1.0
	_wind_vert_sl.value = 0.0
	_wind_vert_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RoyalAtelierThemeBuilder.style_glass_slider(_wind_vert_sl)
	_wind_vert_sl.value_changed.connect(func(v: float) -> void:
		_wind_vert_val = v
		_apply_wind_vector_sliders()
	)
	vrt_vb.add_child(_wind_vert_sl)

	parent.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	# Segmented 2-Tab Switch: [ Cloth Physics (6 Fabrics) ] | [ Hair Physics (5 Classes) ]
	var tab_hb: HBoxContainer = HBoxContainer.new()
	tab_hb.add_theme_constant_override("separation", 6)
	parent.add_child(tab_hb)
	_physics_lab_tab_btns.clear()
	var tab_labels: PackedStringArray = PackedStringArray(["Cloth Physics", "Hair Physics"])
	for ti: int in range(tab_labels.size()):
		var cap_ti: int = ti
		var tb: Button = Button.new()
		tb.text = tab_labels[ti]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(tb, ti == 0, _font_sans, 12)
		tb.pressed.connect(func() -> void: set_physics_lab_tab(cap_ti))
		tab_hb.add_child(tb)
		_physics_lab_tab_btns.append(tb)

	# --- CLOTH PHYSICS SUB-PANEL ---
	_cloth_lab_content = VBoxContainer.new()
	_cloth_lab_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cloth_lab_content.add_theme_constant_override("separation", 6)
	parent.add_child(_cloth_lab_content)

	var scope_hb: HBoxContainer = HBoxContainer.new()
	scope_hb.add_theme_constant_override("separation", 6)
	_cloth_lab_content.add_child(scope_hb)
	var scope_lbl: Label = Label.new()
	scope_lbl.text = "Preset Scope:"
	_apply_sans(scope_lbl, 11, COL_MUTED_TEXT)
	scope_hb.add_child(scope_lbl)
	_cloth_lab_scope_btns.clear()
	var scope_titles: PackedStringArray = PackedStringArray(["All 6 Fabrics", "Active Fabric"])
	for sci: int in range(2):
		var cap_all: bool = (sci == 0)
		var scb: Button = Button.new()
		scb.text = scope_titles[sci]
		scb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scb.custom_minimum_size = Vector2(0, 25)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(scb, cap_all, _font_sans, 11)
		scb.pressed.connect(func() -> void:
			_cloth_lab_scope_all = cap_all
			_sync_cloth_lab_ui()
		)
		scope_hb.add_child(scb)
		_cloth_lab_scope_btns.append(scb)

	var preset_grid: GridContainer = GridContainer.new()
	preset_grid.columns = 3
	preset_grid.add_theme_constant_override("h_separation", 5)
	preset_grid.add_theme_constant_override("v_separation", 5)
	_cloth_lab_content.add_child(preset_grid)
	_cloth_lab_preset_btns.clear()
	for pi: int in range(ClothMaterialPhysicsConfig.PRESET_IDS.size()):
		var pid: String = ClothMaterialPhysicsConfig.PRESET_IDS[pi]
		var pname: String = ClothMaterialPhysicsConfig.PRESET_DISPLAY_NAMES[pi]
		var pdesc: String = ClothMaterialPhysicsConfig.PRESET_DESCRIPTIONS[pi]
		var pb: Button = Button.new()
		pb.text = pname
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.custom_minimum_size = Vector2(0, 28)
		pb.tooltip_text = pdesc
		RoyalAtelierThemeBuilder.apply_glass_pill_button(pb, false, _font_sans, 11)
		pb.pressed.connect(func() -> void: apply_cloth_physics_preset(pid, _cloth_lab_scope_all))
		preset_grid.add_child(pb)
		_cloth_lab_preset_btns[pid] = pb

	_cloth_lab_preset_desc_lbl = Label.new()
	_cloth_lab_preset_desc_lbl.text = ClothMaterialPhysicsConfig.PRESET_DESCRIPTIONS[0]
	_cloth_lab_preset_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_sans(_cloth_lab_preset_desc_lbl, 11, COL_MUTED_TEXT)
	_cloth_lab_content.add_child(_cloth_lab_preset_desc_lbl)

	var eq_hb: HBoxContainer = HBoxContainer.new()
	eq_hb.add_theme_constant_override("separation", 6)
	_cloth_lab_content.add_child(eq_hb)
	_cloth_lab_equipped_btns.clear()
	for eq_i: int in range(2):
		var is_skirt_slot: bool = (eq_i == 0)
		var eq_btn: Button = Button.new()
		eq_btn.text = "Skirt: --" if is_skirt_slot else "Coat: --"
		eq_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eq_btn.custom_minimum_size = Vector2(0, 25)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(eq_btn, false, _font_sans, 11)
		eq_btn.pressed.connect(func() -> void: _jump_cloth_lab_to_equipped_slot(is_skirt_slot))
		eq_hb.add_child(eq_btn)
		_cloth_lab_equipped_btns.append(eq_btn)

	_cloth_lab_content.add_child(RoyalAtelierThemeBuilder.make_section_header("Fabric Class (6 Materials)", _font_sans))
	var class_grid: GridContainer = GridContainer.new()
	class_grid.columns = 3
	class_grid.add_theme_constant_override("h_separation", 5)
	class_grid.add_theme_constant_override("v_separation", 5)
	_cloth_lab_content.add_child(class_grid)
	_cloth_lab_class_btns.clear()
	for ci: int in range(ClothMaterialPhysicsConfig.CLASS_DISPLAY_NAMES.size()):
		var cap_ci: int = ci
		var cb: Button = Button.new()
		cb.text = ClothMaterialPhysicsConfig.CLASS_DISPLAY_NAMES[ci]
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.custom_minimum_size = Vector2(0, 26)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(cb, false, _font_sans, 11)
		cb.pressed.connect(func() -> void:
			_cloth_lab_class_idx = cap_ci
			_sync_cloth_lab_ui()
		)
		class_grid.add_child(cb)
		_cloth_lab_class_btns.append(cb)

	_cloth_lab_content.add_child(RoyalAtelierThemeBuilder.make_section_header("Live Material Tuning", _font_sans))
	var sl_grid: GridContainer = _make_slider_grid()
	_cloth_lab_content.add_child(sl_grid)
	_cloth_lab_sliders.clear()
	_cloth_lab_slider_lbls.clear()
	for spec: Array in [
		["lift_coeff", "Aero Lift", 0.10, 2.50, 0.05],
		["bend_compliance", "Wave Flex", 0.0005, 0.1000, 0.002],
		["wave_k", "Wave Freq (k)", 2.0, 18.0, 0.4],
		["vortex_amp", "Vortex Amp", 0.00, 1.00, 0.02],
		["spanwise_twist", "3D Twist", 0.00, 3.50, 0.05],
		["hem_flute_count", "Hem Flutes", 0.0, 10.0, 1.0],
		["gravity_scale", "Gravity", 0.15, 1.80, 0.02],
		["air_drag", "Air Drag", 0.05, 0.85, 0.01],
	]:
		_add_cloth_lab_slider_cell(sl_grid, spec)

	_cloth_lab_adv_btn = Button.new()
	_cloth_lab_adv_btn.text = "Planar-DAT & Mass Details ▾"
	_cloth_lab_adv_btn.custom_minimum_size = Vector2(0, 26)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_cloth_lab_adv_btn, false, _font_sans, 11)
	_cloth_lab_adv_grid = _make_slider_grid()
	_cloth_lab_adv_grid.visible = false
	_cloth_lab_adv_btn.pressed.connect(func() -> void:
		if _cloth_lab_adv_grid != null:
			_cloth_lab_adv_grid.visible = not _cloth_lab_adv_grid.visible
			_cloth_lab_adv_btn.text = "Planar-DAT & Mass Details ▴" if _cloth_lab_adv_grid.visible else "Planar-DAT & Mass Details ▾"
	)
	_cloth_lab_content.add_child(_cloth_lab_adv_btn)
	_cloth_lab_content.add_child(_cloth_lab_adv_grid)
	for aspec: Array in [
		["mass_density", "Mass Density", 0.10, 2.80, 0.02],
		["hoop_memory", "Hoop Memory", 0.00, 1.00, 0.02],
		["drag_coeff", "Aero Drag", 0.20, 2.80, 0.04],
		["wave_omega", "Wave Speed", 2.0, 30.0, 0.4],
		["hem_ripple_amp", "Hem Ripple", 0.00, 0.65, 0.02],
		["max_elev_deg", "Max Loft (°)", -24.0, 16.0, 1.0],
		["multi_harmonic", "Harmonics", 0.00, 1.00, 0.02],
		["shell_thickness_m", "DAT Margin", 0.006, 0.024, 0.001],
	]:
		_add_cloth_lab_slider_cell(_cloth_lab_adv_grid, aspec)

	_cloth_lab_debug_cb = _make_glass_check("Show 3D Collision Shells")
	_cloth_lab_debug_cb.toggled.connect(func(on: bool) -> void:
		if princess != null:
			princess.set_debug_draw_collision_shells(on)
	)
	_cloth_lab_content.add_child(_cloth_lab_debug_cb)

	var act_hb: HBoxContainer = HBoxContainer.new()
	act_hb.add_theme_constant_override("separation", 6)
	_cloth_lab_content.add_child(act_hb)
	for pair: Array in [
		["Reset Class", "class"],
		["Reset All", "all"],
		["Save Physics", "save"],
	]:
		var act_id: String = String(pair[1])
		var ab: Button = Button.new()
		ab.text = String(pair[0])
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ab.custom_minimum_size = Vector2(0, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(ab, false, _font_sans, 11)
		ab.pressed.connect(func() -> void:
			if princess == null:
				return
			if act_id == "class":
				princess.get_cloth_physics_config().reset_class_to_defaults(_cloth_lab_class_idx)
				_sync_cloth_lab_ui()
				_set_toast("Reset %s physics to defaults" % ClothMaterialPhysicsConfig.CLASS_DISPLAY_NAMES[_cloth_lab_class_idx])
			elif act_id == "all":
				princess.get_cloth_physics_config().reset_all_to_defaults()
				_sync_cloth_lab_ui()
				_set_toast("Reset all 6 cloth classes to Royal Couture defaults")
			else:
				var err_c: Error = princess.get_cloth_physics_config().save_overrides()
				var err_h: Error = princess.get_hair_physics_config().save_overrides()
				_set_toast("Saved cloth & hair physics!" if (err_c == OK and err_h == OK) else "Save physics error (%d/%d)" % [err_c, err_h])
		)
		act_hb.add_child(ab)

	# --- HAIR PHYSICS SUB-PANEL ---
	_hair_lab_content = VBoxContainer.new()
	_hair_lab_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hair_lab_content.add_theme_constant_override("separation", 6)
	_hair_lab_content.visible = false
	parent.add_child(_hair_lab_content)

	_hair_lab_content.add_child(RoyalAtelierThemeBuilder.make_section_header("Hair Class (5 Archetypes)", _font_sans))
	var hclass_grid: GridContainer = GridContainer.new()
	hclass_grid.columns = 3
	hclass_grid.add_theme_constant_override("h_separation", 5)
	hclass_grid.add_theme_constant_override("v_separation", 5)
	_hair_lab_content.add_child(hclass_grid)
	_hair_lab_class_btns.clear()
	for hci: int in range(HairPhysicsConfig.CLASS_DISPLAY_NAMES.size()):
		var cap_hci: int = hci
		var hcb: Button = Button.new()
		hcb.text = HairPhysicsConfig.CLASS_DISPLAY_NAMES[hci]
		hcb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hcb.custom_minimum_size = Vector2(0, 26)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(hcb, false, _font_sans, 11)
		hcb.pressed.connect(func() -> void:
			_hair_lab_class_idx = cap_hci
			_sync_cloth_lab_ui()
		)
		hclass_grid.add_child(hcb)
		_hair_lab_class_btns.append(hcb)

	_hair_lab_content.add_child(RoyalAtelierThemeBuilder.make_section_header("Live Hair Tuning", _font_sans))
	var hsl_grid: GridContainer = _make_slider_grid()
	_hair_lab_content.add_child(hsl_grid)
	_hair_lab_sliders.clear()
	_hair_lab_slider_lbls.clear()
	for hspec: Array in [
		["k_root", "Root Stiffness", 8.0, 140.0, 1.0],
		["lift_coeff", "Wind Loft", 0.00, 2.00, 0.05],
		["wave_amp", "Wave Ripple", 0.000, 0.400, 0.005],
		["wave_k", "Wave Freq (k)", 2.0, 20.0, 0.2],
		["gpu_wave_amp", "Lock Breakup", 0.0000, 0.0300, 0.0005],
		["jump_halo_float", "Jump Float", 0.0, 8.0, 0.1],
		["grav_scale", "Gravity", 0.20, 2.00, 0.02],
		["cone_limit_deg", "Max Swing", 15.0, 90.0, 1.0],
	]:
		var hkey: String = String(hspec[0])
		var hcell: VBoxContainer = VBoxContainer.new()
		hcell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hcell.add_theme_constant_override("separation", 2)
		hsl_grid.add_child(hcell)
		var hhr: HBoxContainer = HBoxContainer.new()
		hcell.add_child(hhr)
		var hl_name: Label = Label.new()
		hl_name.text = String(hspec[1])
		hl_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_apply_sans(hl_name, 11, COL_IVORY_TEXT)
		hhr.add_child(hl_name)
		var hl_val: Label = Label.new()
		hl_val.text = "0.00"
		_apply_sans(hl_val, 11, COL_GOLD_TEXT)
		hhr.add_child(hl_val)
		var hsl: HSlider = HSlider.new()
		hsl.min_value = float(hspec[2])
		hsl.max_value = float(hspec[3])
		hsl.step = float(hspec[4])
		hsl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		RoyalAtelierThemeBuilder.style_glass_slider(hsl)
		hsl.value_changed.connect(func(v: float) -> void:
			if _suppress_callbacks or princess == null:
				return
			princess.get_hair_physics_config().set_class_param(_hair_lab_class_idx, hkey, v)
			hl_val.text = _format_hair_lab_value(hkey, v)
		)
		hcell.add_child(hsl)
		_hair_lab_sliders[hkey] = hsl
		_hair_lab_slider_lbls[hkey] = hl_val

	var hact_hb: HBoxContainer = HBoxContainer.new()
	hact_hb.add_theme_constant_override("separation", 6)
	_hair_lab_content.add_child(hact_hb)
	var reset_h_btn: Button = Button.new()
	reset_h_btn.text = "Reset Hair Class"
	reset_h_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_h_btn.custom_minimum_size = Vector2(0, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(reset_h_btn, false, _font_sans, 11)
	reset_h_btn.pressed.connect(func() -> void:
		if princess != null:
			princess.get_hair_physics_config().reset_class_to_defaults(_hair_lab_class_idx)
			_sync_cloth_lab_ui()
			_set_toast("Reset %s hair physics to defaults" % HairPhysicsConfig.CLASS_DISPLAY_NAMES[_hair_lab_class_idx])
	)
	hact_hb.add_child(reset_h_btn)

	var save_hp_btn: Button = Button.new()
	save_hp_btn.text = "Save Physics"
	save_hp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_hp_btn.custom_minimum_size = Vector2(0, 28)
	RoyalAtelierThemeBuilder.apply_glass_pill_button(save_hp_btn, false, _font_sans, 11)
	save_hp_btn.pressed.connect(func() -> void:
		if princess != null:
			var err_c: Error = princess.get_cloth_physics_config().save_overrides()
			var err_h: Error = princess.get_hair_physics_config().save_overrides()
			_set_toast("Saved cloth & hair physics!" if (err_c == OK and err_h == OK) else "Save physics error (%d/%d)" % [err_c, err_h])
	)
	hact_hb.add_child(save_hp_btn)

	_sync_cloth_lab_ui()


func _build_graphics_tab(parent: VBoxContainer) -> void:
	_studio_settings_panel = RoyalSettingsPanel.new()
	_studio_settings_panel.name = "StudioGraphicsPanel"
	parent.add_child(_studio_settings_panel)
	_studio_settings_panel.setup_compact_studio_tab(_font_sans)
	_studio_settings_panel.toast_requested.connect(_set_toast)
	_sync_graphics_ui()


func _sync_graphics_ui() -> void:
	if _studio_settings_panel != null:
		_studio_settings_panel.sync_from_managers()
	var gm: Node = get_node_or_null("/root/GraphicsManager")
	if gm != null and _key_light != null and gm.has_method("are_directional_shadows_enabled"):
		_key_light.shadow_enabled = bool(gm.call("are_directional_shadows_enabled"))
	if gm != null and _world_env != null and _world_env.environment != null and gm.has_method("apply_bloom_to_environment"):
		gm.call("apply_bloom_to_environment", _world_env.environment)


func set_studio_tab(tab_idx: int) -> void:
	_studio_tab = clampi(tab_idx, 0, 2)
	for i: int in range(_studio_tab_btns.size()):
		RoyalAtelierThemeBuilder.apply_underline_subtab(_studio_tab_btns[i], i == _studio_tab, false, _font_sans, 12)
	if _studio_lighting_box != null:
		_studio_lighting_box.visible = (_studio_tab == 0)
	if _studio_wind_cloth_box != null:
		_studio_wind_cloth_box.visible = (_studio_tab == 1)
	if _studio_graphics_box != null:
		_studio_graphics_box.visible = (_studio_tab == 2)
	if _studio_tab == 1:
		if profile != null:
			_hair_lab_class_idx = HairPhysicsConfig.classify_module_id(String(profile.hair_back_id))
		_sync_cloth_lab_ui()
	elif _studio_tab == 2:
		_sync_graphics_ui()


func set_studio_drawer_open(open: bool, tab_idx: int = -1) -> void:
	_close_popovers()
	if not open and _studio_settings_panel != null:
		_studio_settings_panel.close_dropdown()
	if tab_idx >= 0:
		set_studio_tab(tab_idx)
	if _studio_drawer != null:
		_studio_drawer.visible = open and (not _ui_hidden)
	if _studio_toggle_btn != null:
		_studio_toggle_btn.text = "Studio ▴" if open else "Studio ▾"
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_studio_toggle_btn, open, _font_sans, 12, not open)
	_sync_restyle_paintbox_visibility()
	_refresh_sculpt_3d_visibility()
	_update_h_offset()


func set_restyle_paintbox_open(open: bool) -> void:
	_restyle_paintbox_open = open
	if open and _studio_drawer != null and _studio_drawer.visible:
		set_studio_drawer_open(false)
		return
	_sync_restyle_paintbox_visibility()
	_update_h_offset()


func _sync_restyle_paintbox_visibility() -> void:
	if _restyle_paintbox == null:
		return
	var can_show: bool = (
		not _ui_hidden
		and _main_mode == 1
		and _restyle_paintbox_open
		and not (_studio_drawer != null and _studio_drawer.visible)
	)
	if can_show and profile != null and _paperdoll_idx >= 0 and _paperdoll_idx < PAPERDOLL_SLOTS.size():
		var skey: String = String(PAPERDOLL_SLOTS[_paperdoll_idx]["slot_key"])
		if skey == "__BASE__":
			can_show = false
		else:
			var eq_id: StringName = _tile_equipped_id(PAPERDOLL_SLOTS[_paperdoll_idx]) if skey != "__BASE__" else &""
			can_show = (not eq_id.is_empty() and eq_id != &"none")
	else:
		can_show = false
	_restyle_paintbox.visible = can_show


func set_atmosphere_drawer_open(open: bool) -> void:
	set_studio_drawer_open(open, 0)


func set_cloth_lab_open(open: bool) -> void:
	set_studio_drawer_open(open, 1)


func _apply_wind_vector_sliders() -> void:
	if _wind_strength_lbl != null:
		_wind_strength_lbl.text = "Wind: %.1f m/s" % _wind_strength_val
	if _wind_horiz_lbl != null:
		var hs: String = "+" if _wind_horiz_val >= 0.0 else ""
		_wind_horiz_lbl.text = "Horiz: %s%.0f°" % [hs, _wind_horiz_val]
	if _wind_vert_lbl != null:
		var vs: String = "+" if _wind_vert_val >= 0.0 else ""
		_wind_vert_lbl.text = "Vert: %s%.0f°" % [vs, _wind_vert_val]
	if princess != null:
		princess.set_wind_vector(_wind_strength_val, _wind_horiz_val, _wind_vert_val)
	if _studio_drawer != null and _studio_drawer.visible and _studio_tab == 1:
		_sync_cloth_lab_ui()


func set_wind_vector_ui(strength_mps: float, horiz_deg: float, vert_deg: float) -> void:
	_wind_strength_val = clampf(strength_mps, 0.0, 28.0)
	_wind_horiz_val = clampf(horiz_deg, -180.0, 180.0)
	_wind_vert_val = clampf(vert_deg, -45.0, 45.0)
	if _wind_strength_sl != null:
		_wind_strength_sl.set_value_no_signal(_wind_strength_val)
	if _wind_horiz_sl != null:
		_wind_horiz_sl.set_value_no_signal(_wind_horiz_val)
	if _wind_vert_sl != null:
		_wind_vert_sl.set_value_no_signal(_wind_vert_val)
	_apply_wind_vector_sliders()


func set_physics_lab_tab(tab_idx: int) -> void:
	_physics_lab_tab = clampi(tab_idx, 0, 1)
	if _cloth_lab_content != null:
		_cloth_lab_content.visible = (_physics_lab_tab == 0)
	if _hair_lab_content != null:
		_hair_lab_content.visible = (_physics_lab_tab == 1)
	if _physics_lab_tab == 1 and profile != null:
		_hair_lab_class_idx = HairPhysicsConfig.classify_module_id(String(profile.hair_back_id))
	_sync_cloth_lab_ui()


static func _format_cloth_lab_value(fkey: String, v: float) -> String:
	match fkey:
		"max_swing_deg", "max_elev_deg":
			return "%+.0f°" % v if fkey == "max_elev_deg" else "%.0f°" % v
		"hem_flute_count":
			return "%.0f" % v
		"bend_compliance":
			return "%.4f" % v
		"shell_thickness_m":
			return "%.1f mm" % (v * 1000.0)
		"wave_k", "wave_omega":
			return "%.1f" % v
		_:
			return "%.2f" % v


static func _format_hair_lab_value(hkey: String, v: float) -> String:
	match hkey:
		"k_root":
			return "%.0f" % v
		"cone_limit_deg":
			return "%.0f°" % v
		"wave_k", "jump_halo_float":
			return "%.1f" % v
		"wave_amp":
			return "%.3f" % v
		"gpu_wave_amp":
			return "%.4f" % v
		_:
			return "%.2f" % v


func _add_cloth_lab_slider_cell(parent: GridContainer, spec: Array) -> void:
	var fkey: String = String(spec[0])
	var cell: VBoxContainer = VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_theme_constant_override("separation", 2)
	parent.add_child(cell)
	var hr: HBoxContainer = HBoxContainer.new()
	cell.add_child(hr)
	var l_name: Label = Label.new()
	l_name.text = String(spec[1])
	l_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sans(l_name, 11, COL_IVORY_TEXT)
	hr.add_child(l_name)
	var l_val: Label = Label.new()
	l_val.text = "0.00"
	_apply_sans(l_val, 11, COL_GOLD_TEXT)
	hr.add_child(l_val)
	var sl: HSlider = HSlider.new()
	sl.min_value = float(spec[2])
	sl.max_value = float(spec[3])
	sl.step = float(spec[4])
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RoyalAtelierThemeBuilder.style_glass_slider(sl)
	sl.value_changed.connect(func(v: float) -> void:
		if _suppress_callbacks or princess == null:
			return
		var cfg: ClothMaterialPhysicsConfig = princess.get_cloth_physics_config()
		cfg.set_class_param(_cloth_lab_class_idx, fkey, v)
		l_val.text = _format_cloth_lab_value(fkey, v)
		_refresh_cloth_preset_highlight(cfg)
	)
	cell.add_child(sl)
	_cloth_lab_sliders[fkey] = sl
	_cloth_lab_slider_lbls[fkey] = l_val


func apply_cloth_physics_preset(preset_id: String, apply_all_classes: bool = true) -> void:
	if princess == null:
		return
	var cfg: ClothMaterialPhysicsConfig = princess.get_cloth_physics_config()
	if apply_all_classes:
		cfg.apply_preset(preset_id)
	else:
		cfg.apply_preset_to_class(preset_id, _cloth_lab_class_idx)
	_sync_cloth_lab_ui()
	var p_idx: int = ClothMaterialPhysicsConfig.get_preset_index(preset_id)
	var p_name: String = ClothMaterialPhysicsConfig.PRESET_DISPLAY_NAMES[p_idx] if p_idx >= 0 else preset_id
	if apply_all_classes:
		_set_toast("Cloth Preset: %s (all 6 fabrics)" % p_name)
	else:
		_set_toast("Cloth Preset: %s -> %s" % [p_name, ClothMaterialPhysicsConfig.CLASS_DISPLAY_NAMES[_cloth_lab_class_idx]])


func _get_equipped_fabric_class_for_slot(slot_key: String) -> int:
	if profile == null:
		return -1
	var eq_id: StringName = profile.get_equipped_item(slot_key)
	if eq_id.is_empty() or eq_id == &"none":
		return -1
	var wdb: Node = get_node_or_null("/root/WardrobeDB")
	if wdb == null:
		return -1
	var gd: GarmentData = wdb.call("get_garment", eq_id) as GarmentData
	if gd == null:
		return -1
	return clampi(int(gd.fabric_class), 0, 5)


func _jump_cloth_lab_to_equipped_slot(is_skirt_slot: bool) -> void:
	var slot_key: String = "BOTTOM" if is_skirt_slot else "OUTER_COAT"
	var fc: int = _get_equipped_fabric_class_for_slot(slot_key)
	if fc >= 0:
		_cloth_lab_class_idx = fc
		_sync_cloth_lab_ui()
		_set_toast("Selected %s fabric (%s)" % [
			"Skirt" if is_skirt_slot else "Coat",
			ClothMaterialPhysicsConfig.CLASS_DISPLAY_NAMES[fc]
		])
	elif _wizard_locked_main_mode() == 0:
		_set_toast("Continue to Step 3 (Dress Her) to equip a %s." % ("Skirt / Gown" if is_skirt_slot else "Coat / Mantle"))
	else:
		select_paperdoll_tile(_find_paperdoll_idx_for_slot(int(GarmentData.GarmentSlot.BOTTOM)) if is_skirt_slot else 0)
		_set_toast("Choose a %s on the left to test live cloth!" % ("Skirt / Gown" if is_skirt_slot else "Coat / Mantle"))


func _refresh_cloth_preset_highlight(cfg: ClothMaterialPhysicsConfig) -> void:
	var cur_pid: String = cfg.active_preset_id if cfg != null else "royal_couture"
	for pi: int in range(ClothMaterialPhysicsConfig.PRESET_IDS.size()):
		var pid: String = ClothMaterialPhysicsConfig.PRESET_IDS[pi]
		if not _cloth_lab_preset_btns.has(pid):
			continue
		var pb: Button = _cloth_lab_preset_btns[pid] as Button
		var is_p: bool = (pid == cur_pid)
		pb.text = ClothMaterialPhysicsConfig.PRESET_DISPLAY_NAMES[pi]
		RoyalAtelierThemeBuilder.apply_glass_pill_button(pb, is_p, _font_sans, 11)
	if _cloth_lab_preset_desc_lbl != null:
		_cloth_lab_preset_desc_lbl.text = (
			"Custom Tuning — drag sliders below or click a preset above."
			if cur_pid == "custom"
			else ClothMaterialPhysicsConfig.get_preset_description(cur_pid)
		)


func _sync_cloth_lab_ui() -> void:
	if princess == null or _cloth_lab_sliders.is_empty():
		return
	var cfg: ClothMaterialPhysicsConfig = princess.get_cloth_physics_config()
	var mp: Dictionary = cfg.get_class_params(_cloth_lab_class_idx)
	var hcfg: HairPhysicsConfig = princess.get_hair_physics_config()
	var hp: Dictionary = hcfg.get_class_params(_hair_lab_class_idx)
	var prev_sup: bool = _suppress_callbacks
	_suppress_callbacks = true
	for fkey: Variant in _cloth_lab_sliders.keys():
		var fk_s: String = String(fkey)
		var v: float = float(mp.get(fk_s, 0.0))
		(_cloth_lab_sliders[fk_s] as HSlider).value = v
		if _cloth_lab_slider_lbls.has(fk_s):
			(_cloth_lab_slider_lbls[fk_s] as Label).text = _format_cloth_lab_value(fk_s, v)
	for hkey: Variant in _hair_lab_sliders.keys():
		var hk_s: String = String(hkey)
		var hv: float = float(hp.get(hk_s, 0.0))
		(_hair_lab_sliders[hk_s] as HSlider).value = hv
		if _hair_lab_slider_lbls.has(hk_s):
			(_hair_lab_slider_lbls[hk_s] as Label).text = _format_hair_lab_value(hk_s, hv)
	if _cloth_lab_debug_cb != null:
		_cloth_lab_debug_cb.set_pressed_no_signal(princess.debug_draw_collision_shells)

	for ti: int in range(_physics_lab_tab_btns.size()):
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_physics_lab_tab_btns[ti], ti == _physics_lab_tab, _font_sans, 12)

	var skirt_fc: int = _get_equipped_fabric_class_for_slot("BOTTOM")
	var coat_fc: int = _get_equipped_fabric_class_for_slot("OUTER_COAT")
	for ci: int in range(_cloth_lab_class_btns.size()):
		var b: Button = _cloth_lab_class_btns[ci]
		var worn_tag: String = " •" if (ci == skirt_fc or ci == coat_fc) else ""
		b.text = ClothMaterialPhysicsConfig.CLASS_DISPLAY_NAMES[ci] + worn_tag
		RoyalAtelierThemeBuilder.apply_glass_pill_button(b, ci == _cloth_lab_class_idx, _font_sans, 11)

	_refresh_cloth_preset_highlight(cfg)

	for sci: int in range(_cloth_lab_scope_btns.size()):
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_cloth_lab_scope_btns[sci], (sci == 0) == _cloth_lab_scope_all, _font_sans, 11)

	if _cloth_lab_equipped_btns.size() >= 2:
		_cloth_lab_equipped_btns[0].text = ("Skirt: " + ClothMaterialPhysicsConfig.CLASS_DISPLAY_NAMES[skirt_fc]) if skirt_fc >= 0 else "Skirt: Equip ▸"
		_cloth_lab_equipped_btns[1].text = ("Coat: " + ClothMaterialPhysicsConfig.CLASS_DISPLAY_NAMES[coat_fc]) if coat_fc >= 0 else "Coat: Equip ▸"
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_cloth_lab_equipped_btns[0], skirt_fc >= 0 and skirt_fc == _cloth_lab_class_idx, _font_sans, 11)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_cloth_lab_equipped_btns[1], coat_fc >= 0 and coat_fc == _cloth_lab_class_idx, _font_sans, 11)

	var wind_targets: PackedFloat32Array = PackedFloat32Array([0.0, 10.0, 18.0, 25.0])
	for wi: int in range(mini(_cloth_lab_wind_btns.size(), wind_targets.size())):
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_cloth_lab_wind_btns[wi], absf(_wind_strength_val - wind_targets[wi]) < 1.2, _font_sans, 11)

	for hci: int in range(_hair_lab_class_btns.size()):
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_hair_lab_class_btns[hci], hci == _hair_lab_class_idx, _font_sans, 11)
	_suppress_callbacks = prev_sup


func _add_atmo_slider(parent: GridContainer, key: String, label_text: String, min_v: float, max_v: float, step_v: float, on_change: Callable) -> void:
	var cell: VBoxContainer = VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_theme_constant_override("separation", 2)
	parent.add_child(cell)
	var top_hb: HBoxContainer = HBoxContainer.new()
	cell.add_child(top_hb)
	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sans(lbl, 11, COL_IVORY_TEXT)
	top_hb.add_child(lbl)
	var val_lbl: Label = Label.new()
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_apply_sans(val_lbl, 11, COL_GOLD_ACCENT)
	top_hb.add_child(val_lbl)
	var sl: HSlider = HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RoyalAtelierThemeBuilder.style_glass_slider(sl)
	cell.add_child(sl)
	sl.value_changed.connect(func(v: float) -> void:
		val_lbl.text = ("%.0f°" % v) if (key == "sun_yaw" or key == "sun_pitch") else ("%.2f" % v)
		if not _suppress_callbacks:
			on_change.call(v)
	)
	_atmo_sliders[key] = sl
	_atmo_slider_lbls[key] = val_lbl


func apply_atmosphere_preset(preset_id: String) -> void:
	var idx: int = RoyalStageBackdrop.find_preset_index(preset_id)
	var chosen: Dictionary = RoyalStageBackdrop.get_preset_by_index(idx)
	_atmo_preset_id = String(chosen["id"])
	_atmo_is_twilight = bool(chosen.get("is_twilight_cinema", false))
	_atmo_sun_yaw = float(chosen["yaw"])
	_atmo_sun_pitch = float(chosen["pitch"])
	_atmo_rim = float(chosen["rim"])
	_atmo_shade = float(chosen["shade"])
	_atmo_bloom = float(chosen["bloom"])
	_atmo_dapple = float(chosen["dapple"])
	_atmo_sun_color = chosen["sun"] as Color
	_atmo_shadow_color = chosen["shadow"] as Color
	_atmo_rim_color = chosen["rim_col"] as Color
	_atmo_ambient_color = chosen["amb"] as Color
	_atmo_ambient_energy = float(chosen["amb_e"])
	_atmo_key_energy = float(chosen["key_e"])
	_atmo_wall_color = chosen["sky_top"] as Color
	_atmo_hemi_sky = chosen["sky_top"] as Color
	_atmo_hemi_ground = chosen["floor_tint"] as Color

	var rim_node: OmniLight3D = get_node_or_null("StageRimGlow") as OmniLight3D
	if _stage_backdrop != null:
		_stage_backdrop.apply_world(_atmo_preset_id, _world_env, _key_light, rim_node, princess)

	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("set_active_atmosphere_id"):
		sm.call("set_active_atmosphere_id", _atmo_preset_id)
	if profile != null:
		profile.preferred_atmosphere_id = _atmo_preset_id

	_sync_atmosphere_ui()
	_rebuild_atmo_tint_rows()
	_apply_atmosphere_state()
	if _ui_ready:
		_set_toast("Atmosphere: %s" % String(chosen["label"]))


func _sync_atmosphere_ui() -> void:
	var prev_sup: bool = _suppress_callbacks
	_suppress_callbacks = true
	var vals: Dictionary = {
		"sun_yaw": _atmo_sun_yaw, "sun_pitch": _atmo_sun_pitch,
		"rim": _atmo_rim, "shade": _atmo_shade,
		"bloom": _atmo_bloom, "dapple": _atmo_dapple,
	}
	for k: String in vals.keys():
		if _atmo_sliders.has(k):
			var v: float = float(vals[k])
			(_atmo_sliders[k] as HSlider).value = v
			if _atmo_slider_lbls.has(k):
				(_atmo_slider_lbls[k] as Label).text = ("%.0f°" % v) if (k == "sun_yaw" or k == "sun_pitch") else ("%.2f" % v)

	for dict_ref: Dictionary in [_atmo_preset_btns, _quick_mood_btns]:
		for pid: Variant in dict_ref.keys():
			var b: Button = dict_ref[pid] as Button
			RoyalAtelierThemeBuilder.apply_glass_pill_button(b, String(pid) == _atmo_preset_id, _font_sans, 12)

	if _mood_dropdown_btn != null:
		var short_mood: String = "Lighting"
		for qm: Dictionary in RoyalStageBackdrop.QUICK_MOOD_PRESETS:
			if String(qm["id"]) == _atmo_preset_id:
				short_mood = String(qm["pill"])
				break
		if short_mood == "Lighting":
			var cidx: int = RoyalStageBackdrop.find_preset_index(_atmo_preset_id)
			var pr: Dictionary = RoyalStageBackdrop.get_preset_by_index(cidx)
			short_mood = String(pr.get("short_label", "Mood")).split(" ")[0]
		_mood_dropdown_btn.text = "%s ▾" % short_mood
	_suppress_callbacks = prev_sup


func _apply_atmosphere_state() -> void:
	if _key_light != null:
		_key_light.rotation_degrees = Vector3(-_atmo_sun_pitch, _atmo_sun_yaw, 0.0)
		_key_light.light_color = _atmo_sun_color
		_key_light.light_energy = _atmo_key_energy
	if _world_env != null and _world_env.environment != null:
		var env: Environment = _world_env.environment
		env.background_color = _atmo_wall_color.darkened(0.22)
		env.ambient_light_color = _atmo_ambient_color
		env.ambient_light_energy = _atmo_ambient_energy
		env.tonemap_exposure = 0.95 + _atmo_bloom * 0.08
		env.glow_enabled = (_atmo_bloom > 0.02)
		env.glow_normalized = true
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
		env.glow_hdr_threshold = 1.36
		env.glow_intensity = 0.16 + _atmo_bloom * 0.38
		env.glow_bloom = 0.03 + _atmo_bloom * 0.09
		env.fog_enabled = false

	var rim_node: OmniLight3D = get_node_or_null("StageRimGlow") as OmniLight3D
	if rim_node != null:
		rim_node.visible = false
		rim_node.light_energy = 0.0

	if princess != null:
		_sync_sun_to_princess()
		princess.apply_atmosphere_params(
			_atmo_rim,
			_atmo_rim_color,
			_atmo_shade,
			_atmo_shadow_color,
			_atmo_dapple,
			0.0,
			_atmo_is_twilight,
			_atmo_hemi_sky,
			_atmo_hemi_ground
		)
	if _stage_backdrop != null:
		_stage_backdrop.update_live_sun_lighting(_atmo_sun_yaw, _atmo_sun_pitch, _atmo_sun_color, _atmo_shadow_color)


func _set_ui_hidden(hidden: bool) -> void:
	_ui_hidden = hidden
	_close_popovers()
	if _top_nav_bar != null:
		_top_nav_bar.visible = (not hidden) and (_wizard_bar == null)
	if _wizard_bar != null:
		_wizard_bar.set_visible_for_ui_toggle(not hidden)
	if _left_card != null:
		_left_card.visible = not hidden
	if _stage_bar_panel != null:
		_stage_bar_panel.visible = not hidden
	if _nameplate_panel != null:
		_nameplate_panel.visible = not hidden
	if _toast_panel != null and hidden:
		_toast_panel.visible = false
	if _studio_drawer != null and hidden:
		_studio_drawer.visible = false
	_sync_restyle_paintbox_visibility()
	if _unhide_btn != null:
		_unhide_btn.visible = hidden
	_refresh_sculpt_3d_visibility()
	_update_h_offset()


func _refresh_mode_tabs() -> void:
	for i: int in range(_mode_tab_btns.size()):
		RoyalAtelierThemeBuilder.apply_underline_subtab(_mode_tab_btns[i], i == _main_mode, i == 2, _font_sans, 13)


func _rebuild_persona_nav() -> void:
	for i: int in range(_persona_sec_btns.size()):
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_persona_sec_btns[i], i == _persona_sec, _font_sans, 12)
	if _persona_sub_row == null:
		return
	for ch: Node in _persona_sub_row.get_children():
		_persona_sub_row.remove_child(ch)
		ch.queue_free()
	_persona_sub_btns.clear()
	var subs: Array = PERSONA_SECTIONS[_persona_sec]["subs"] as Array
	_persona_sub_row.visible = (subs.size() > 1)
	if subs.size() <= 1:
		return
	for si: int in range(subs.size()):
		var cap_si: int = si
		var sb: Button = Button.new()
		sb.text = String(subs[si])
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 27)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(sb, si == _persona_sub, _font_sans, 11)
		sb.pressed.connect(func() -> void: select_persona_section(_persona_sec, cap_si))
		_persona_sub_row.add_child(sb)
		_persona_sub_btns.append(sb)
	_wire_horizontal_focus(_persona_sub_btns)


# =============================================================================
# Dynamic Left Panel Content Builders (Persona | Wardrobe Paperdoll | Armory)
# =============================================================================
func _clear_active_containers() -> void:
	if _content_vb != null:
		for ch: Node in _content_vb.get_children():
			_content_vb.remove_child(ch)
			ch.queue_free()
	if _wardrobe_Host != null:
		for ch: Node in _wardrobe_Host.get_children():
			_wardrobe_Host.remove_child(ch)
			ch.queue_free()
	_sliders.clear()
	_slider_labels.clear()
	_pickers.clear()
	_picker_core_styles.clear()
	_card_overlays.clear()
	_wardrobe_card_tex_rects.clear()
	_paperdoll_tile_tex_rects.clear()
	_lash_style_btns.clear()
	_body_readout_rows.clear()
	_mannequin_peek_btn = null
	_match_brow_check = null
	_match_under_check = null
	if _restyle_paintbox_vb != null:
		for ch: Node in _restyle_paintbox_vb.get_children():
			_restyle_paintbox_vb.remove_child(ch)
			ch.queue_free()


func _populate_active_content() -> void:
	if _hold_content_rebuild or not is_inside_tree():
		return
	_clear_active_containers()
	if _main_mode == 0:
		_sync_restyle_paintbox_visibility()
		match _persona_sec:
			0: _build_persona_body_and_skin()
			1: _build_persona_face()
			2: _build_persona_eyes()
			3: _build_persona_hair_and_makeup()
	elif _main_mode == 1:
		_build_wardrobe_paperdoll_mode()
	else:
		_sync_restyle_paintbox_visibility()
		RoyalAtelierThemeBuilder.build_armory_soon_panel(_content_vb, _font_serif, _font_sans, false)


# -----------------------------------------------------------------------------
# MODE 1: WARDROBE — Option C: 14 Golden Outfit Slots + Big Boutique Cards + Floating Paintbox
# -----------------------------------------------------------------------------
func _build_restyle_paintbox_shell() -> void:
	_restyle_paintbox = PanelContainer.new()
	_restyle_paintbox.name = "RestyleFloatingPaintbox"
	_restyle_paintbox.anchor_left = 1.0
	_restyle_paintbox.anchor_top = 0.0
	_restyle_paintbox.anchor_right = 1.0
	_restyle_paintbox.anchor_bottom = 1.0
	_restyle_paintbox.offset_left = -436.0
	_restyle_paintbox.offset_top = 62.0
	_restyle_paintbox.offset_right = -24.0
	_restyle_paintbox.offset_bottom = -18.0
	_restyle_paintbox.add_theme_stylebox_override("panel", RoyalAtelierThemeBuilder.make_glass_panel_style(15.0, 13.0, true))
	_restyle_paintbox.visible = false
	_root_control.add_child(_restyle_paintbox)

	var outer_vb: VBoxContainer = VBoxContainer.new()
	outer_vb.add_theme_constant_override("separation", 8)
	_restyle_paintbox.add_child(outer_vb)

	# Paintbox Header: Title + [ Default ] + [ ✕ Done ]
	var hdr_hb: HBoxContainer = HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 6)
	outer_vb.add_child(hdr_hb)

	var title_vb: VBoxContainer = VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vb.add_theme_constant_override("separation", 1)
	hdr_hb.add_child(title_vb)

	_restyle_paintbox_title_lbl = Label.new()
	_restyle_paintbox_title_lbl.text = "Style Your Coat"
	_restyle_paintbox_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if _font_serif != null:
		_restyle_paintbox_title_lbl.add_theme_font_override("font", _font_serif)
	_restyle_paintbox_title_lbl.add_theme_font_size_override("font_size", 16)
	_restyle_paintbox_title_lbl.add_theme_color_override("font_color", COL_GOLD_TEXT)
	title_vb.add_child(_restyle_paintbox_title_lbl)

	_restyle_paintbox_sub_lbl = Label.new()
	_restyle_paintbox_sub_lbl.text = ""
	_restyle_paintbox_sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_apply_sans(_restyle_paintbox_sub_lbl, 11, COL_MUTED_TEXT)
	title_vb.add_child(_restyle_paintbox_sub_lbl)

	_restyle_paintbox_default_btn = Button.new()
	_restyle_paintbox_default_btn.text = "↺ Default"
	_restyle_paintbox_default_btn.custom_minimum_size = Vector2(0, 28)
	_restyle_paintbox_default_btn.tooltip_text = "Reset this garment back to its original look"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_restyle_paintbox_default_btn, false, _font_sans, 11, true)
	hdr_hb.add_child(_restyle_paintbox_default_btn)

	var done_btn: Button = Button.new()
	done_btn.text = "✕ Done"
	done_btn.custom_minimum_size = Vector2(0, 28)
	done_btn.tooltip_text = "Close paintbox"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(done_btn, false, _font_sans, 11, true)
	done_btn.pressed.connect(func() -> void: set_restyle_paintbox_open(false))
	hdr_hb.add_child(done_btn)

	outer_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	var pscroll: ScrollContainer = ScrollContainer.new()
	pscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer_vb.add_child(pscroll)

	_restyle_paintbox_vb = VBoxContainer.new()
	_restyle_paintbox_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_restyle_paintbox_vb.add_theme_constant_override("separation", 8)
	pscroll.add_child(_restyle_paintbox_vb)

	outer_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())

	# Sticky Bottom Magic Remix CTA Button!
	_restyle_paintbox_remix_btn = Button.new()
	_restyle_paintbox_remix_btn.text = "✦  Magic Remix!  ✦"
	_restyle_paintbox_remix_btn.custom_minimum_size = Vector2(0, 40)
	_restyle_paintbox_remix_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_restyle_paintbox_remix_btn.tooltip_text = "Roll a fun surprise combination of Colors, Cloth Feel, and Pattern!"
	RoyalAtelierThemeBuilder.apply_emerald_cta_button(_restyle_paintbox_remix_btn, _font_sans, 14)
	var gold_cta_norm: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(
		Color(0.54, 0.39, 0.14, 0.94), RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 2, 11, 14.0, 7.0, 8
	)
	var gold_cta_hov: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(
		Color(0.66, 0.49, 0.18, 0.98), Color(1.0, 0.93, 0.72, 1.0), 2, 11, 14.0, 7.0, 10
	)
	_restyle_paintbox_remix_btn.add_theme_stylebox_override("normal", gold_cta_norm)
	_restyle_paintbox_remix_btn.add_theme_stylebox_override("hover", gold_cta_hov)
	_restyle_paintbox_remix_btn.add_theme_stylebox_override("pressed", gold_cta_norm)
	_restyle_paintbox_remix_btn.add_theme_stylebox_override("focus", gold_cta_hov)
	_restyle_paintbox_remix_btn.add_theme_color_override("font_color", Color(1.0, 0.97, 0.88, 1.0))
	_restyle_paintbox_remix_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	outer_vb.add_child(_restyle_paintbox_remix_btn)


func _build_wardrobe_paperdoll_mode() -> void:
	var wdb: Node = get_node_or_null("/root/WardrobeDB")

	# 1. Header Row: Outfit Slots + Quick Sets (Cavalier · Valkyrie · Court Rose)
	var top_hb: HBoxContainer = HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 5)
	_wardrobe_Host.add_child(top_hb)

	var eq_lbl: Label = Label.new()
	eq_lbl.text = "Outfit Slots"
	eq_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sans(eq_lbl, 12, RoyalAtelierThemeBuilder.GLASS_SEC_LABEL)
	top_hb.add_child(eq_lbl)

	var sets_lbl: Label = Label.new()
	sets_lbl.text = "Sets:"
	_apply_sans(sets_lbl, 11, COL_MUTED_TEXT)
	top_hb.add_child(sets_lbl)

	for qset: Dictionary in QUICK_ROYAL_OUTFIT_SETS:
		var q_short: String = String(qset["label"])
		var q_full: String = String(qset["full_label"])
		var q_slots: Dictionary = qset["slots"] as Dictionary
		var q_pals: Dictionary = qset.get("palettes", {}) as Dictionary
		var qb: Button = Button.new()
		qb.text = q_short
		qb.custom_minimum_size = Vector2(0, 23)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(qb, false, _font_sans, 10)
		qb.pressed.connect(func() -> void:
			_push_undo_snapshot()
			for sk: String in GarmentData.SLOT_KEYS:
				var target_id: StringName = StringName(str(q_slots.get(sk, "")))
				profile.set_equipped_item(sk, target_id)
				if not target_id.is_empty():
					profile.reset_item_style(target_id)
					if q_pals.has(sk):
						var raw_p: Array = q_pals[sk] as Array
						if raw_p.size() >= 3:
							var p_arr: PackedColorArray = PackedColorArray([raw_p[0] as Color, raw_p[1] as Color, raw_p[2] as Color])
							profile.set_item_palette(target_id, p_arr)
							profile.set_slot_palette(sk, p_arr)
			_live_card_cache.clear()
			_mark_dirty(true)
			_apply_profile_to_princess(false)
			_populate_active_content()
			_set_toast("Equipped %s Set" % q_full)
		)
		top_hb.add_child(qb)

	# 2. 4x4 Visual Paperdoll Matrix (16 tiles with Golden Silhouette Icons for empty slots!)
	var pd_grid: GridContainer = GridContainer.new()
	pd_grid.columns = 4
	pd_grid.add_theme_constant_override("h_separation", 5)
	pd_grid.add_theme_constant_override("v_separation", 5)
	_wardrobe_Host.add_child(pd_grid)

	for ti: int in range(PAPERDOLL_SLOTS.size()):
		var cap_ti: int = ti
		var tmeta: Dictionary = PAPERDOLL_SLOTS[ti]
		var skey: String = String(tmeta["slot_key"])
		var is_sel_tile: bool = (ti == _paperdoll_idx)
		var is_base_tile: bool = (skey == "__BASE__")
		var eq_id: StringName = &"" if is_base_tile else _tile_equipped_id(tmeta)
		var tile_key: String = String(tmeta.get("tile", skey))
		var has_eq: bool = (profile.under_top_style >= 0 or profile.under_bottom_style >= 0) if is_base_tile else (not eq_id.is_empty() and eq_id != &"none")
		var thumb_tex: Texture2D = null
		var tip_str: String = String(tmeta["title"])
		if is_base_tile:
			if profile.under_top_style >= 0:
				thumb_tex = _card_tex("under_top_%d.png" % clampi(profile.under_top_style, 0, 8))
			elif profile.under_bottom_style >= 0:
				thumb_tex = _card_tex("under_bot_%d.png" % clampi(profile.under_bottom_style, 0, 8))
			tip_str = "Base Layer & Lace"
		elif has_eq and wdb != null:
			var gd_eq: GarmentData = wdb.call("get_garment", eq_id) as GarmentData
			if gd_eq != null:
				thumb_tex = _resolve_garment_card_tex(gd_eq)
				tip_str = "%s: %s" % [String(tmeta["title"]), gd_eq.display_name]
		if thumb_tex == null:
			thumb_tex = _slot_silhouette_tex(tile_key)

		pd_grid.add_child(_make_paperdoll_tile(
			String(tmeta["short"]),
			thumb_tex,
			has_eq,
			is_sel_tile,
			tip_str,
			tile_key,
			func() -> void: select_paperdoll_tile(cap_ti)
		))

	var active_meta: Dictionary = PAPERDOLL_SLOTS[_paperdoll_idx]
	var active_skey: String = String(active_meta["slot_key"])

	if active_skey == "__BASE__":
		_sync_restyle_paintbox_visibility()
		_update_h_offset()
		_build_wardrobe_base_undergarment_view()
		return

	var slot_enum: GarmentData.GarmentSlot = int(active_meta["slot"]) as GarmentData.GarmentSlot
	var equipped_id: StringName = _tile_equipped_id(active_meta)
	var has_equipped: bool = (not equipped_id.is_empty() and equipped_id != &"none")
	var equipped_gdata: GarmentData = (wdb.call("get_garment", equipped_id) as GarmentData) if (wdb != null and has_equipped) else null
	var items: Array[GarmentData] = _tile_items(active_meta, wdb)
	var visible_items: Array[GarmentData] = OutfitTiers.filter_items(items, _wardrobe_tier_filter)

	# 3. Active Slot Header + [ ✨ Style Piece ] (when paintbox closed) + [ Unequip ]
	var slot_hdr_hb: HBoxContainer = HBoxContainer.new()
	slot_hdr_hb.add_theme_constant_override("separation", 6)
	_wardrobe_Host.add_child(slot_hdr_hb)

	var slot_lbl: Label = Label.new()
	slot_lbl.text = "%s  (%d)" % [String(active_meta["title"]), visible_items.size()]
	slot_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sans(slot_lbl, 12, RoyalAtelierThemeBuilder.GLASS_SEC_LABEL)
	slot_hdr_hb.add_child(slot_lbl)

	if has_equipped:
		if not _restyle_paintbox_open or (_studio_drawer != null and _studio_drawer.visible):
			var open_pb_btn: Button = Button.new()
			open_pb_btn.text = "✦ Customize Look"
			open_pb_btn.custom_minimum_size = Vector2(0, 24)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(open_pb_btn, true, _font_sans, 11)
			open_pb_btn.pressed.connect(func() -> void:
				set_restyle_paintbox_open(true)
				_populate_active_content()
			)
			slot_hdr_hb.add_child(open_pb_btn)

		var uneq_btn: Button = Button.new()
		uneq_btn.text = "Unequip"
		uneq_btn.custom_minimum_size = Vector2(0, 24)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(uneq_btn, false, _font_sans, 11, true)
		uneq_btn.pressed.connect(func() -> void:
			_push_undo_snapshot()
			profile.set_equipped_item(active_skey, &"")
			_mark_dirty(true)
			_apply_profile_to_princess(false)
			_populate_active_content()
			_set_toast("Unequipped %s" % String(active_meta["title"]))
		)
		slot_hdr_hb.add_child(uneq_btn)

	# 4. Tier Filter Row + Spacious Full-Height 3-Column Boutique Anime Sticker Garment Cards (146px tall!)
	_wardrobe_Host.add_child(OutfitTiers.make_filter_row(
		items,
		_wardrobe_tier_filter,
		func(tier_key: String) -> void:
			_wardrobe_tier_filter = tier_key
			_populate_active_content()
			_sync_ui_from_profile(),
		_font_sans
	))

	var item_scroll: ScrollContainer = ScrollContainer.new()
	item_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	item_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_wardrobe_Host.add_child(item_scroll)

	if visible_items.is_empty() and not _wardrobe_tier_filter.is_empty():
		item_scroll.add_child(OutfitTiers.make_empty_notice(_wardrobe_tier_filter, _font_sans))
	else:
		var grid: GridContainer = _make_card_grid(3)
		grid.add_theme_constant_override("h_separation", 7)
		grid.add_theme_constant_override("v_separation", 7)
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item_scroll.add_child(grid)

		for gd: GarmentData in visible_items:
			var cap_gd: GarmentData = gd
			var is_sel: bool = (equipped_id == cap_gd.id)
			var card_tex: Texture2D = _resolve_garment_card_tex(cap_gd) if is_sel else _icon_tex(cap_gd.icon_path)
			if not is_sel and _compute_garment_style_sig(cap_gd) != "DEFAULT" and _live_card_cache.has(cap_gd.id):
				card_tex = (_live_card_cache[cap_gd.id] as Dictionary)["tex"] as Texture2D
			grid.add_child(_make_boutique_wardrobe_card(
				cap_gd.id,
				cap_gd.display_name,
				card_tex,
				is_sel,
				func() -> void:
					if equipped_id == cap_gd.id:
						if not _restyle_paintbox_open or (_studio_drawer != null and _studio_drawer.visible):
							set_restyle_paintbox_open(true)
							_populate_active_content()
						else:
							_push_undo_snapshot()
							profile.set_equipped_item(active_skey, &"")
							_mark_dirty(true)
							_apply_profile_to_princess(false)
							_populate_active_content()
							_set_toast("Unequipped %s" % cap_gd.display_name)
					else:
						_push_undo_snapshot()
						profile.set_equipped_item(active_skey, cap_gd.id)
						_restyle_paintbox_open = true
						if _studio_drawer != null and _studio_drawer.visible:
							_studio_drawer.visible = false
							if _studio_toggle_btn != null:
								_studio_toggle_btn.text = "Studio ▾"
								RoyalAtelierThemeBuilder.apply_glass_pill_button(_studio_toggle_btn, false, _font_sans, 12, true)
						_mark_dirty(true)
						_apply_profile_to_princess(false)
						_populate_active_content()
						_set_toast("Equipped %s" % cap_gd.display_name)
			))

	# 5. Contextual Socket Placement Controls (Crown / Glasses / Bilateral Jewels)
	if slot_enum == GarmentData.GarmentSlot.EYEWEAR:
		var erow: HBoxContainer = HBoxContainer.new()
		erow.add_theme_constant_override("separation", 6)
		_wardrobe_Host.add_child(erow)
		var pl_lbl: Label = Label.new()
		pl_lbl.text = "Placement:"
		_apply_sans(pl_lbl, 11, COL_MUTED_TEXT)
		erow.add_child(pl_lbl)
		for pair: Array in [["On Eyes", false], ["Perched on Head/Hat", true]]:
			var perched_val: bool = bool(pair[1])
			var b: Button = Button.new()
			b.text = String(pair[0])
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size = Vector2(0, 26)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(b, profile.eyewear_perched == perched_val, _font_sans, 11)
			b.pressed.connect(func() -> void:
				_push_undo_snapshot()
				profile.eyewear_perched = perched_val
				_mark_dirty(true)
				_apply_profile_to_princess(false)
				_populate_active_content()
			)
			erow.add_child(b)
	elif GarmentData.is_bilateral_slot(slot_enum):
		var cur_side: int = profile.earring_side if slot_enum == GarmentData.GarmentSlot.EARRINGS else (profile.bracelet_side if slot_enum == GarmentData.GarmentSlot.BRACELETS else profile.ring_hand)
		var brow: HBoxContainer = HBoxContainer.new()
		brow.add_theme_constant_override("separation", 6)
		_wardrobe_Host.add_child(brow)
		var bl_lbl: Label = Label.new()
		bl_lbl.text = "Side:"
		_apply_sans(bl_lbl, 11, COL_MUTED_TEXT)
		brow.add_child(bl_lbl)
		for sidx: int in range(3):
			var cap_s: int = sidx
			var slbl: String = "Pair" if sidx == 0 else ("Left Only" if sidx == 1 else "Right Only")
			var b: Button = Button.new()
			b.text = slbl
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size = Vector2(0, 26)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(b, cur_side == sidx, _font_sans, 11)
			b.pressed.connect(func() -> void:
				_push_undo_snapshot()
				if slot_enum == GarmentData.GarmentSlot.EARRINGS:
					profile.earring_side = cap_s
				elif slot_enum == GarmentData.GarmentSlot.BRACELETS:
					profile.bracelet_side = cap_s
				else:
					profile.ring_hand = cap_s
				_mark_dirty(true)
				_apply_profile_to_princess(true)
				_populate_active_content()
			)
			brow.add_child(b)
	elif slot_enum == GarmentData.GarmentSlot.CROWN and has_equipped:
		var cg: GridContainer = _make_slider_grid()
		_wardrobe_Host.add_child(cg)
		_add_grid_slider(cg, "crown_tilt_deg", "Crown Tilt (°)", -25.0, 25.0, 0.5, func(v: float) -> void:
			profile.crown_tilt_deg = v
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)
		_add_grid_slider(cg, "crown_height_offset", "Crown Height (m)", -0.04, 0.04, 0.002, func(v: float) -> void:
			profile.crown_height_offset = v
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)

	if equipped_gdata != null:
		_cloth_lab_class_idx = profile.resolve_effective_fabric(equipped_id, equipped_gdata)
	_sync_cloth_lab_ui()

	# 6. Populate Right-Side Floating "Style Your <Piece>" Paintbox (registers wpal_0..2 pickers!)
	_populate_restyle_paintbox(active_meta, active_skey, equipped_gdata)
	_sync_restyle_paintbox_visibility()
	_update_h_offset()


func _populate_restyle_paintbox(active_meta: Dictionary, active_skey: String, equipped_gdata: GarmentData) -> void:
	if _restyle_paintbox_vb == null or equipped_gdata == null:
		return

	var equipped_id: StringName = equipped_gdata.id
	var short_slot: String = String(active_meta.get("short", "Piece"))
	if short_slot == "Ears":
		short_slot = "Earrings"
	elif short_slot == "Neck":
		short_slot = "Necklace"
	elif short_slot == "Wrists":
		short_slot = "Bracelet"
	elif short_slot == "Rings":
		short_slot = "Ring"
	if _restyle_paintbox_title_lbl != null:
		_restyle_paintbox_title_lbl.text = "Style Your %s" % short_slot
	if _restyle_paintbox_sub_lbl != null:
		_restyle_paintbox_sub_lbl.text = equipped_gdata.display_name

	# Wire [ ↺ Default ] header button
	if _restyle_paintbox_default_btn != null:
		for conn: Dictionary in _restyle_paintbox_default_btn.pressed.get_connections():
			_restyle_paintbox_default_btn.pressed.disconnect(conn["callable"] as Callable)
		_restyle_paintbox_default_btn.pressed.connect(func() -> void:
			_push_undo_snapshot()
			profile.reset_item_palette(equipped_id)
			profile.reset_item_style(equipped_id)
			_live_card_cache.erase(equipped_id)
			_mark_dirty(true)
			_apply_profile_to_princess(false)
			_populate_active_content()
			_set_toast("Reset %s to default look" % equipped_gdata.display_name)
		)

	var is_jewel_piece: bool = GarmentData.is_jewelry_slot(equipped_gdata.slot)
	# Wire [ ✨ Magic Remix! ✨ ] footer button
	if _restyle_paintbox_remix_btn != null:
		_restyle_paintbox_remix_btn.text = "✦  Magic Jewel Remix!  ✦" if is_jewel_piece else "✦  Magic Remix!  ✦"
		for conn_r: Dictionary in _restyle_paintbox_remix_btn.pressed.get_connections():
			_restyle_paintbox_remix_btn.pressed.disconnect(conn_r["callable"] as Callable)
		_restyle_paintbox_remix_btn.pressed.connect(func() -> void:
			_on_magic_remix_piece(active_skey, equipped_gdata)
		)

	var cur_pal: PackedColorArray = profile.get_item_palette(equipped_id, equipped_gdata.default_palette)
	if cur_pal.size() < 3:
		cur_pal = equipped_gdata.default_palette.duplicate()
	var eff_fab: int = profile.resolve_effective_fabric(equipped_id, equipped_gdata)
	var eff_pat: int = profile.resolve_effective_pattern(equipped_id, equipped_gdata)
	var cur_style: Dictionary = profile.get_item_style(equipped_id)
	var cur_scale_idx: int = clampi(int(cur_style.get("scale", 1)), 0, 2)
	var cur_sparkle: bool = profile.resolve_item_sparkle(equipped_id)

	var apply_piece_palette: Callable = func(new_pal: PackedColorArray, rebuild_ui: bool) -> void:
		profile.set_item_palette(equipped_id, new_pal)
		profile.set_slot_palette(active_skey, new_pal)
		if princess != null:
			princess.update_wardrobe_slot_palette(active_skey, new_pal)
		_mark_dirty(true)
		if rebuild_ui:
			_request_live_card_bake(equipped_gdata)
			_populate_active_content()
		else:
			_suppress_callbacks = true
			for ci_u: int in range(3):
				var pk_k: String = "wpal_%d" % ci_u
				if _pickers.has(pk_k):
					(_pickers[pk_k] as ColorPickerButton).color = new_pal[ci_u]
				if _picker_core_styles.has(pk_k):
					(_picker_core_styles[pk_k] as StyleBoxFlat).bg_color = new_pal[ci_u]
			if _pickers.has("wpal_active_wheel"):
				(_pickers["wpal_active_wheel"] as ColorPickerButton).color = new_pal[_active_wardrobe_color_channel]
			_suppress_callbacks = false

	if is_jewel_piece:
		_populate_jewelry_restyle_box(active_skey, equipped_gdata, cur_pal, cur_sparkle, apply_piece_palette)
		return

	# -------------------------------------------------------------------------
	# SECTION 1: 1. Magic Color Themes (6 3-Slice Color Pies + Main/Pattern/Trim + Match All)
	# -------------------------------------------------------------------------
	_restyle_paintbox_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("1. Magic Color Themes", _font_sans))

	var pie_grid: GridContainer = GridContainer.new()
	pie_grid.columns = 6
	pie_grid.add_theme_constant_override("h_separation", 4)
	pie_grid.add_theme_constant_override("v_separation", 4)
	_restyle_paintbox_vb.add_child(pie_grid)

	for mth: Dictionary in WardrobeRestyleWidgets.MAGIC_COLOR_THEMES:
		var t_name: String = String(mth["name"])
		var t_cols: Array = mth["colors"] as Array
		var tc0: Color = t_cols[0] as Color
		var tc1: Color = t_cols[1] as Color
		var tc2: Color = t_cols[2] as Color
		var is_theme_act: bool = (
			_colors_close(tc0, cur_pal[0])
			and _colors_close(tc1, cur_pal[1])
			and _colors_close(tc2, cur_pal[2])
		)
		var pie_cv: WardrobeRestyleWidgets.MagicThemePieCanvas = WardrobeRestyleWidgets.MagicThemePieCanvas.new()
		pie_cv.c0 = tc0
		pie_cv.c1 = tc1
		pie_cv.c2 = tc2
		pie_cv.is_active = is_theme_act
		var short_cap: String = "Emerald" if t_name == "Emerald Court" else ("Ruby" if t_name == "Royal Ruby" else ("Gold" if t_name == "Sunlit Gold" else t_name))
		var on_pie_tap: Callable = func() -> void:
			_push_undo_snapshot()
			apply_piece_palette.call(PackedColorArray([tc0, tc1, tc2]), true)
			_set_toast("%s -> %s" % [equipped_gdata.display_name, t_name])
		pie_grid.add_child(WardrobeRestyleWidgets.make_labeled_visual_button(
			pie_cv,
			Vector2(38, 38),
			short_cap,
			is_theme_act,
			_font_sans,
			"Apply %s color theme" % t_name,
			on_pie_tap
		))

	# 3 Big Friendly Channel Pills (Main | Pattern | Trim) + [ Match All ]
	var ch_names: PackedStringArray = PackedStringArray(["Main", "Pattern", "Trim"])
	var ch_row: HBoxContainer = HBoxContainer.new()
	ch_row.add_theme_constant_override("separation", 5)
	_restyle_paintbox_vb.add_child(ch_row)

	for ci: int in range(3):
		var cap_ci: int = ci
		var is_act: bool = (_active_wardrobe_color_channel == ci)
		var pill_wrap: PanelContainer = PanelContainer.new()
		pill_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pill_wrap.add_theme_stylebox_override(
			"panel",
			RoyalAtelierThemeBuilder.make_glass_box(
				RoyalAtelierThemeBuilder.GLASS_PILL_ACT_BG if is_act else RoyalAtelierThemeBuilder.GLASS_PILL_IDLE_BG,
				RoyalAtelierThemeBuilder.GLASS_PILL_ACT_BORDER if is_act else RoyalAtelierThemeBuilder.GLASS_CARD_BORDER,
				1,
				14,
				7.0,
				3.0
			)
		)
		ch_row.add_child(pill_wrap)

		var phb: HBoxContainer = HBoxContainer.new()
		phb.add_theme_constant_override("separation", 5)
		pill_wrap.add_child(phb)

		var dot_panel: Panel = Panel.new()
		dot_panel.custom_minimum_size = Vector2(16, 16)
		dot_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var dot_st: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(cur_pal[ci], Color(1, 1, 1, 0.72), 1, 8, 0.0, 0.0)
		dot_panel.add_theme_stylebox_override("panel", dot_st)
		_picker_core_styles["wpal_%d" % ci] = dot_st
		phb.add_child(dot_panel)

		var cpb: ColorPickerButton = ColorPickerButton.new()
		cpb.set_anchors_preset(Control.PRESET_FULL_RECT)
		cpb.flat = true
		cpb.edit_alpha = false
		cpb.color = cur_pal[ci]
		cpb.modulate = Color(1, 1, 1, 0.01)
		cpb.tooltip_text = "Pick any custom %s color" % ch_names[ci]
		cpb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		cpb.popup_closed.connect(func() -> void:
			_request_live_card_bake(equipped_gdata)
			_populate_active_content()
		, CONNECT_DEFERRED)
		cpb.color_changed.connect(func(c: Color) -> void:
			if _suppress_callbacks:
				return
			var p: PackedColorArray = profile.get_item_palette(equipped_id, equipped_gdata.default_palette)
			p[cap_ci] = c
			apply_piece_palette.call(p, false)
		)
		dot_panel.add_child(cpb)
		_pickers["wpal_%d" % ci] = cpb

		var ch_btn: Button = Button.new()
		ch_btn.text = ch_names[ci]
		ch_btn.flat = true
		ch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ch_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if _font_sans != null:
			ch_btn.add_theme_font_override("font", _font_sans)
		ch_btn.add_theme_font_size_override("font_size", 11)
		ch_btn.add_theme_color_override("font_color", COL_GOLD_TEXT if is_act else COL_IVORY_TEXT)
		ch_btn.add_theme_color_override("font_hover_color", COL_GOLD_TEXT)
		ch_btn.pressed.connect(func() -> void:
			_active_wardrobe_color_channel = cap_ci
			_populate_active_content()
		)
		phb.add_child(ch_btn)

	var sync_all_btn: Button = Button.new()
	sync_all_btn.text = "Match All"
	sync_all_btn.custom_minimum_size = Vector2(0, 26)
	sync_all_btn.tooltip_text = "Copy these 3 colors across all equipped clothes!"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(sync_all_btn, false, _font_sans, 11, true)
	sync_all_btn.pressed.connect(func() -> void:
		_push_undo_snapshot()
		var src_p: PackedColorArray = profile.get_item_palette(equipped_id, equipped_gdata.default_palette)
		for sk: String in GarmentData.SLOT_KEYS:
			var eq_s_id: StringName = profile.get_equipped_item(sk)
			if not eq_s_id.is_empty() and eq_s_id != &"none":
				profile.set_item_palette(eq_s_id, src_p)
				profile.set_slot_palette(sk, src_p)
				if eq_s_id != equipped_id:
					_live_card_cache.erase(eq_s_id)
				if princess != null:
					princess.update_wardrobe_slot_palette(sk, src_p)
		_mark_dirty(true)
		_request_live_card_bake(equipped_gdata)
		_populate_active_content()
		_set_toast("Matched all equipped clothes to %s colors!" % equipped_gdata.display_name)
	)
	ch_row.add_child(sync_all_btn)

	# Single-Channel Quick Swatch Dots + Custom Rainbow Color Wheel Dot
	var dot_flow: HFlowContainer = _make_dot_flow()
	_restyle_paintbox_vb.add_child(dot_flow)
	var act_col: Color = cur_pal[_active_wardrobe_color_channel]
	for dsw: Dictionary in SINGLE_CHANNEL_DYE_SWATCHES:
		var dc: Color = dsw["color"] as Color
		var dname: String = String(dsw["name"])
		var is_match: bool = _colors_close(dc, act_col)
		var on_dye_click: Callable = func() -> void:
			_push_undo_snapshot()
			var p: PackedColorArray = profile.get_item_palette(equipped_id, equipped_gdata.default_palette)
			p[_active_wardrobe_color_channel] = dc
			apply_piece_palette.call(p, true)
		dot_flow.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(
			dc,
			dc,
			false,
			is_match,
			"%s (%s)" % [dname, ch_names[_active_wardrobe_color_channel]],
			on_dye_click,
			28
		))

	var on_cust_dye: Callable = func(c: Color) -> void:
		if _suppress_callbacks:
			return
		var p: PackedColorArray = profile.get_item_palette(equipped_id, equipped_gdata.default_palette)
		p[_active_wardrobe_color_channel] = c
		apply_piece_palette.call(p, false)
	var cust_info: Dictionary = RoyalAtelierThemeBuilder.make_custom_color_dot(
		act_col,
		"Custom %s Color" % ch_names[_active_wardrobe_color_channel],
		on_cust_dye,
		28
	)
	var wheel_picker: ColorPickerButton = cust_info["picker"] as ColorPickerButton
	wheel_picker.popup_closed.connect(func() -> void:
		_request_live_card_bake(equipped_gdata)
		_populate_active_content()
	, CONNECT_DEFERRED)
	dot_flow.add_child(cust_info["wrap"] as Control)
	_pickers["wpal_active_wheel"] = wheel_picker

	# -------------------------------------------------------------------------
	# SECTION 2: 2. Cloth Feel (6 Tactile Material Orbs — Appearance + Planar-DAT Physics!)
	# -------------------------------------------------------------------------
	_restyle_paintbox_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_restyle_paintbox_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("2. Cloth Feel", _font_sans, "Look + Wind Physics"))

	var orb_grid: GridContainer = GridContainer.new()
	orb_grid.columns = 6
	orb_grid.add_theme_constant_override("h_separation", 4)
	orb_grid.add_theme_constant_override("v_separation", 4)
	_restyle_paintbox_vb.add_child(orb_grid)

	for cf: Dictionary in WardrobeRestyleWidgets.CLOTH_FEEL_OPTIONS:
		var fab_id: int = int(cf["id"])
		var fab_lbl: String = String(cf["label"])
		var short_fab: String = "Velvet" if fab_lbl == "Plush Velvet" else ("Sheer" if fab_lbl == "Fairy Sheer" else fab_lbl)
		var is_fab_act: bool = (eff_fab == fab_id)
		var orb_cv: WardrobeRestyleWidgets.ClothFeelOrbCanvas = WardrobeRestyleWidgets.ClothFeelOrbCanvas.new()
		orb_cv.fabric_id = fab_id
		orb_cv.tint_col = cur_pal[0]
		orb_cv.is_active = is_fab_act
		var on_fab_tap: Callable = func() -> void:
			_push_undo_snapshot()
			profile.set_item_style_field(equipped_id, "fabric", fab_id)
			_mark_dirty(true)
			_apply_profile_to_princess(false)
			_request_live_card_bake(equipped_gdata)
			_populate_active_content()
			_set_toast("%s -> %s" % [equipped_gdata.display_name, fab_lbl])
		orb_grid.add_child(WardrobeRestyleWidgets.make_labeled_visual_button(
			orb_cv,
			Vector2(38, 38),
			short_fab,
			is_fab_act,
			_font_sans,
			"%s cloth look & movement" % fab_lbl,
			on_fab_tap
		))

	# -------------------------------------------------------------------------
	# SECTION 3: 3. Fun Pattern (8 Live-Dyed Graphic Pattern Tiles + Size + Sparkle!)
	# -------------------------------------------------------------------------
	_restyle_paintbox_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_restyle_paintbox_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("3. Fun Pattern", _font_sans))

	var pat_grid: GridContainer = GridContainer.new()
	pat_grid.columns = 4
	pat_grid.add_theme_constant_override("h_separation", 6)
	pat_grid.add_theme_constant_override("v_separation", 6)
	_restyle_paintbox_vb.add_child(pat_grid)

	for fp: Dictionary in WardrobeRestyleWidgets.FUN_PATTERN_OPTIONS:
		var pat_id: int = int(fp["id"])
		var pat_lbl: String = String(fp["label"])
		var is_pat_act: bool = (eff_pat == pat_id)
		var tile_cv: WardrobeRestyleWidgets.FunPatternTileCanvas = WardrobeRestyleWidgets.FunPatternTileCanvas.new()
		tile_cv.pattern_id = pat_id
		tile_cv.col_main = cur_pal[0]
		tile_cv.col_pat = cur_pal[1]
		tile_cv.col_trim = cur_pal[2]
		tile_cv.is_active = is_pat_act
		var on_pat_tap: Callable = func() -> void:
			_push_undo_snapshot()
			profile.set_item_style_field(equipped_id, "pattern", pat_id)
			if princess != null:
				princess.update_wardrobe_slot_style(
					active_skey,
					pat_id,
					profile.resolve_pattern_scale_float(equipped_id),
					profile.resolve_item_sparkle(equipped_id)
				)
			_mark_dirty(true)
			_request_live_card_bake(equipped_gdata)
			_populate_active_content()
			_set_toast("%s -> %s" % [equipped_gdata.display_name, pat_lbl])
		pat_grid.add_child(WardrobeRestyleWidgets.make_labeled_visual_button(
			tile_cv,
			Vector2(56, 36),
			pat_lbl,
			is_pat_act,
			_font_sans,
			"%s pattern" % pat_lbl,
			on_pat_tap
		))

	# Pattern Size Pills (Small | Med | Big) + [ ✨ Sparkle ] Toggle Pill
	var fx_row: HBoxContainer = HBoxContainer.new()
	fx_row.add_theme_constant_override("separation", 5)
	_restyle_paintbox_vb.add_child(fx_row)

	var sz_lbl: Label = Label.new()
	sz_lbl.text = "Size:"
	_apply_sans(sz_lbl, 11, COL_MUTED_TEXT)
	fx_row.add_child(sz_lbl)

	var sz_names: PackedStringArray = PackedStringArray(["Small", "Med", "Big"])
	for szi: int in range(3):
		var cap_sz: int = szi
		var sz_b: Button = Button.new()
		sz_b.text = sz_names[szi]
		sz_b.custom_minimum_size = Vector2(52, 26)
		sz_b.disabled = (eff_pat == 0)
		sz_b.modulate.a = 0.45 if (eff_pat == 0) else 1.0
		RoyalAtelierThemeBuilder.apply_glass_pill_button(sz_b, cur_scale_idx == szi and eff_pat != 0, _font_sans, 11)
		sz_b.pressed.connect(func() -> void:
			_push_undo_snapshot()
			profile.set_item_style_field(equipped_id, "scale", cap_sz)
			if princess != null:
				princess.update_wardrobe_slot_style(
					active_skey,
					eff_pat,
					profile.resolve_pattern_scale_float(equipped_id),
					profile.resolve_item_sparkle(equipped_id)
				)
			_mark_dirty(true)
			_request_live_card_bake(equipped_gdata)
			_populate_active_content()
		)
		fx_row.add_child(sz_b)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fx_row.add_child(spacer)

	var spk_btn: Button = Button.new()
	spk_btn.text = "✦ Sparkle: ON" if cur_sparkle else "✦ Sparkle"
	spk_btn.custom_minimum_size = Vector2(108, 26)
	spk_btn.tooltip_text = "Sprinkle twinkling royal stardust glints across this garment!"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(spk_btn, cur_sparkle, _font_sans, 11)
	spk_btn.pressed.connect(func() -> void:
		_push_undo_snapshot()
		var next_spk: bool = not cur_sparkle
		profile.set_item_style_field(equipped_id, "sparkle", next_spk)
		if princess != null:
			princess.update_wardrobe_slot_style(
				active_skey,
				eff_pat,
				profile.resolve_pattern_scale_float(equipped_id),
				next_spk
			)
		_mark_dirty(true)
		_request_live_card_bake(equipped_gdata)
		_populate_active_content()
		_set_toast("✦ Stardust Sparkle %s!" % ("ON" if next_spk else "OFF"))
	)
	fx_row.add_child(spk_btn)


func _populate_jewelry_restyle_box(
	active_skey: String,
	equipped_gdata: GarmentData,
	cur_pal: PackedColorArray,
	cur_sparkle: bool,
	apply_piece_palette: Callable
) -> void:
	var equipped_id: StringName = equipped_gdata.id
	var slot_enum: GarmentData.GarmentSlot = equipped_gdata.slot
	var eff_jmats: Vector3i = profile.resolve_effective_jewel_mats(equipped_id, equipped_gdata)
	var jmats_arr: Array[int] = [eff_jmats.x, eff_jmats.y, eff_jmats.z]

	# -------------------------------------------------------------------------
	# SECTION 1: 1. Royal Jewel Themes (6 1-Tap Metal + Gemstone Sets!)
	# -------------------------------------------------------------------------
	_restyle_paintbox_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("1. Royal Jewel Themes", _font_sans, "Metal + Gem"))

	var jpie_grid: GridContainer = GridContainer.new()
	jpie_grid.columns = 6
	jpie_grid.add_theme_constant_override("h_separation", 4)
	jpie_grid.add_theme_constant_override("v_separation", 4)
	_restyle_paintbox_vb.add_child(jpie_grid)

	for jth: Dictionary in WardrobeRestyleWidgets.ROYAL_JEWEL_THEMES:
		var jt_name: String = String(jth["name"])
		var jt_short: String = String(jth["short"])
		var jt_cols: Array = jth["colors"] as Array
		var jt_mats: Array = jth["mats"] as Array
		var jc0: Color = jt_cols[0] as Color
		var jc1: Color = jt_cols[1] as Color
		var jc2: Color = jt_cols[2] as Color
		var jm0: int = int(jt_mats[0])
		var jm1: int = int(jt_mats[1])
		var jm2: int = int(jt_mats[2])
		var is_jtheme_act: bool = (
			_colors_close(jc0, cur_pal[0])
			and _colors_close(jc1, cur_pal[1])
			and _colors_close(jc2, cur_pal[2])
			and eff_jmats == Vector3i(jm0, jm1, jm2)
		)
		var pie_cv: WardrobeRestyleWidgets.MagicThemePieCanvas = WardrobeRestyleWidgets.MagicThemePieCanvas.new()
		pie_cv.c0 = jc0
		pie_cv.c1 = jc1
		pie_cv.c2 = jc2
		pie_cv.is_active = is_jtheme_act
		var on_jpie_tap: Callable = func() -> void:
			_push_undo_snapshot()
			var next_p: PackedColorArray = PackedColorArray([jc0, jc1, jc2])
			profile.set_item_palette(equipped_id, next_p)
			profile.set_slot_palette(active_skey, next_p)
			profile.set_item_style_field(equipped_id, "jewel_mats", [jm0, jm1, jm2])
			if princess != null:
				princess.update_wardrobe_slot_palette(active_skey, next_p)
				princess.update_wardrobe_slot_jewel_mats(active_skey, Vector3i(jm0, jm1, jm2), cur_sparkle)
			_mark_dirty(true)
			_request_live_card_bake(equipped_gdata)
			_populate_active_content()
			_set_toast("%s -> %s" % [equipped_gdata.display_name, jt_name])
		jpie_grid.add_child(WardrobeRestyleWidgets.make_labeled_visual_button(
			pie_cv,
			Vector2(38, 38),
			jt_short,
			is_jtheme_act,
			_font_sans,
			"Apply %s jewel & metal set" % jt_name,
			on_jpie_tap
		))

	# -------------------------------------------------------------------------
	# SECTION 2: 2. Jewel Part & Color ([ Metal | Main Gem | Accent ] + [ Match Jewels ])
	# -------------------------------------------------------------------------
	_restyle_paintbox_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_restyle_paintbox_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("2. Jewel Part & Color", _font_sans))

	var id_l_j: String = String(equipped_id).to_lower()
	var z0_lbl: String = "Metal"
	var z1_lbl: String = "Lens Tint" if slot_enum == GarmentData.GarmentSlot.EYEWEAR else "Main Gem"
	var z2_lbl: String = "Accent"
	if slot_enum == GarmentData.GarmentSlot.NECKLACE:
		if id_l_j.contains("velvet_cameo"):
			z0_lbl = "Ribbon"
			z1_lbl = "Cameo"
			z2_lbl = "Setting"
		elif id_l_j.contains("triplestrand_pearl"):
			z0_lbl = "Pearls"
			z1_lbl = "Clasp Gem"
			z2_lbl = "Setting"
		elif id_l_j.contains("winged_heart"):
			z0_lbl = "Collar"
			z1_lbl = "Heart Gem"
			z2_lbl = "Wings"
		else:
			z0_lbl = "Chain"
			z1_lbl = "Main Gem"
			z2_lbl = "Setting"
	var ch_names: PackedStringArray = PackedStringArray([z0_lbl, z1_lbl, z2_lbl])
	var ch_row: HBoxContainer = HBoxContainer.new()
	ch_row.add_theme_constant_override("separation", 5)
	_restyle_paintbox_vb.add_child(ch_row)

	for ci: int in range(3):
		var cap_ci: int = ci
		var is_act: bool = (_active_wardrobe_color_channel == ci)
		var pill_wrap: PanelContainer = PanelContainer.new()
		pill_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pill_wrap.add_theme_stylebox_override(
			"panel",
			RoyalAtelierThemeBuilder.make_glass_box(
				RoyalAtelierThemeBuilder.GLASS_PILL_ACT_BG if is_act else RoyalAtelierThemeBuilder.GLASS_PILL_IDLE_BG,
				RoyalAtelierThemeBuilder.GLASS_PILL_ACT_BORDER if is_act else RoyalAtelierThemeBuilder.GLASS_CARD_BORDER,
				1,
				14,
				6.0,
				3.0
			)
		)
		ch_row.add_child(pill_wrap)

		var phb: HBoxContainer = HBoxContainer.new()
		phb.add_theme_constant_override("separation", 4)
		pill_wrap.add_child(phb)

		var dot_panel: Panel = Panel.new()
		dot_panel.custom_minimum_size = Vector2(15, 15)
		dot_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var dot_st: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(cur_pal[ci], Color(1, 1, 1, 0.72), 1, 8, 0.0, 0.0)
		dot_panel.add_theme_stylebox_override("panel", dot_st)
		_picker_core_styles["wpal_%d" % ci] = dot_st
		phb.add_child(dot_panel)

		var cpb: ColorPickerButton = ColorPickerButton.new()
		cpb.set_anchors_preset(Control.PRESET_FULL_RECT)
		cpb.flat = true
		cpb.edit_alpha = false
		cpb.color = cur_pal[ci]
		cpb.modulate = Color(1, 1, 1, 0.01)
		cpb.tooltip_text = "Pick any custom %s color" % ch_names[ci]
		cpb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		cpb.popup_closed.connect(func() -> void:
			_request_live_card_bake(equipped_gdata)
			_populate_active_content()
		, CONNECT_DEFERRED)
		cpb.color_changed.connect(func(c: Color) -> void:
			if _suppress_callbacks:
				return
			var p: PackedColorArray = profile.get_item_palette(equipped_id, equipped_gdata.default_palette)
			p[cap_ci] = c
			apply_piece_palette.call(p, false)
		)
		dot_panel.add_child(cpb)
		_pickers["wpal_%d" % ci] = cpb

		var ch_btn: Button = Button.new()
		ch_btn.text = ch_names[ci]
		ch_btn.flat = true
		ch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ch_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if _font_sans != null:
			ch_btn.add_theme_font_override("font", _font_sans)
		ch_btn.add_theme_font_size_override("font_size", 11)
		ch_btn.add_theme_color_override("font_color", COL_GOLD_TEXT if is_act else COL_IVORY_TEXT)
		ch_btn.add_theme_color_override("font_hover_color", COL_GOLD_TEXT)
		ch_btn.pressed.connect(func() -> void:
			_active_wardrobe_color_channel = cap_ci
			_populate_active_content()
		)
		phb.add_child(ch_btn)

	var match_jw_btn: Button = Button.new()
	match_jw_btn.text = "Match All"
	match_jw_btn.custom_minimum_size = Vector2(0, 26)
	match_jw_btn.tooltip_text = "Copy these metal & gem colors + finishes across all equipped jewelry!"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(match_jw_btn, false, _font_sans, 11, true)
	match_jw_btn.pressed.connect(func() -> void:
		_push_undo_snapshot()
		var src_p: PackedColorArray = profile.get_item_palette(equipped_id, equipped_gdata.default_palette)
		var src_jm: Array[int] = [eff_jmats.x, eff_jmats.y, eff_jmats.z]
		for sk_j: String in GarmentData.SLOT_KEYS:
			var sl_j: GarmentData.GarmentSlot = GarmentData.key_to_slot(sk_j)
			if not GarmentData.is_jewelry_slot(sl_j):
				continue
			var eq_j_id: StringName = profile.get_equipped_item(sk_j)
			if not eq_j_id.is_empty() and eq_j_id != &"none":
				profile.set_item_palette(eq_j_id, src_p)
				profile.set_slot_palette(sk_j, src_p)
				profile.set_item_style_field(eq_j_id, "jewel_mats", src_jm)
				if eq_j_id != equipped_id:
					_live_card_cache.erase(eq_j_id)
				if princess != null:
					princess.update_wardrobe_slot_palette(sk_j, src_p)
					princess.update_wardrobe_slot_jewel_mats(sk_j, eff_jmats, profile.resolve_item_sparkle(eq_j_id))
		_mark_dirty(true)
		_request_live_card_bake(equipped_gdata)
		_populate_active_content()
		_set_toast("Matched all equipped jewelry to %s!" % equipped_gdata.display_name)
	)
	ch_row.add_child(match_jw_btn)

	# Precious Metal & Gemstone Swatch Dots + Custom Wheel
	var dot_flow: HFlowContainer = _make_dot_flow()
	_restyle_paintbox_vb.add_child(dot_flow)
	var act_col: Color = cur_pal[_active_wardrobe_color_channel]
	for jsw: Dictionary in WardrobeRestyleWidgets.JEWEL_SWATCHES:
		var jc_s: Color = jsw["color"] as Color
		var jn_s: String = String(jsw["name"])
		var is_jmatch: bool = _colors_close(jc_s, act_col)
		var on_jdye: Callable = func() -> void:
			_push_undo_snapshot()
			var p: PackedColorArray = profile.get_item_palette(equipped_id, equipped_gdata.default_palette)
			p[_active_wardrobe_color_channel] = jc_s
			apply_piece_palette.call(p, true)
		dot_flow.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(
			jc_s,
			jc_s,
			false,
			is_jmatch,
			"%s (%s)" % [jn_s, ch_names[_active_wardrobe_color_channel]],
			on_jdye,
			28
		))

	var on_cust_jdye: Callable = func(c: Color) -> void:
		if _suppress_callbacks:
			return
		var p: PackedColorArray = profile.get_item_palette(equipped_id, equipped_gdata.default_palette)
		p[_active_wardrobe_color_channel] = c
		apply_piece_palette.call(p, false)
	var cust_jinfo: Dictionary = RoyalAtelierThemeBuilder.make_custom_color_dot(
		act_col,
		"Custom %s Color" % ch_names[_active_wardrobe_color_channel],
		on_cust_jdye,
		28
	)
	var jwheel_picker: ColorPickerButton = cust_jinfo["picker"] as ColorPickerButton
	jwheel_picker.popup_closed.connect(func() -> void:
		_request_live_card_bake(equipped_gdata)
		_populate_active_content()
	, CONNECT_DEFERRED)
	dot_flow.add_child(cust_jinfo["wrap"] as Control)
	_pickers["wpal_active_wheel"] = jwheel_picker

	# -------------------------------------------------------------------------
	# SECTION 3: 3. Material Finish (5 Tactile Jewel Orbs + Placement + Sparkle!)
	# -------------------------------------------------------------------------
	_restyle_paintbox_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_restyle_paintbox_vb.add_child(RoyalAtelierThemeBuilder.make_section_header(
		"3. Material Finish",
		_font_sans,
		"For: %s" % ch_names[_active_wardrobe_color_channel]
	))

	var forb_grid: GridContainer = GridContainer.new()
	forb_grid.columns = 5
	forb_grid.add_theme_constant_override("h_separation", 5)
	forb_grid.add_theme_constant_override("v_separation", 4)
	_restyle_paintbox_vb.add_child(forb_grid)

	var act_fin_id: int = jmats_arr[_active_wardrobe_color_channel]
	for jf: Dictionary in WardrobeRestyleWidgets.JEWEL_FINISH_OPTIONS:
		var fin_id: int = int(jf["id"])
		var fin_lbl: String = String(jf["label"])
		var fin_short: String = String(jf["short"])
		var is_fin_act: bool = (act_fin_id == fin_id)
		var jorb_cv: WardrobeRestyleWidgets.JewelFinishOrbCanvas = WardrobeRestyleWidgets.JewelFinishOrbCanvas.new()
		jorb_cv.finish_id = fin_id
		jorb_cv.tint_col = act_col
		jorb_cv.is_active = is_fin_act
		var on_fin_tap: Callable = func() -> void:
			_push_undo_snapshot()
			profile.set_item_jewel_channel_mat(equipped_id, _active_wardrobe_color_channel, fin_id, equipped_gdata)
			var upd_jm: Vector3i = profile.resolve_effective_jewel_mats(equipped_id, equipped_gdata)
			if princess != null:
				princess.update_wardrobe_slot_jewel_mats(active_skey, upd_jm, cur_sparkle)
			_mark_dirty(true)
			_request_live_card_bake(equipped_gdata)
			_populate_active_content()
			_set_toast("%s (%s) -> %s" % [equipped_gdata.display_name, ch_names[_active_wardrobe_color_channel], fin_lbl])
		forb_grid.add_child(WardrobeRestyleWidgets.make_labeled_visual_button(
			jorb_cv,
			Vector2(42, 42),
			fin_short,
			is_fin_act,
			_font_sans,
			"%s finish on %s" % [fin_lbl, ch_names[_active_wardrobe_color_channel]],
			on_fin_tap
		))

	# Inline Placement / Side Row + [ ✦ Sparkle ] Pill
	var jfx_row: HBoxContainer = HBoxContainer.new()
	jfx_row.add_theme_constant_override("separation", 5)
	_restyle_paintbox_vb.add_child(jfx_row)

	if GarmentData.is_bilateral_slot(slot_enum):
		var cur_side_j: int = profile.earring_side if slot_enum == GarmentData.GarmentSlot.EARRINGS else (profile.bracelet_side if slot_enum == GarmentData.GarmentSlot.BRACELETS else profile.ring_hand)
		var s_lbl: Label = Label.new()
		s_lbl.text = "Side:"
		_apply_sans(s_lbl, 11, COL_MUTED_TEXT)
		jfx_row.add_child(s_lbl)
		for sidx_j: int in range(3):
			var cap_sj: int = sidx_j
			var sb_j: Button = Button.new()
			sb_j.text = "Pair" if sidx_j == 0 else ("Left" if sidx_j == 1 else "Right")
			sb_j.custom_minimum_size = Vector2(46, 26)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(sb_j, cur_side_j == sidx_j, _font_sans, 11)
			sb_j.pressed.connect(func() -> void:
				_push_undo_snapshot()
				if slot_enum == GarmentData.GarmentSlot.EARRINGS:
					profile.earring_side = cap_sj
				elif slot_enum == GarmentData.GarmentSlot.BRACELETS:
					profile.bracelet_side = cap_sj
				else:
					profile.ring_hand = cap_sj
				_mark_dirty(true)
				_apply_profile_to_princess(true)
				_populate_active_content()
			)
			jfx_row.add_child(sb_j)
	elif slot_enum == GarmentData.GarmentSlot.EYEWEAR:
		for pair_e: Array in [["On Eyes", false], ["Perched", true]]:
			var pv_e: bool = bool(pair_e[1])
			var eb_j: Button = Button.new()
			eb_j.text = String(pair_e[0])
			eb_j.custom_minimum_size = Vector2(64, 26)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(eb_j, profile.eyewear_perched == pv_e, _font_sans, 11)
			eb_j.pressed.connect(func() -> void:
				_push_undo_snapshot()
				profile.eyewear_perched = pv_e
				_mark_dirty(true)
				_apply_profile_to_princess(false)
				_populate_active_content()
			)
			jfx_row.add_child(eb_j)

	var jspacer: Control = Control.new()
	jspacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	jfx_row.add_child(jspacer)

	var jspk_btn: Button = Button.new()
	jspk_btn.text = "✦ Sparkle: ON" if cur_sparkle else "✦ Sparkle"
	jspk_btn.custom_minimum_size = Vector2(106, 26)
	jspk_btn.tooltip_text = "Add twinkling diamond starlight glints to this jewel!"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(jspk_btn, cur_sparkle, _font_sans, 11)
	jspk_btn.pressed.connect(func() -> void:
		_push_undo_snapshot()
		var next_jspk: bool = not cur_sparkle
		profile.set_item_style_field(equipped_id, "sparkle", next_jspk)
		if princess != null:
			princess.update_wardrobe_slot_jewel_mats(active_skey, eff_jmats, next_jspk)
		_mark_dirty(true)
		_request_live_card_bake(equipped_gdata)
		_populate_active_content()
		_set_toast("✦ Jewel Sparkle %s!" % ("ON" if next_jspk else "OFF"))
	)
	jfx_row.add_child(jspk_btn)


func _on_magic_remix_piece(active_skey: String, equipped_gdata: GarmentData) -> void:
	if profile == null or equipped_gdata == null:
		return
	_push_undo_snapshot()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()

	if GarmentData.is_jewelry_slot(equipped_gdata.slot):
		var jth: Dictionary = WardrobeRestyleWidgets.ROYAL_JEWEL_THEMES[
			rng.randi_range(0, WardrobeRestyleWidgets.ROYAL_JEWEL_THEMES.size() - 1)
		]
		var jt_cols: Array = jth["colors"] as Array
		var j_pal: PackedColorArray = PackedColorArray([
			jt_cols[0] as Color,
			jt_cols[1] as Color,
			jt_cols[2] as Color,
		])
		var gem_fin: int = [1, 2, 3, 4][rng.randi_range(0, 3)]
		var acc_fin: int = [0, 1, 2][rng.randi_range(0, 2)]
		var j_spk: bool = (rng.randf() < 0.65)
		profile.set_item_palette(equipped_gdata.id, j_pal)
		profile.set_slot_palette(active_skey, j_pal)
		profile.set_item_style(equipped_gdata.id, {
			"sparkle": j_spk,
			"jewel_mats": [0, gem_fin, acc_fin],
		})
		_mark_dirty(true)
		_apply_profile_to_princess(false)
		_request_live_card_bake(equipped_gdata)
		_populate_active_content()
		var fin_names: PackedStringArray = PackedStringArray(["Metal", "Gem", "Pearl", "Opal", "Enamel"])
		_set_toast("✦ Magic Jewel Remix: %s + %s!" % [String(jth["name"]), fin_names[gem_fin]])
		return

	var mth: Dictionary = WardrobeRestyleWidgets.MAGIC_COLOR_THEMES[
		rng.randi_range(0, WardrobeRestyleWidgets.MAGIC_COLOR_THEMES.size() - 1)
	]
	var t_cols: Array = mth["colors"] as Array
	var new_pal: PackedColorArray = PackedColorArray([
		t_cols[0] as Color,
		t_cols[1] as Color,
		t_cols[2] as Color,
	])

	var cf: Dictionary = WardrobeRestyleWidgets.CLOTH_FEEL_OPTIONS[
		rng.randi_range(0, WardrobeRestyleWidgets.CLOTH_FEEL_OPTIONS.size() - 1)
	]
	var fp: Dictionary = WardrobeRestyleWidgets.FUN_PATTERN_OPTIONS[
		rng.randi_range(0, WardrobeRestyleWidgets.FUN_PATTERN_OPTIONS.size() - 1)
	]
	var fab_id: int = int(cf["id"])
	var pat_id: int = int(fp["id"])
	var sc_idx: int = rng.randi_range(0, 2)
	var spk: bool = (rng.randf() < 0.45)

	profile.set_item_palette(equipped_gdata.id, new_pal)
	profile.set_slot_palette(active_skey, new_pal)
	profile.set_item_style(equipped_gdata.id, {
		"fabric": fab_id,
		"pattern": pat_id,
		"scale": sc_idx,
		"sparkle": spk,
	})

	_mark_dirty(true)
	_apply_profile_to_princess(false)
	_request_live_card_bake(equipped_gdata)
	_populate_active_content()
	_set_toast("✦ Magic Remix: %s + %s + %s!" % [String(mth["name"]), String(cf["label"]), String(fp["label"])])


func _build_wardrobe_base_undergarment_view() -> void:
	_sync_base_lingerie_auto_peek()
	var sub_hb: HBoxContainer = HBoxContainer.new()
	sub_hb.add_theme_constant_override("separation", 6)
	_wardrobe_Host.add_child(sub_hb)
	for ui: int in range(2):
		var cap_ui: int = ui
		var ub: Button = Button.new()
		ub.text = "Upper Lingerie" if ui == 0 else "Lower Lingerie"
		ub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ub.custom_minimum_size = Vector2(0, 28)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(ub, _under_sub == ui, _font_sans, 11)
		ub.pressed.connect(func() -> void:
			_under_sub = cap_ui
			_populate_active_content()
			_sync_ui_from_profile()
		)
		sub_hb.add_child(ub)

	var peek_outer_btn: Button = Button.new()
	peek_outer_btn.text = "Outer: ON" if _base_show_outer_clothes else "Outer: Hidden"
	peek_outer_btn.custom_minimum_size = Vector2(96, 28)
	peek_outer_btn.tooltip_text = "Temporarily hide or show outer clothes while choosing Base Lingerie"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(peek_outer_btn, _base_show_outer_clothes, _font_sans, 11, not _base_show_outer_clothes)
	peek_outer_btn.pressed.connect(func() -> void:
		_base_show_outer_clothes = not _base_show_outer_clothes
		_sync_base_lingerie_auto_peek()
		_populate_active_content()
		_sync_ui_from_profile()
	)
	sub_hb.add_child(peek_outer_btn)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_wardrobe_Host.add_child(scroll)

	var g: GridContainer = _make_card_grid(3)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(g)

	if _under_sub == 0:
		for st: Dictionary in UNDER_TOP_STYLES:
			var idx: int = int(st["idx"])
			var png_top: String = "__NONE__" if idx < 0 else ("under_top_%d.png" % idx)
			var ucard: Control = _make_portrait_card(String(st["label"]), png_top, "under_top", idx, func() -> void:
				_push_undo_snapshot()
				profile.under_top_style = idx
				_mark_dirty(true)
				_apply_profile_to_princess(false)
				_populate_active_content()
				_sync_ui_from_profile()
			)
			if idx >= 0:
				ucard.add_child(OutfitTiers.make_badge("base", _font_sans))
			g.add_child(ucard)
	else:
		for st: Dictionary in UNDER_BOTTOM_STYLES:
			var idx: int = int(st["idx"])
			var png_bot: String = "__NONE__" if idx < 0 else ("under_bot_%d.png" % idx)
			var ucard: Control = _make_portrait_card(String(st["label"]), png_bot, "under_bot", idx, func() -> void:
				_push_undo_snapshot()
				profile.under_bottom_style = idx
				_mark_dirty(true)
				_apply_profile_to_princess(false)
				_populate_active_content()
				_sync_ui_from_profile()
			)
			if idx >= 0:
				ucard.add_child(OutfitTiers.make_badge("base", _font_sans))
			g.add_child(ucard)

	var edit_bot_colors: bool = (_under_sub == 1 and not profile.match_bottom_to_top)
	var cur_prim_c: Color = profile.under_bottom_primary if edit_bot_colors else profile.under_top_primary
	var cur_trim_c: Color = profile.under_bottom_trim if edit_bot_colors else profile.under_top_trim

	_wardrobe_Host.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_wardrobe_Host.add_child(RoyalAtelierThemeBuilder.make_section_header("Base Fabric & Lace Colors", _font_sans))
	var flow: HFlowContainer = _make_dot_flow()
	_wardrobe_Host.add_child(flow)
	for preset: Dictionary in UNDER_COLOR_PRESETS:
		var pc_c: Color = preset["prim"] as Color
		var tc_c: Color = preset["trim"] as Color
		var is_sel: bool = _colors_close(pc_c, cur_prim_c) and _colors_close(tc_c, cur_trim_c)
		flow.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(
			pc_c, tc_c, true, is_sel, String(preset["name"]),
			func() -> void:
				_push_undo_snapshot()
				if edit_bot_colors:
					profile.under_bottom_primary = pc_c
					profile.under_bottom_trim = tc_c
				else:
					profile.under_top_primary = pc_c
					profile.under_top_trim = tc_c
					if profile.match_bottom_to_top:
						profile.under_bottom_primary = pc_c
						profile.under_bottom_trim = tc_c
				_mark_dirty(true)
				_apply_profile_to_princess(false)
				_populate_active_content()
				_sync_ui_from_profile()
		))

	var phb: HBoxContainer = HBoxContainer.new()
	phb.add_theme_constant_override("separation", 10)
	_wardrobe_Host.add_child(phb)
	var prim_key: String = "under_bottom_primary" if edit_bot_colors else "under_top_primary"
	var trim_key: String = "under_bottom_trim" if edit_bot_colors else "under_top_trim"
	_add_inline_custom_dot(phb, prim_key, "Fabric", cur_prim_c, func(c: Color) -> void:
		if edit_bot_colors:
			profile.under_bottom_primary = c
		else:
			profile.under_top_primary = c
			if profile.match_bottom_to_top:
				profile.under_bottom_primary = c
		_mark_dirty(true)
		_apply_profile_to_princess(false)
	)
	_add_inline_custom_dot(phb, trim_key, "Lace", cur_trim_c, func(c: Color) -> void:
		if edit_bot_colors:
			profile.under_bottom_trim = c
		else:
			profile.under_top_trim = c
			if profile.match_bottom_to_top:
				profile.under_bottom_trim = c
		_mark_dirty(true)
		_apply_profile_to_princess(false)
	)
	_match_under_check = _make_glass_check("Match Bottom")
	_match_under_check.toggled.connect(func(pressed: bool) -> void:
		if not _suppress_callbacks:
			_push_undo_snapshot()
			profile.match_bottom_to_top = pressed
			if pressed:
				profile.under_bottom_primary = profile.under_top_primary
				profile.under_bottom_trim = profile.under_top_trim
			_mark_dirty(true)
			_apply_profile_to_princess(false)
			_populate_active_content()
			_sync_ui_from_profile()
	)
	phb.add_child(_match_under_check)


func _make_paperdoll_tile(
	short_label: String,
	thumb: Texture2D,
	is_equipped: bool,
	is_selected: bool,
	tip: String,
	slot_key: String,
	on_click: Callable
) -> Control:
	var wrap: Control = Control.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.custom_minimum_size = Vector2(0, 64)

	var bg: Panel = Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(
			RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BG if is_selected else RoyalAtelierThemeBuilder.GLASS_CARD_BG,
			RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BORDER if is_selected else RoyalAtelierThemeBuilder.GLASS_CARD_BORDER,
			2 if is_selected else 1,
			8,
			0.0,
			0.0
		)
	)
	wrap.add_child(bg)

	if thumb != null:
		var tr: TextureRect = TextureRect.new()
		tr.texture = thumb
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 4.0 if is_equipped else 7.0
		tr.offset_top = 3.0 if is_equipped else 5.0
		tr.offset_right = -4.0 if is_equipped else -7.0
		tr.offset_bottom = -17.0
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.modulate = Color.WHITE if is_equipped else (Color(1.0, 0.96, 0.84, 0.94) if is_selected else Color(0.95, 0.88, 0.72, 0.68))
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrap.add_child(tr)
		_paperdoll_tile_tex_rects[slot_key] = tr

	if is_equipped:
		var dot: Panel = Panel.new()
		dot.anchor_left = 1.0
		dot.anchor_right = 1.0
		dot.offset_left = -9.0
		dot.offset_top = 4.0
		dot.offset_right = -4.0
		dot.offset_bottom = 9.0
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.add_theme_stylebox_override(
			"panel",
			RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, Color(0, 0, 0, 0), 0, 3, 0.0, 0.0)
		)
		wrap.add_child(dot)

	var lbl: Label = Label.new()
	lbl.text = short_label
	lbl.anchor_left = 0.0
	lbl.anchor_top = 1.0
	lbl.anchor_right = 1.0
	lbl.anchor_bottom = 1.0
	lbl.offset_top = -17.0
	lbl.offset_bottom = -2.0
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_sans(lbl, 10, COL_GOLD_TEXT if is_selected else (COL_IVORY_TEXT if is_equipped else COL_MUTED_TEXT))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(lbl)

	var hit: Button = Button.new()
	hit.set_anchors_preset(Control.PRESET_FULL_RECT)
	hit.flat = true
	hit.tooltip_text = tip
	hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var hov_st: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(Color(1, 1, 1, 0.07), RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 8, 0.0, 0.0)
	hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	hit.add_theme_stylebox_override("hover", hov_st)
	hit.add_theme_stylebox_override("pressed", hov_st)
	hit.add_theme_stylebox_override("focus", hov_st)
	hit.pressed.connect(on_click)
	wrap.add_child(hit)
	return wrap


func _make_boutique_wardrobe_card(
	item_id: StringName,
	title: String,
	tex: Texture2D,
	selected: bool,
	on_click: Callable
) -> Control:
	var card: Control = Control.new()
	card.custom_minimum_size = Vector2(0, 146)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var bg: Panel = Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(
			Color(0.24, 0.16, 0.30, 0.90) if selected else Color(0.17, 0.11, 0.22, 0.84),
			RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BORDER if selected else RoyalAtelierThemeBuilder.GLASS_CARD_BORDER,
			2 if selected else 1,
			10,
			0.0,
			0.0
		)
	)
	card.add_child(bg)

	# Warm Boutique Showcase Spotlight Cushion behind the transparent Anime Sticker
	var glow_pad: Panel = Panel.new()
	glow_pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	glow_pad.offset_left = 6.0
	glow_pad.offset_top = 6.0
	glow_pad.offset_right = -6.0
	glow_pad.offset_bottom = -28.0
	glow_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow_pad.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(
			Color(0.32, 0.21, 0.38, 0.42) if selected else Color(0.25, 0.17, 0.31, 0.30),
			Color(1.0, 0.92, 0.72, 0.12 if selected else 0.05),
			1,
			7,
			0.0,
			0.0
		)
	)
	card.add_child(glow_pad)

	if tex != null:
		var tr: TextureRect = TextureRect.new()
		tr.texture = tex
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 5.0
		tr.offset_top = 4.0
		tr.offset_right = -5.0
		tr.offset_bottom = -26.0
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(tr)
		_wardrobe_card_tex_rects[item_id] = tr

	var item_tier: String = OutfitTiers.tier_of(String(item_id))
	if not item_tier.is_empty():
		card.add_child(OutfitTiers.make_badge(item_tier, _font_sans))
		var lock_mark: Control = OutfitTiers.make_lock_mark_if_needed(item_tier, get_node_or_null("/root/SaveManager"), _font_sans)
		if lock_mark != null:
			card.add_child(lock_mark)

	if selected:
		var badge: PanelContainer = PanelContainer.new()
		badge.anchor_left = 0.5
		badge.anchor_right = 0.5
		badge.anchor_top = 1.0
		badge.anchor_bottom = 1.0
		badge.offset_left = -52.0
		badge.offset_right = 52.0
		badge.offset_top = -46.0
		badge.offset_bottom = -27.0
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_theme_stylebox_override(
			"panel",
			RoyalAtelierThemeBuilder.make_glass_box(
				Color(0.56, 0.40, 0.14, 0.95),
				RoyalAtelierThemeBuilder.GLASS_GOLD_LINE,
				1,
				9,
				6.0,
				1.0
			)
		)
		card.add_child(badge)

		var blbl: Label = Label.new()
		blbl.text = "✦ Customize Look"
		blbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		blbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_apply_sans(blbl, 9, Color(1.0, 0.97, 0.88, 1.0))
		blbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(blbl)

	var cap_bg: Panel = Panel.new()
	cap_bg.anchor_left = 0.0
	cap_bg.anchor_right = 1.0
	cap_bg.anchor_top = 1.0
	cap_bg.anchor_bottom = 1.0
	cap_bg.offset_left = 2.0
	cap_bg.offset_right = -2.0
	cap_bg.offset_top = -25.0
	cap_bg.offset_bottom = -2.0
	cap_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_bg.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(Color(0.08, 0.05, 0.11, 0.86), Color(0, 0, 0, 0), 0, 7, 0.0, 0.0)
	)
	card.add_child(cap_bg)

	var lbl: Label = Label.new()
	lbl.text = title
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.offset_left = 5.0
	lbl.offset_right = -5.0
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_apply_sans(lbl, 11, COL_GOLD_TEXT if selected else COL_IVORY_TEXT)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_bg.add_child(lbl)

	var hit: Button = Button.new()
	hit.set_anchors_preset(Control.PRESET_FULL_RECT)
	hit.flat = true
	hit.tooltip_text = title
	hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var hov_st: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(Color(1, 1, 1, 0.07), RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 10, 0.0, 0.0)
	hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	hit.add_theme_stylebox_override("hover", hov_st)
	hit.add_theme_stylebox_override("pressed", hov_st)
	hit.add_theme_stylebox_override("focus", hov_st)
	hit.pressed.connect(on_click)
	card.add_child(hit)
	return card


func _make_glass_item_card(title: String, tex: Texture2D, selected: bool, on_click: Callable) -> Control:
	var card: Control = Control.new()
	card.custom_minimum_size = Vector2(0, 102)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var bg: Panel = Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(
			RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BG if selected else RoyalAtelierThemeBuilder.GLASS_CARD_BG,
			RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BORDER if selected else RoyalAtelierThemeBuilder.GLASS_CARD_BORDER,
			2 if selected else 1,
			8,
			0.0,
			0.0
		)
	)
	card.add_child(bg)

	if tex != null:
		var tr: TextureRect = TextureRect.new()
		tr.texture = tex
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 6.0
		tr.offset_top = 5.0
		tr.offset_right = -6.0
		tr.offset_bottom = -23.0
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(tr)

	var cap_bg: ColorRect = ColorRect.new()
	cap_bg.color = Color(0.07, 0.04, 0.09, 0.78)
	cap_bg.anchor_left = 0.0
	cap_bg.anchor_right = 1.0
	cap_bg.anchor_top = 1.0
	cap_bg.anchor_bottom = 1.0
	cap_bg.offset_left = 2.0
	cap_bg.offset_right = -2.0
	cap_bg.offset_top = -22.0
	cap_bg.offset_bottom = -2.0
	cap_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(cap_bg)

	var lbl: Label = Label.new()
	lbl.text = title
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.offset_left = 4.0
	lbl.offset_right = -4.0
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_apply_sans(lbl, 11, COL_GOLD_TEXT if selected else COL_IVORY_TEXT)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_bg.add_child(lbl)

	var hit: Button = Button.new()
	hit.set_anchors_preset(Control.PRESET_FULL_RECT)
	hit.flat = true
	hit.tooltip_text = title
	hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var hov_st: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(Color(1, 1, 1, 0.07), RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 8, 0.0, 0.0)
	hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	hit.add_theme_stylebox_override("hover", hov_st)
	hit.add_theme_stylebox_override("pressed", hov_st)
	hit.add_theme_stylebox_override("focus", hov_st)
	hit.pressed.connect(on_click)
	card.add_child(hit)
	return card


# -----------------------------------------------------------------------------
# MODE 0: PERSONA — Body & Skin | Face | Eyes | Hair & Makeup
# -----------------------------------------------------------------------------
func _build_persona_body_and_skin() -> void:
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Body Archetypes", _font_sans, "Starter Bases"))
	var g: GridContainer = _make_card_grid(3)
	_content_vb.add_child(g)
	for i: int in range(BODY_PRESETS.size()):
		var bp: Dictionary = BODY_PRESETS[i]
		var cap_bp: Dictionary = bp
		var cap_i: int = i
		g.add_child(_make_portrait_card(String(bp["label"]), "body_%d.png" % i, "body", cap_i, func() -> void:
			_push_undo_snapshot()
			profile.height_meters = float(cap_bp["h"])
			profile.stocky_slender = float(cap_bp["s"])
			profile.muscle_mass = float(cap_bp["m"])
			profile.fat_mass = float(cap_bp["f"])
			profile.inseam_ratio = 0.0
			for mn_b: String in PrincessProfile.CANONICAL_MORPH_NAMES:
				if mn_b.begins_with("Body_"):
					profile.set_morph(mn_b, 0.0)
			_mark_dirty(true)
			_apply_profile_to_princess(false)
			_sync_ui_from_profile()
			set_camera_preset("full")
		))

	# Stage View Angle & Manual 1-Click Mannequin Peek Helper Row
	var view_hb: HBoxContainer = HBoxContainer.new()
	view_hb.add_theme_constant_override("separation", 5)
	_content_vb.add_child(view_hb)
	for ap: Array in [["Front", 180.0], ["3/4", 202.0], ["Side", 248.0]]:
		var target_y: float = float(ap[1])
		var ab: Button = Button.new()
		ab.text = String(ap[0])
		ab.custom_minimum_size = Vector2(52, 26)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(ab, false, _font_sans, 11)
		ab.pressed.connect(func() -> void:
			_manual_orbited = false
			_turntable_yaw_target = target_y
			set_camera_preset("full")
		)
		view_hb.add_child(ab)

	_mannequin_peek_btn = Button.new()
	_mannequin_peek_btn.text = "Mannequin Peek: ON" if _mannequin_peek_active else "Mannequin Peek: OFF"
	_mannequin_peek_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mannequin_peek_btn.custom_minimum_size = Vector2(0, 26)
	_mannequin_peek_btn.tooltip_text = "Manual 1-click toggle to hide outer Wardrobe garments while sculpting body handles"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_mannequin_peek_btn, _mannequin_peek_active, _font_sans, 11)
	_mannequin_peek_btn.pressed.connect(func() -> void: set_mannequin_peek_enabled(not _mannequin_peek_active))
	view_hb.add_child(_mannequin_peek_btn)

	_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Live Tailoring & Quick Reset", _font_sans, "Drag 3D Handles • ↺ Reset"))

	var table_vb: VBoxContainer = VBoxContainer.new()
	table_vb.add_theme_constant_override("separation", 3)
	_content_vb.add_child(table_vb)

	_body_readout_rows.clear()
	var row_btns: Array[Button] = []
	for p_key: String in BODY_READOUT_ORDER:
		var spec: Dictionary = BODY_HANDLE_SPECS[p_key] as Dictionary
		var row_hb: HBoxContainer = HBoxContainer.new()
		row_hb.add_theme_constant_override("separation", 4)
		table_vb.add_child(row_hb)

		var focus_btn: Button = Button.new()
		focus_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		focus_btn.custom_minimum_size = Vector2(0, 23)
		focus_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		focus_btn.tooltip_text = "Click to highlight %s handle on 3D stage (Left/Right keys nudge by step)" % String(spec["label"])
		RoyalAtelierThemeBuilder.apply_glass_pill_button(focus_btn, _focused_body_param == p_key, _font_sans, 11)
		row_hb.add_child(focus_btn)
		row_btns.append(focus_btn)

		var inner_hb: HBoxContainer = HBoxContainer.new()
		inner_hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		inner_hb.offset_left = 8.0
		inner_hb.offset_right = -8.0
		inner_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_btn.add_child(inner_hb)

		var kl: Label = Label.new()
		kl.text = String(spec["label"])
		kl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		kl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_apply_sans(kl, 11, COL_IVORY_TEXT)
		inner_hb.add_child(kl)

		var vl: Label = Label.new()
		vl.text = "Default"
		vl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		vl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_apply_sans(vl, 11, COL_GOLD_TEXT)
		inner_hb.add_child(vl)

		var rst_btn: Button = Button.new()
		rst_btn.text = "↺"
		rst_btn.custom_minimum_size = Vector2(26, 23)
		rst_btn.tooltip_text = "Reset %s to neutral default" % String(spec["label"])
		RoyalAtelierThemeBuilder.apply_glass_pill_button(rst_btn, false, _font_sans, 11)
		row_hb.add_child(rst_btn)

		var cap_key: String = p_key
		focus_btn.pressed.connect(func() -> void: focus_body_handle_param(cap_key, true))
		focus_btn.focus_entered.connect(func() -> void: focus_body_handle_param(cap_key, false))
		focus_btn.gui_input.connect(func(ev: InputEvent) -> void: _on_body_readout_row_gui_input(ev, cap_key, focus_btn))
		rst_btn.pressed.connect(func() -> void: reset_single_body_param(cap_key))

		_body_readout_rows[p_key] = {
			"row_btn": focus_btn,
			"key_lbl": kl,
			"val_lbl": vl,
			"reset_btn": rst_btn,
		}

	for ri: int in range(row_btns.size()):
		if ri > 0:
			row_btns[ri].focus_neighbor_top = row_btns[ri - 1].get_path()
		if ri + 1 < row_btns.size():
			row_btns[ri].focus_neighbor_bottom = row_btns[ri + 1].get_path()
		var rst_b: Button = (_body_readout_rows[BODY_READOUT_ORDER[ri]] as Dictionary)["reset_btn"] as Button
		row_btns[ri].focus_neighbor_right = rst_b.get_path()
		rst_b.focus_neighbor_left = row_btns[ri].get_path()

	_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
	_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Skin Tone", _font_sans))
	var skin_flow: HFlowContainer = _make_dot_flow()
	_content_vb.add_child(skin_flow)
	for sw: Dictionary in SKIN_SWATCHES:
		var sc: Color = sw["color"] as Color
		var is_sel: bool = _colors_close(sc, profile.skin_color)
		skin_flow.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(
			sc, sc, false, is_sel, String(sw["name"]),
			func() -> void:
				_push_undo_snapshot()
				profile.skin_color = sc
				_mark_dirty(true)
				_apply_profile_to_princess(false)
				_populate_active_content()
				_sync_ui_from_profile()
		))
	_add_flow_custom_dot(skin_flow, "skin_color", "Custom Skin Tone", profile.skin_color, func(c: Color) -> void:
		profile.skin_color = c
		_mark_dirty(true)
		_apply_profile_to_princess(false)
	)
	_refresh_body_readouts_and_tone_pad()


func _build_persona_face() -> void:
	if _persona_sub == 0:
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Jawline Silhouette", _font_sans))
		var g: GridContainer = _make_card_grid(3)
		_content_vb.add_child(g)
		for i: int in range(JAW_PRESETS.size()):
			var jp: Dictionary = JAW_PRESETS[i]
			var jid: StringName = jp["id"] as StringName
			g.add_child(_make_portrait_card(String(jp["label"]), "jaw_%d.png" % i, "jaw", jid, func() -> void:
				_push_undo_snapshot()
				profile.jaw_shape = jid
				_mark_dirty(true)
				_refresh_card_group("jaw", jid)
				_apply_profile_to_princess(false)
			))
	elif _persona_sub == 1:
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Nose Style", _font_sans))
		var g: GridContainer = _make_card_grid(3)
		_content_vb.add_child(g)
		for ns: Dictionary in NOSE_STYLES:
			var idx: int = int(ns["idx"])
			var cap_ns: Dictionary = ns
			g.add_child(_make_portrait_card(String(ns["label"]), "nose_%d.png" % idx, "nose", idx, func() -> void:
				_push_undo_snapshot()
				profile.nose_style = idx
				profile.set_morph("Nose_Petite", float(cap_ns["petite"]))
				profile.set_morph("Nose_Bridge", float(cap_ns["bridge"]))
				profile.set_morph("Nose_Upturned", float(cap_ns["upturned"]))
				profile.set_morph("Nose_Aquiline", float(cap_ns["aquiline"]))
				profile.set_morph("Nose_Width", float(cap_ns["width"]))
				_mark_dirty(true)
				_sync_ui_from_profile()
				_apply_profile_to_princess(false)
			))

		_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
		var angle_hb: HBoxContainer = HBoxContainer.new()
		angle_hb.add_theme_constant_override("separation", 6)
		_content_vb.add_child(angle_hb)
		var albl: Label = Label.new()
		albl.text = "View Angle:"
		_apply_sans(albl, 11, COL_MUTED_TEXT)
		angle_hb.add_child(albl)
		for ap: Array in [["Front", 180.0], ["3/4 View", 206.0], ["Profile", 242.0]]:
			var target_y: float = float(ap[1])
			var ab: Button = Button.new()
			ab.text = String(ap[0])
			ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ab.custom_minimum_size = Vector2(0, 26)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(ab, false, _font_sans, 11)
			ab.pressed.connect(func() -> void:
				_manual_orbited = false
				_turntable_yaw_target = target_y
			)
			angle_hb.add_child(ab)

		var sg: GridContainer = _make_slider_grid()
		_content_vb.add_child(sg)
		_add_grid_slider(sg, "nose_size_inv", "Nose Size", -1.0, 0.8, 0.02, func(v: float) -> void:
			profile.set_morph("Nose_Petite", -v)
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)
		for pair: Array in [
			["Nose_Bridge", "Bridge Height", -0.6, 1.0],
			["Nose_Upturned", "Tip Tilt", -0.8, 1.0],
			["Nose_Width", "Nose Width", -0.7, 1.0],
			["Nose_Aquiline", "Aquiline Crest", 0.0, 1.0],
		]:
			var mn: String = String(pair[0])
			_add_grid_slider(sg, "morph:" + mn, String(pair[1]), float(pair[2]), float(pair[3]), 0.02, func(v: float) -> void:
				profile.set_morph(mn, v)
				_mark_dirty(true)
				_apply_profile_to_princess(false)
			)
		_add_grid_slider(sg, "nose_ink_intensity", "Nose Cel Ink", 0.0, 1.0, 0.02, func(v: float) -> void:
			profile.nose_ink_intensity = v
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)
	else:
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Mouth Expression", _font_sans))
		var g: GridContainer = _make_card_grid(4)
		_content_vb.add_child(g)
		for ms: Dictionary in MOUTH_STYLES:
			var idx: int = int(ms["idx"])
			var cap_ms: Dictionary = ms
			g.add_child(_make_portrait_card(String(ms["label"]), "mouth_%d.png" % idx, "mouth", idx, func() -> void:
				_push_undo_snapshot()
				profile.mouth_style = idx
				profile.set_morph("Mouth_Smile", float(cap_ms["smile"]))
				profile.set_morph("Mouth_Cat", float(cap_ms["cat"]))
				profile.set_morph("Mouth_Smirk_R", float(cap_ms["smirk"]))
				profile.set_morph("Mouth_Downturn", float(cap_ms["down"]))
				profile.set_morph("Mouth_Fullness", float(cap_ms["full"]))
				profile.set_morph("Mouth_Width", float(cap_ms["w"]))
				_mark_dirty(true)
				_sync_ui_from_profile()
				_apply_profile_to_princess(false)
			))

		_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Mouth & Lip Sculpt", _font_sans))
		var sg: GridContainer = _make_slider_grid()
		_content_vb.add_child(sg)
		for pair: Array in [
			["Mouth_Width", "Mouth Width", -0.6, 1.0],
			["Mouth_Smile", "Smile Lift", 0.0, 1.0],
			["Mouth_Fullness", "Lip Fullness", 0.0, 1.0],
		]:
			var mn: String = String(pair[0])
			_add_grid_slider(sg, "morph:" + mn, String(pair[1]), float(pair[2]), float(pair[3]), 0.02, func(v: float) -> void:
				profile.set_morph(mn, v)
				_mark_dirty(true)
				_apply_profile_to_princess(false)
			)
		_add_grid_slider(sg, "lip_gloss", "Lip Gloss Sheen", 0.0, 1.0, 0.02, func(v: float) -> void:
			profile.lip_gloss = v
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)

		var fine_mg: GridContainer = _make_slider_grid()
		fine_mg.visible = false
		var mtog: Button = Button.new()
		mtog.text = "Fine Expression Curves ▾"
		mtog.custom_minimum_size = Vector2(0, 26)
		RoyalAtelierThemeBuilder.apply_glass_pill_button(mtog, false, _font_sans, 11)
		mtog.pressed.connect(func() -> void:
			fine_mg.visible = not fine_mg.visible
			mtog.text = "Fine Expression Curves ▴" if fine_mg.visible else "Fine Expression Curves ▾"
		)
		_content_vb.add_child(mtog)
		_content_vb.add_child(fine_mg)
		for pair: Array in [
			["Mouth_Cat", "Cat :3 Curve", 0.0, 1.0],
			["Mouth_Smirk_R", "Right Smirk", 0.0, 1.0],
			["Mouth_Downturn", "Pout Downturn", 0.0, 1.0],
		]:
			var mn: String = String(pair[0])
			_add_grid_slider(fine_mg, "morph:" + mn, String(pair[1]), float(pair[2]), float(pair[3]), 0.02, func(v: float) -> void:
				profile.set_morph(mn, v)
				_mark_dirty(true)
				_apply_profile_to_princess(false)
			)


func _build_persona_eyes() -> void:
	if _persona_sub == 0:
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Eye & Lash Styles", _font_sans))
		var g: GridContainer = _make_card_grid(4)
		_content_vb.add_child(g)
		for ep: Dictionary in EYE_STYLE_PRESETS:
			var idx: int = int(ep["idx"])
			var cap_ep: Dictionary = ep
			g.add_child(_make_portrait_card(String(ep["label"]), "eye_%d.png" % idx, "eye", idx, func() -> void:
				_push_undo_snapshot()
				profile.eye_lash_style = idx
				profile.set_morph("Eye_Size", float(cap_ep["size"]))
				profile.set_morph("Eye_Tilt_Up", float(cap_ep["up"]))
				profile.set_morph("Eye_Tilt_Down", float(cap_ep["down"]))
				profile.set_morph("Eye_Half_Lidded", float(cap_ep["half"]))
				profile.set_morph("Eye_Jitome", float(cap_ep["jitome"]))
				profile.set_morph("Eye_Narrow_Kitsune", float(cap_ep["kitsune"]))
				profile.set_morph("Eye_Iris_Scale", float(cap_ep["iris"]))
				profile.set_morph("Eye_Lash_Volume", float(cap_ep["lash"]))
				_mark_dirty(true)
				_sync_ui_from_profile()
				_apply_profile_to_princess(false)
			))

		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Lash Extension", _font_sans))
		var lash_hb: HBoxContainer = HBoxContainer.new()
		lash_hb.add_theme_constant_override("separation", 6)
		_content_vb.add_child(lash_hb)
		for li: int in range(LASH_STYLE_LABELS.size()):
			var cap_li: int = li
			var lb: Button = Button.new()
			lb.text = LASH_STYLE_LABELS[li]
			lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lb.custom_minimum_size = Vector2(0, 28)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(lb, profile.lash_style == li, _font_sans, 11)
			lb.pressed.connect(func() -> void:
				_push_undo_snapshot()
				profile.lash_style = cap_li
				_mark_dirty(true)
				_refresh_lash_style_buttons()
				_apply_profile_to_princess(false)
			)
			lash_hb.add_child(lb)
			_lash_style_btns.append(lb)

		_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Eye Proportions", _font_sans))
		var sg: GridContainer = _make_slider_grid()
		_content_vb.add_child(sg)
		for pair: Array in [
			["Eye_Size", "Eye Size", -0.6, 1.0],
			["Eye_Spacing", "Eye Spacing", -1.0, 1.0],
			["Eye_Pos_Y", "Vertical Pos", -1.0, 1.0],
			["Eye_Iris_Scale", "Iris Scale", -0.65, 0.75],
			["Eye_Lash_Volume", "Lash Curl", 0.0, 1.0],
			["Eye_Half_Lidded", "Lid Openness", -0.4, 1.0],
			["Eye_Tilt_Up", "Tilt Up", 0.0, 1.0],
			["Eye_Tilt_Down", "Tilt Down", 0.0, 1.0],
		]:
			var mn: String = String(pair[0])
			_add_grid_slider(sg, "morph:" + mn, String(pair[1]), float(pair[2]), float(pair[3]), 0.02, func(v: float) -> void:
				profile.set_morph(mn, v)
				_mark_dirty(true)
				_apply_profile_to_princess(false)
			)
	elif _persona_sub == 1:
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Iris Jewel Styles", _font_sans))
		var g: GridContainer = _make_card_grid(3)
		_content_vb.add_child(g)
		for i: int in range(IRIS_STYLE_LABELS.size()):
			var cap_i: int = i
			g.add_child(_make_portrait_card(IRIS_STYLE_LABELS[i], "iris_%d.png" % i, "iris", i, func() -> void:
				_push_undo_snapshot()
				profile.iris_style = cap_i
				_mark_dirty(true)
				_refresh_card_group("iris", cap_i)
				_apply_profile_to_princess(false)
			))

		_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Iris Colors", _font_sans))
		var dot_row: HFlowContainer = _make_dot_flow()
		_content_vb.add_child(dot_row)
		for sw: Dictionary in EYE_SWATCHES:
			var tc: Color = sw["top"] as Color
			var bc: Color = sw["bot"] as Color
			var is_sel: bool = _colors_close(tc, profile.eye_primary_color) and _colors_close(bc, profile.eye_secondary_color)
			dot_row.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(
				tc, bc, true, is_sel, String(sw["name"]),
				func() -> void:
					_push_undo_snapshot()
					profile.eye_primary_color = tc
					profile.eye_secondary_color = bc
					_mark_dirty(true)
					_apply_profile_to_princess(false)
					_populate_active_content()
					_sync_ui_from_profile()
			))

		var pick_hb: HBoxContainer = HBoxContainer.new()
		pick_hb.add_theme_constant_override("separation", 12)
		_content_vb.add_child(pick_hb)
		_add_inline_custom_dot(pick_hb, "eye_primary_color", "Upper Hood", profile.eye_primary_color, func(c: Color) -> void:
			profile.eye_primary_color = c
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)
		_add_inline_custom_dot(pick_hb, "eye_secondary_color", "Lower Glow", profile.eye_secondary_color, func(c: Color) -> void:
			profile.eye_secondary_color = c
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)
	else:
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Eyebrow Shapes", _font_sans))
		var g: GridContainer = _make_card_grid(4)
		_content_vb.add_child(g)
		for i: int in range(BROW_STYLE_LABELS.size()):
			var cap_i: int = i
			g.add_child(_make_portrait_card(BROW_STYLE_LABELS[i], "brow_%d.png" % i, "brow", i, func() -> void:
				_push_undo_snapshot()
				profile.brow_style = cap_i
				_mark_dirty(true)
				_refresh_card_group("brow", cap_i)
				_apply_profile_to_princess(false)
			))

		_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Brow Sculpt", _font_sans))
		var sg: GridContainer = _make_slider_grid()
		_content_vb.add_child(sg)
		for pair: Array in [
			["Brow_Arch", "Brow Arch", -1.0, 1.0],
			["Brow_Tilt", "Brow Tilt", -1.0, 1.0],
			["Brow_Thick", "Thickness", -1.0, 1.0],
		]:
			var mn: String = String(pair[0])
			_add_grid_slider(sg, "morph:" + mn, String(pair[1]), float(pair[2]), float(pair[3]), 0.02, func(v: float) -> void:
				profile.set_morph(mn, v)
				_mark_dirty(true)
				_apply_profile_to_princess(false)
			)
		_add_grid_slider(sg, "brow_pos_y", "Brow Height", -1.0, 1.0, 0.02, func(v: float) -> void:
			profile.brow_pos_y = v
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)

		_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
		var hb: HBoxContainer = HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		_content_vb.add_child(hb)
		_match_brow_check = _make_glass_check("Match Hair Root Color")
		_match_brow_check.toggled.connect(func(pressed: bool) -> void:
			if not _suppress_callbacks:
				_push_undo_snapshot()
				profile.match_brow_to_hair = pressed
				_mark_dirty(true)
				_apply_profile_to_princess(false)
		)
		hb.add_child(_match_brow_check)
		_add_inline_custom_dot(hb, "brow_color", "Custom Brow", profile.brow_color, func(c: Color) -> void:
			profile.match_brow_to_hair = false
			if _match_brow_check != null:
				_match_brow_check.set_pressed_no_signal(false)
			profile.brow_color = c
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)


func _build_persona_hair_and_makeup() -> void:
	if _persona_sub <= 2:
		var slot_prefix: String = "scalp_" if _persona_sub == 0 else ("bangs_" if _persona_sub == 1 else "back_")
		var group_key: String = "scalp" if _persona_sub == 0 else ("bangs" if _persona_sub == 1 else "back")
		var sec_title: String = "Crown / Scalp Module" if _persona_sub == 0 else ("Bangs / Fringe Module" if _persona_sub == 1 else "Back Hair Module")
		var hdr_hb: HBoxContainer = HBoxContainer.new()
		_content_vb.add_child(hdr_hb)
		var hlbl: Label = Label.new()
		hlbl.text = sec_title
		hlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_apply_sans(hlbl, 12, RoyalAtelierThemeBuilder.GLASS_SEC_LABEL)
		hdr_hb.add_child(hlbl)

		if _persona_sub > 0:
			var none_btn: Button = Button.new()
			none_btn.text = "Bare Forehead" if _persona_sub == 1 else "Cap Only"
			none_btn.custom_minimum_size = Vector2(0, 24)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(none_btn, false, _font_sans, 11, true)
			none_btn.pressed.connect(func() -> void:
				_push_undo_snapshot()
				if _persona_sub == 1:
					profile.hair_bangs_id = &""
				else:
					profile.hair_back_id = &""
				_mark_dirty(true)
				_refresh_card_group(group_key, &"")
				_apply_profile_to_princess(true)
			)
			hdr_hb.add_child(none_btn)

		var hscroll: ScrollContainer = ScrollContainer.new()
		hscroll.custom_minimum_size = Vector2(0, 290)
		hscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_content_vb.add_child(hscroll)
		var g: GridContainer = _make_card_grid(3)
		g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hscroll.add_child(g)
		for i: int in range(HAIR_ARCHETYPES.size()):
			var ha: Dictionary = HAIR_ARCHETYPES[i]
			var hid: StringName = StringName(slot_prefix + String(ha["key"]))
			g.add_child(_make_portrait_card(String(ha["label"]), "hair_%d.png" % i, group_key, hid, func() -> void:
				_push_undo_snapshot()
				if _persona_sub == 0:
					profile.hair_scalp_id = hid
				elif _persona_sub == 1:
					profile.hair_bangs_id = hid
				else:
					profile.hair_back_id = hid
				_mark_dirty(true)
				_refresh_card_group(group_key, hid)
				_apply_profile_to_princess(true)
			))

		_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Hair Length", _font_sans))
		var hlg: GridContainer = _make_slider_grid()
		_content_vb.add_child(hlg)
		_add_grid_slider(hlg, "hair_back_length", "Back Hair Length", 0.45, 1.55, 0.01, func(v: float) -> void:
			profile.hair_back_length = v
			_mark_dirty(true)
			if princess != null:
				princess.update_hair_lengths(profile.hair_back_length, profile.hair_bangs_length)
		)
		_add_grid_slider(hlg, "hair_bangs_length", "Bangs Length", 0.70, 1.32, 0.01, func(v: float) -> void:
			profile.hair_bangs_length = v
			_mark_dirty(true)
			if princess != null:
				princess.update_hair_lengths(profile.hair_back_length, profile.hair_bangs_length)
		)

		_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Hair Colors", _font_sans))
		var flow: HFlowContainer = _make_dot_flow()
		_content_vb.add_child(flow)
		for sw: Dictionary in HAIR_SWATCHES:
			var rc: Color = sw["root"] as Color
			var tc: Color = sw["tip"] as Color
			var is_sel: bool = _colors_close(rc, profile.hair_root_color) and _colors_close(tc, profile.hair_tip_color)
			flow.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(
				rc, tc, true, is_sel, String(sw["name"]),
				func() -> void:
					_push_undo_snapshot()
					profile.hair_root_color = rc
					profile.hair_tip_color = tc
					_mark_dirty(true)
					_apply_profile_to_princess(false)
					_populate_active_content()
					_sync_ui_from_profile()
			))

		var phb: HBoxContainer = HBoxContainer.new()
		phb.add_theme_constant_override("separation", 12)
		_content_vb.add_child(phb)
		_add_inline_custom_dot(phb, "hair_root_color", "Root", profile.hair_root_color, func(c: Color) -> void:
			profile.hair_root_color = c
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)
		_add_inline_custom_dot(phb, "hair_tip_color", "Tip", profile.hair_tip_color, func(c: Color) -> void:
			profile.hair_tip_color = c
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)
		var trim_lbl: String = "Ribbon" if profile.hair_accent_mode == 0 else "Streaks"
		_add_inline_custom_dot(phb, "hair_trim_color", trim_lbl, profile.hair_trim_color, func(c: Color) -> void:
			profile.hair_trim_color = c
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)

		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Accent Streaks", _font_sans, "Uses Ribbon / Streaks Tint"))
		var streak_hb: HBoxContainer = HBoxContainer.new()
		streak_hb.add_theme_constant_override("separation", 6)
		_content_vb.add_child(streak_hb)
		var streak_names: PackedStringArray = ["Off", "Ombre Tips", "Peekaboo", "Side Locks"]
		var streak_btns: Array[Button] = []
		for sm_i: int in range(streak_names.size()):
			var cap_sm: int = sm_i
			var s_btn: Button = Button.new()
			s_btn.name = "StreakPill_%d" % sm_i
			s_btn.focus_mode = Control.FOCUS_ALL
			s_btn.text = streak_names[sm_i]
			s_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			s_btn.custom_minimum_size = Vector2(0, 28)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(s_btn, profile.hair_accent_mode == sm_i, _font_sans, 11)
			s_btn.pressed.connect(func() -> void:
				if profile.hair_accent_mode == cap_sm:
					return
				_push_undo_snapshot()
				profile.hair_accent_mode = cap_sm
				_mark_dirty(true)
				_apply_profile_to_princess(false)
				_populate_active_content()
				_sync_ui_from_profile()
				var rebuilt_btn: Button = _content_vb.find_child("StreakPill_%d" % cap_sm, true, false) as Button
				if rebuilt_btn != null and rebuilt_btn.is_visible_in_tree():
					rebuilt_btn.grab_focus()
			)
			streak_hb.add_child(s_btn)
			streak_btns.append(s_btn)
		for sb_i: int in range(streak_btns.size()):
			var prev_sb: Button = streak_btns[(sb_i - 1 + streak_btns.size()) % streak_btns.size()]
			var next_sb: Button = streak_btns[(sb_i + 1) % streak_btns.size()]
			streak_btns[sb_i].focus_neighbor_left = streak_btns[sb_i].get_path_to(prev_sb)
			streak_btns[sb_i].focus_neighbor_right = streak_btns[sb_i].get_path_to(next_sb)
	else:
		# Consolidated Makeup, Lip Tint, Freckles & Beauty Marks
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Blush", _font_sans))
		var bg_grid: GridContainer = _make_card_grid(4)
		_content_vb.add_child(bg_grid)
		for i: int in range(BLUSH_STYLE_LABELS.size()):
			var cap_i: int = i
			bg_grid.add_child(_make_portrait_card(BLUSH_STYLE_LABELS[i], "blush_%d.png" % i, "blush", i, func() -> void:
				_push_undo_snapshot()
				profile.blush_style = cap_i
				if profile.blush_intensity < 0.25:
					profile.blush_intensity = 0.45
				_mark_dirty(true)
				_sync_ui_from_profile()
				_apply_profile_to_princess(false)
			))
		_add_flat_palette_row(_content_vb, BLUSH_SWATCHES, profile.blush_color, "blush_color", func(c: Color) -> void:
			profile.blush_color = c
			if profile.blush_intensity < 0.25:
				profile.blush_intensity = 0.48
			_mark_dirty(true)
			_apply_profile_to_princess(false)
			_populate_active_content()
			_sync_ui_from_profile()
		)

		_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Eyeshadow & Lip Tint", _font_sans))
		_add_flat_palette_row(_content_vb, EYESHADOW_SWATCHES, profile.eyeshadow_color, "eyeshadow_color", func(c: Color) -> void:
			profile.eyeshadow_color = c
			if profile.eyeshadow_intensity < 0.25:
				profile.eyeshadow_intensity = 0.55
			_mark_dirty(true)
			_apply_profile_to_princess(false)
			_populate_active_content()
			_sync_ui_from_profile()
		)
		_add_flat_palette_row(_content_vb, LIP_SWATCHES, profile.lip_color, "lip_color", func(c: Color) -> void:
			profile.lip_color = c
			if profile.lip_intensity < 0.25:
				profile.lip_intensity = 0.45
			_mark_dirty(true)
			_apply_profile_to_princess(false)
			_populate_active_content()
			_sync_ui_from_profile()
		)

		var m_sl: GridContainer = _make_slider_grid()
		_content_vb.add_child(m_sl)
		_add_grid_slider(m_sl, "blush_intensity", "Blush Opacity", 0.0, 1.0, 0.02, func(v: float) -> void:
			profile.blush_intensity = v
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)
		_add_grid_slider(m_sl, "eyeshadow_intensity", "Eyeshadow", 0.0, 1.0, 0.02, func(v: float) -> void:
			profile.eyeshadow_intensity = v
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)
		_add_grid_slider(m_sl, "lip_intensity", "Lip Opacity", 0.0, 1.0, 0.02, func(v: float) -> void:
			profile.lip_intensity = v
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)
		_add_grid_slider(m_sl, "lip_gloss", "Lip Gloss", 0.0, 1.0, 0.02, func(v: float) -> void:
			profile.lip_gloss = v
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)

		_content_vb.add_child(RoyalAtelierThemeBuilder.make_hairline_divider())
		_content_vb.add_child(RoyalAtelierThemeBuilder.make_section_header("Freckles & Beauty Marks", _font_sans))
		var fg: GridContainer = _make_card_grid(4)
		_content_vb.add_child(fg)
		for i: int in range(FRECKLE_PATTERN_LABELS.size()):
			var cap_i: int = i
			fg.add_child(_make_portrait_card(FRECKLE_PATTERN_LABELS[i], "freckle_%d.png" % i, "freckle", i, func() -> void:
				_push_undo_snapshot()
				profile.freckle_pattern = cap_i
				profile.freckle_density = 0.0 if cap_i == 0 else maxf(profile.freckle_density, 0.72)
				_mark_dirty(true)
				_sync_ui_from_profile()
				_apply_profile_to_princess(false)
			))

		var fsg: GridContainer = _make_slider_grid()
		_content_vb.add_child(fsg)
		_add_grid_slider(fsg, "freckle_density", "Freckle Density", 0.0, 1.0, 0.02, func(v: float) -> void:
			profile.freckle_density = v
			if v > 0.02 and profile.freckle_pattern == 0:
				profile.freckle_pattern = 2
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)
		_add_grid_slider(fsg, "freckle_size", "Freckle Size", 0.60, 1.40, 0.02, func(v: float) -> void:
			profile.freckle_size = v
			_mark_dirty(true)
			_apply_profile_to_princess(false)
		)

		var mole_flow: HFlowContainer = _make_dot_flow()
		_content_vb.add_child(mole_flow)
		for i: int in range(MOLE_LABELS.size()):
			var cap_i: int = i
			var mb: Button = Button.new()
			mb.text = MOLE_LABELS[i]
			mb.custom_minimum_size = Vector2(0, 26)
			RoyalAtelierThemeBuilder.apply_glass_pill_button(mb, profile.mole_selector == i, _font_sans, 11)
			mb.pressed.connect(func() -> void:
				_push_undo_snapshot()
				profile.mole_selector = cap_i
				_mark_dirty(true)
				_apply_profile_to_princess(false)
				_populate_active_content()
				_sync_ui_from_profile()
			)
			mole_flow.add_child(mb)

		_add_flat_palette_row(_content_vb, FRECKLE_SWATCHES, profile.freckle_color, "freckle_color", func(c: Color) -> void:
			profile.freckle_color = c
			if profile.freckle_pattern == 0:
				profile.freckle_pattern = 2
			profile.freckle_density = maxf(profile.freckle_density, 0.70)
			_mark_dirty(true)
			_apply_profile_to_princess(false)
			_populate_active_content()
			_sync_ui_from_profile()
		)


# =============================================================================
# Actions: Scoped Randomize, Scoped Reset, Save & Sync
# =============================================================================
func _on_toggle_pose() -> void:
	if princess == null:
		return
	var next_mode: PrincessCharacter.PoseMode = (
		PrincessCharacter.PoseMode.POSE_A_POSE
		if princess.get_pose_mode() == PrincessCharacter.PoseMode.POSE_ROYAL_IDLE
		else PrincessCharacter.PoseMode.POSE_ROYAL_IDLE
	)
	princess.set_pose_mode(next_mode)
	if _pose_button != null:
		_pose_button.text = "Pose: Idle" if next_mode == PrincessCharacter.PoseMode.POSE_ROYAL_IDLE else "Pose: A-Pose"


func _randomize_scoped(scope_id: String) -> void:
	if profile == null:
		return
	_push_undo_snapshot()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var wdb: Node = get_node_or_null("/root/WardrobeDB")

	if scope_id == "colors":
		var sw: Dictionary = WARDROBE_ROYAL_SWATCHES[rng.randi_range(0, WARDROBE_ROYAL_SWATCHES.size() - 1)]
		var pal: PackedColorArray = PackedColorArray([sw["p"] as Color, sw["s"] as Color, sw["t"] as Color])
		for sk: String in GarmentData.SLOT_KEYS:
			var eq_id: StringName = profile.get_equipped_item(sk)
			if not eq_id.is_empty() and eq_id != &"none":
				profile.set_item_palette(eq_id, pal)
				profile.set_slot_palette(sk, pal)
		_mark_dirty(true)
		_apply_profile_to_princess(false)
		_populate_active_content()
		_sync_ui_from_profile()
		_set_toast("Randomized outfit harmony -> %s" % String(sw["name"]))
		return

	if scope_id == "section":
		if _main_mode == 1:
			var tmeta: Dictionary = PAPERDOLL_SLOTS[_paperdoll_idx]
			var skey: String = String(tmeta["slot_key"])
			if skey == "__BASE__":
				profile.under_top_style = rng.randi_range(0, 7)
				profile.under_bottom_style = rng.randi_range(0, 7)
				var usw: Dictionary = UNDER_COLOR_PRESETS[rng.randi_range(0, UNDER_COLOR_PRESETS.size() - 1)]
				profile.under_top_primary = usw["prim"] as Color
				profile.under_top_trim = usw["trim"] as Color
				profile.under_bottom_primary = profile.under_top_primary
				profile.under_bottom_trim = profile.under_top_trim
			elif wdb != null:
				var items: Array[GarmentData] = _tile_items(tmeta, wdb)
				if not items.is_empty():
					var pick_gd: GarmentData = items[rng.randi_range(0, items.size() - 1)]
					profile.set_equipped_item(skey, pick_gd.id)
			_mark_dirty(true)
			_apply_profile_to_princess(false)
			_populate_active_content()
			_sync_ui_from_profile()
			_set_toast("Randomized %s" % String(tmeta["title"]))
			return
		elif _main_mode == 0:
			match _persona_sec:
				0:
					profile.height_meters = snappedf(rng.randf_range(1.48, 1.78), 0.01)
					profile.stocky_slender = 0.0
					profile.inseam_ratio = snappedf(rng.randf_range(-0.65, 0.65), 0.05)
					profile.muscle_mass = snappedf(rng.randf_range(0.0, 0.75), 0.05)
					profile.fat_mass = snappedf(rng.randf_range(0.0, 0.70), 0.05)
					profile.set_morph("Body_Shoulder_Width", snappedf(rng.randf_range(-0.25, 0.65), 0.05))
					profile.set_morph("Body_Arm_Tone", snappedf(rng.randf_range(-0.20, 0.65), 0.05))
					profile.set_morph("Body_Bust_Size", snappedf(rng.randf_range(-0.30, 0.75), 0.05))
					profile.set_bipolar_waist(snappedf(rng.randf_range(-0.65, 0.45), 0.05))
					profile.set_morph("Body_Hip_Width", snappedf(rng.randf_range(-0.20, 0.70), 0.05))
					profile.set_morph("Body_Glute_Volume", snappedf(rng.randf_range(-0.15, 0.70), 0.05))
					profile.set_morph("Body_Thigh_Fullness", snappedf(rng.randf_range(-0.20, 0.70), 0.05))
					profile.skin_color = SKIN_SWATCHES[rng.randi_range(0, SKIN_SWATCHES.size() - 1)]["color"] as Color
				1:
					var jaws: Array[StringName] = [&"pointy", &"heart", &"round", &"square", &"oval"]
					profile.jaw_shape = jaws[rng.randi_range(0, jaws.size() - 1)]
					profile.nose_style = rng.randi_range(0, 5)
					profile.mouth_style = rng.randi_range(0, 7)
				2:
					var esw_s: Dictionary = EYE_SWATCHES[rng.randi_range(0, EYE_SWATCHES.size() - 1)]
					profile.eye_primary_color = esw_s["top"] as Color
					profile.eye_secondary_color = esw_s["bot"] as Color
					profile.iris_style = rng.randi_range(0, 5)
					profile.eye_lash_style = rng.randi_range(0, 7)
					profile.lash_style = rng.randi_range(0, 2)
					profile.brow_style = rng.randi_range(0, 3)
				3:
					var hsw_s: Dictionary = HAIR_SWATCHES[rng.randi_range(0, HAIR_SWATCHES.size() - 1)]
					profile.hair_root_color = hsw_s["root"] as Color
					profile.hair_tip_color = hsw_s["tip"] as Color
					var max_hi_s: int = HAIR_ARCHETYPES.size() - 1
					profile.hair_scalp_id = StringName("scalp_" + String(HAIR_ARCHETYPES[rng.randi_range(0, max_hi_s)]["key"]))
					profile.hair_bangs_id = StringName("bangs_" + String(HAIR_ARCHETYPES[rng.randi_range(0, max_hi_s)]["key"]))
					profile.hair_back_id = StringName("back_" + String(HAIR_ARCHETYPES[rng.randi_range(0, max_hi_s)]["key"]))
					profile.blush_style = rng.randi_range(0, 3)
			_mark_dirty(true)
			_apply_profile_to_princess(true)
			_populate_active_content()
			_sync_ui_from_profile()
			_set_toast("Randomized %s" % String(PERSONA_SECTIONS[_persona_sec]["name"]))
			return

	# Full Persona Randomize
	_on_randomize_all_internal(rng)


func _on_randomize_pressed() -> void:
	_push_undo_snapshot()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	_on_randomize_all_internal(rng)


func _on_randomize_all_internal(rng: RandomNumberGenerator) -> void:
	profile.height_meters = snappedf(rng.randf_range(1.48, 1.78), 0.01)
	profile.stocky_slender = snappedf(rng.randf_range(-1.0, 1.0), 0.05)
	profile.muscle_mass = snappedf(rng.randf_range(0.0, 0.85), 0.05)
	profile.fat_mass = snappedf(rng.randf_range(0.0, 0.85), 0.05)
	var jaws: Array[StringName] = [&"pointy", &"heart", &"round", &"square", &"oval"]
	profile.jaw_shape = jaws[rng.randi_range(0, jaws.size() - 1)]
	profile.skin_color = SKIN_SWATCHES[rng.randi_range(0, SKIN_SWATCHES.size() - 1)]["color"] as Color
	var esw: Dictionary = EYE_SWATCHES[rng.randi_range(0, EYE_SWATCHES.size() - 1)]
	profile.eye_primary_color = esw["top"] as Color
	profile.eye_secondary_color = esw["bot"] as Color
	profile.iris_style = rng.randi_range(0, 5)
	profile.eye_lash_style = rng.randi_range(0, 7)
	profile.nose_style = rng.randi_range(0, 5)
	profile.mouth_style = rng.randi_range(0, 7)
	profile.brow_style = rng.randi_range(0, 3)
	profile.blush_style = rng.randi_range(0, 3)
	profile.freckle_pattern = 0 if rng.randf() < 0.55 else rng.randi_range(1, 3)
	profile.freckle_density = 0.0 if profile.freckle_pattern == 0 else rng.randf_range(0.45, 0.85)
	var hsw: Dictionary = HAIR_SWATCHES[rng.randi_range(0, HAIR_SWATCHES.size() - 1)]
	profile.hair_root_color = hsw["root"] as Color
	profile.hair_tip_color = hsw["tip"] as Color
	var max_hi: int = HAIR_ARCHETYPES.size() - 1
	profile.hair_scalp_id = StringName("scalp_" + String(HAIR_ARCHETYPES[rng.randi_range(0, max_hi)]["key"]))
	profile.hair_bangs_id = StringName("bangs_" + String(HAIR_ARCHETYPES[rng.randi_range(0, max_hi)]["key"]))
	profile.hair_back_id = StringName("back_" + String(HAIR_ARCHETYPES[rng.randi_range(0, max_hi)]["key"]))
	profile.lash_style = rng.randi_range(0, 2)
	profile.hair_back_length = snappedf(rng.randf_range(0.55, 1.45), 0.02)
	profile.hair_bangs_length = snappedf(rng.randf_range(0.80, 1.22), 0.02)
	profile.brow_pos_y = snappedf(rng.randf_range(-0.35, 0.35), 0.05)
	profile.freckle_size = snappedf(rng.randf_range(0.80, 1.25), 0.05)
	profile.under_top_style = rng.randi_range(0, 7)
	profile.under_bottom_style = rng.randi_range(0, 7)
	var usw: Dictionary = UNDER_COLOR_PRESETS[rng.randi_range(0, UNDER_COLOR_PRESETS.size() - 1)]
	profile.under_top_primary = usw["prim"] as Color
	profile.under_top_trim = usw["trim"] as Color
	profile.under_bottom_primary = profile.under_top_primary
	profile.under_bottom_trim = profile.under_top_trim
	_mark_dirty(true)
	_apply_profile_to_princess(true)
	_populate_active_content()
	_sync_ui_from_profile()
	_set_toast("Randomized entire Royal Persona!")


func _reset_scoped(scope_id: String) -> void:
	if profile == null:
		return
	_push_undo_snapshot()
	var def_p: PrincessProfile = PrincessProfile.new()

	if scope_id == "wardrobe":
		for sk: String in GarmentData.SLOT_KEYS:
			profile.set_equipped_item(sk, &"")
		profile.wardrobe_item_styles.clear()
		_live_card_cache.clear()
		_mark_dirty(true)
		_apply_profile_to_princess(false)
		_populate_active_content()
		_sync_ui_from_profile()
		_set_toast("Unequipped all Wardrobe pieces.")
		return

	if scope_id == "section":
		if _main_mode == 1:
			var tmeta: Dictionary = PAPERDOLL_SLOTS[_paperdoll_idx]
			var skey: String = String(tmeta["slot_key"])
			if skey == "__BASE__":
				profile.under_top_style = def_p.under_top_style
				profile.under_bottom_style = def_p.under_bottom_style
				profile.under_top_primary = def_p.under_top_primary
				profile.under_top_trim = def_p.under_top_trim
				profile.under_bottom_primary = def_p.under_bottom_primary
				profile.under_bottom_trim = def_p.under_bottom_trim
			elif not _tile_equipped_id(tmeta).is_empty():
				profile.set_equipped_item(skey, &"")
			_mark_dirty(true)
			_apply_profile_to_princess(false)
			_populate_active_content()
			_sync_ui_from_profile()
			_set_toast("Reset %s" % String(tmeta["title"]))
			return
		elif _main_mode == 0:
			match _persona_sec:
				0:
					profile.height_meters = def_p.height_meters
					profile.stocky_slender = def_p.stocky_slender
					profile.inseam_ratio = def_p.inseam_ratio
					profile.muscle_mass = def_p.muscle_mass
					profile.fat_mass = def_p.fat_mass
					profile.skin_color = def_p.skin_color
					for mn: String in PrincessProfile.CANONICAL_MORPH_NAMES:
						if mn.begins_with("Body_"):
							profile.set_morph(mn, 0.0)
				1:
					profile.jaw_shape = def_p.jaw_shape
					profile.nose_style = def_p.nose_style
					profile.mouth_style = def_p.mouth_style
					profile.nose_ink_intensity = def_p.nose_ink_intensity
					for mn: String in PrincessProfile.CANONICAL_MORPH_NAMES:
						if mn.begins_with("Face_") or mn.begins_with("Nose_") or mn.begins_with("Mouth_"):
							profile.set_morph(mn, 0.0)
				2:
					profile.eye_primary_color = def_p.eye_primary_color
					profile.eye_secondary_color = def_p.eye_secondary_color
					profile.iris_style = def_p.iris_style
					profile.eye_lash_style = def_p.eye_lash_style
					profile.lash_style = def_p.lash_style
					profile.brow_style = def_p.brow_style
					profile.brow_pos_y = def_p.brow_pos_y
					profile.match_brow_to_hair = def_p.match_brow_to_hair
					for mn: String in PrincessProfile.CANONICAL_MORPH_NAMES:
						if mn.begins_with("Eye_") or mn.begins_with("Brow_"):
							profile.set_morph(mn, 0.0)
				3:
					profile.hair_scalp_id = def_p.hair_scalp_id
					profile.hair_bangs_id = def_p.hair_bangs_id
					profile.hair_back_id = def_p.hair_back_id
					profile.hair_back_length = def_p.hair_back_length
					profile.hair_bangs_length = def_p.hair_bangs_length
					profile.hair_root_color = def_p.hair_root_color
					profile.hair_tip_color = def_p.hair_tip_color
					profile.hair_trim_color = def_p.hair_trim_color
					profile.blush_color = def_p.blush_color
					profile.blush_intensity = def_p.blush_intensity
					profile.blush_style = def_p.blush_style
					profile.eyeshadow_color = def_p.eyeshadow_color
					profile.eyeshadow_intensity = def_p.eyeshadow_intensity
					profile.lip_color = def_p.lip_color
					profile.lip_intensity = def_p.lip_intensity
					profile.lip_gloss = def_p.lip_gloss
					profile.freckle_density = def_p.freckle_density
					profile.freckle_pattern = def_p.freckle_pattern
					profile.mole_selector = def_p.mole_selector
			_mark_dirty(true)
			_apply_profile_to_princess(true)
			_populate_active_content()
			_sync_ui_from_profile()
			_set_toast("Reset %s" % String(PERSONA_SECTIONS[_persona_sec]["name"]))
			return

	_on_reset_pressed_internal()


func _on_reset_pressed() -> void:
	_push_undo_snapshot()
	_on_reset_pressed_internal()


func _on_reset_pressed_internal() -> void:
	var keep_name: String = ""
	if _wizard_bar != null and profile != null:
		keep_name = profile.princess_name.strip_edges()
		if keep_name.is_empty():
			keep_name = _last_valid_princess_name
	profile = PrincessProfile.new()
	if _wizard_bar != null:
		if not keep_name.is_empty():
			profile.princess_name = keep_name
		var sm: Node = get_node_or_null("/root/SaveManager")
		if sm != null and sm.has_method("is_standard_mode") and bool(sm.call("is_standard_mode")):
			CharacterRoster.apply_standard_starter_outfit(profile)
	_mark_dirty(true)
	_apply_profile_to_princess(true)
	_populate_active_content()
	_sync_ui_from_profile()
	set_camera_preset("full")
	_set_toast("Reset to starter Royal Persona.")


func _on_save_pressed() -> void:
	if profile != null:
		var clean_name: String = profile.princess_name.strip_edges().left(CharacterRoster.MAX_NAME_LENGTH)
		if clean_name.is_empty():
			clean_name = _last_valid_princess_name if not _last_valid_princess_name.is_empty() else "Princess Aurelia"
		profile.princess_name = clean_name
		if _name_edit != null and _name_edit.text != clean_name:
			_suppress_callbacks = true
			_name_edit.text = clean_name
			_suppress_callbacks = false
	var sm: Node = get_node_or_null("/root/SaveManager")
	var err: Error = sm.call("save_profile", profile) if (sm != null and sm.has_method("save_profile")) else ERR_UNAVAILABLE
	if err == OK:
		if profile != null and not profile.princess_name.strip_edges().is_empty():
			_last_valid_princess_name = profile.princess_name.strip_edges()
		_mark_dirty(false)
		var rejected: Array[String] = sm.get("last_unsaved_wardrobe_ids") as Array[String] if sm != null else [] as Array[String]
		if not rejected.is_empty():
			_apply_profile_to_princess(true)
			_populate_active_content()
			_sync_ui_from_profile()
			_set_toast(String(sm.call("format_unsaved_wardrobe_toast", rejected)))
		else:
			_set_toast("Saved %s!" % profile.princess_name)
	else:
		_set_toast("Save failed (error %d)." % err)


func _set_toast(msg: String) -> void:
	if _toast_label != null:
		_toast_label.text = msg
	if _toast_panel != null and _ui_ready and not _ui_hidden:
		_toast_panel.visible = true
		_toast_panel.modulate.a = 1.0
		_toast_timer = 2.4


func _sync_ui_from_profile() -> void:
	if profile == null:
		return
	_suppress_callbacks = true
	if _name_edit != null and _name_edit.text != profile.princess_name:
		_name_edit.text = profile.princess_name
	_set_slider_val("height_meters", profile.height_meters)
	_set_slider_val("stocky_slender", profile.stocky_slender)
	_set_slider_val("muscle_mass", profile.muscle_mass)
	_set_slider_val("fat_mass", profile.fat_mass)
	_set_slider_val("nose_ink_intensity", profile.nose_ink_intensity)
	_set_slider_val("blush_intensity", profile.blush_intensity)
	_set_slider_val("eyeshadow_intensity", profile.eyeshadow_intensity)
	_set_slider_val("lip_intensity", profile.lip_intensity)
	_set_slider_val("lip_gloss", profile.lip_gloss)
	_set_slider_val("freckle_density", profile.freckle_density)
	_set_slider_val("freckle_size", profile.freckle_size)
	_set_slider_val("brow_pos_y", profile.brow_pos_y)
	_set_slider_val("hair_back_length", profile.hair_back_length)
	_set_slider_val("hair_bangs_length", profile.hair_bangs_length)
	_set_slider_val("crown_tilt_deg", profile.crown_tilt_deg)
	_set_slider_val("crown_height_offset", profile.crown_height_offset)
	for mn: String in PrincessProfile.CANONICAL_MORPH_NAMES:
		_set_slider_val("morph:" + mn, profile.get_morph(mn))
	_set_slider_val("nose_size_inv", -profile.get_morph("Nose_Petite"))
	_refresh_lash_style_buttons()

	for pair: Array in [
		["skin_color", profile.skin_color],
		["eye_primary_color", profile.eye_primary_color],
		["eye_secondary_color", profile.eye_secondary_color],
		["brow_color", profile.brow_color],
		["eyeshadow_color", profile.eyeshadow_color],
		["blush_color", profile.blush_color],
		["lip_color", profile.lip_color],
		["freckle_color", profile.freckle_color],
		["hair_root_color", profile.hair_root_color],
		["hair_tip_color", profile.hair_tip_color],
		["hair_trim_color", profile.hair_trim_color],
		["under_top_primary", profile.under_top_primary],
		["under_top_trim", profile.under_top_trim],
		["under_bottom_primary", profile.under_bottom_primary],
		["under_bottom_trim", profile.under_bottom_trim],
	]:
		_set_picker_val(String(pair[0]), pair[1] as Color)

	if _match_brow_check != null:
		_match_brow_check.set_pressed_no_signal(profile.match_brow_to_hair)
	if _match_under_check != null:
		_match_under_check.set_pressed_no_signal(profile.match_bottom_to_top)

	# Determine matching body preset if any (only matches when regional handles & inseam_ratio are neutral)
	var match_body: int = -1
	if not _has_custom_regional_body_morphs():
		for bi: int in range(BODY_PRESETS.size()):
			var bp: Dictionary = BODY_PRESETS[bi]
			if absf(profile.height_meters - float(bp["h"])) < 0.015 and absf(profile.stocky_slender - float(bp["s"])) < 0.05 and absf(profile.muscle_mass - float(bp["m"])) < 0.05 and absf(profile.fat_mass - float(bp["f"])) < 0.05:
				match_body = bi
				break
	_refresh_card_group("body", match_body)
	_refresh_body_readouts_and_tone_pad()
	_refresh_card_group("jaw", profile.jaw_shape)
	_refresh_card_group("nose", profile.nose_style)
	_refresh_card_group("mouth", profile.mouth_style)
	_refresh_card_group("eye", profile.eye_lash_style)
	_refresh_card_group("iris", profile.iris_style)
	_refresh_card_group("brow", profile.brow_style)
	_refresh_card_group("blush", profile.blush_style)
	_refresh_card_group("freckle", profile.freckle_pattern)
	_refresh_card_group("scalp", profile.hair_scalp_id)
	_refresh_card_group("bangs", profile.hair_bangs_id)
	_refresh_card_group("back", profile.hair_back_id)
	_refresh_card_group("under_top", profile.under_top_style)
	_refresh_card_group("under_bot", profile.under_bottom_style)
	_suppress_callbacks = false


func _set_slider_val(key: String, val: float) -> void:
	if _sliders.has(key):
		(_sliders[key] as HSlider).value = val
	if _slider_labels.has(key):
		(_slider_labels[key] as Label).text = "%.2f" % val


func _set_picker_val(key: String, col: Color) -> void:
	if _pickers.has(key):
		(_pickers[key] as ColorPickerButton).color = col
	if _picker_core_styles.has(key):
		(_picker_core_styles[key] as StyleBoxFlat).bg_color = col


func _refresh_lash_style_buttons() -> void:
	if _lash_style_btns.is_empty() or profile == null:
		return
	var cur: int = clampi(profile.lash_style, 0, _lash_style_btns.size() - 1)
	for i: int in range(_lash_style_btns.size()):
		var b: Button = _lash_style_btns[i]
		if is_instance_valid(b):
			RoyalAtelierThemeBuilder.apply_glass_pill_button(b, i == cur, _font_sans, 11)


func _refresh_card_group(group_key: String, selected_id: Variant) -> void:
	if not _card_overlays.has(group_key):
		return
	var grp: Dictionary = _card_overlays[group_key] as Dictionary
	for k: Variant in grp.keys():
		var entry: Dictionary = grp[k] as Dictionary
		var bg_p: Panel = entry["bg"] as Panel
		var cap_l: Label = entry["lbl"] as Label
		var is_sel: bool = (k == selected_id)
		if is_instance_valid(bg_p):
			bg_p.add_theme_stylebox_override(
				"panel",
				RoyalAtelierThemeBuilder.make_glass_box(
					RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BG if is_sel else RoyalAtelierThemeBuilder.GLASS_CARD_BG,
					RoyalAtelierThemeBuilder.GLASS_CARD_SEL_BORDER if is_sel else RoyalAtelierThemeBuilder.GLASS_CARD_BORDER,
					2 if is_sel else 1,
					8,
					0.0,
					0.0
				)
			)
		if is_instance_valid(cap_l):
			cap_l.add_theme_color_override("font_color", COL_GOLD_TEXT if is_sel else COL_IVORY_TEXT)


# =============================================================================
# Refined Royal Glass Widget Factories
# =============================================================================
func _wire_horizontal_focus(btns: Array[Button]) -> void:
	if btns.size() < 2:
		return
	for i: int in range(btns.size()):
		var prev_i: int = (i - 1 + btns.size()) % btns.size()
		var next_i: int = (i + 1) % btns.size()
		btns[i].focus_neighbor_left = btns[i].get_path_to(btns[prev_i])
		btns[i].focus_neighbor_right = btns[i].get_path_to(btns[next_i])


func _apply_sans(lbl: Label, sz: int, col: Color) -> void:
	if _font_sans != null:
		lbl.add_theme_font_override("font", _font_sans)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)


func _make_card_grid(cols: int) -> GridContainer:
	var g: GridContainer = GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 7)
	g.add_theme_constant_override("v_separation", 7)
	return g


func _make_slider_grid() -> GridContainer:
	var g: GridContainer = GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 7)
	return g


func _make_dot_flow() -> HFlowContainer:
	var f: HFlowContainer = HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 7)
	f.add_theme_constant_override("v_separation", 7)
	return f


func _make_portrait_card(label_text: String, card_png: String, group_key: String, item_id: Variant, on_click: Callable) -> Control:
	var wrap: Control = Control.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.custom_minimum_size = Vector2(112, 102)

	var bg: Panel = Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(
			RoyalAtelierThemeBuilder.GLASS_CARD_BG,
			RoyalAtelierThemeBuilder.GLASS_CARD_BORDER,
			1,
			8,
			0.0,
			0.0
		)
	)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(bg)

	if card_png == "__NONE__":
		var none_lbl: Label = Label.new()
		none_lbl.text = "∅\nBare Skin"
		none_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		none_lbl.offset_bottom = -20.0
		none_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		none_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_apply_sans(none_lbl, 13, Color(0.95, 0.85, 0.62, 0.82))
		none_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrap.add_child(none_lbl)
	else:
		var portrait: TextureRect = TextureRect.new()
		portrait.texture = _card_tex(card_png)
		portrait.set_anchors_preset(Control.PRESET_FULL_RECT)
		portrait.offset_left = 3.0
		portrait.offset_top = 3.0
		portrait.offset_right = -3.0
		portrait.offset_bottom = -22.0
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrap.add_child(portrait)

	var cap_bg: ColorRect = ColorRect.new()
	cap_bg.color = Color(0.07, 0.04, 0.09, 0.80)
	cap_bg.anchor_left = 0.0
	cap_bg.anchor_top = 1.0
	cap_bg.anchor_right = 1.0
	cap_bg.anchor_bottom = 1.0
	cap_bg.offset_left = 2.0
	cap_bg.offset_top = -22.0
	cap_bg.offset_right = -2.0
	cap_bg.offset_bottom = -2.0
	cap_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(cap_bg)

	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.offset_left = 3.0
	lbl.offset_right = -3.0
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_apply_sans(lbl, 11, COL_IVORY_TEXT)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_bg.add_child(lbl)

	if not _card_overlays.has(group_key):
		_card_overlays[group_key] = {}
	(_card_overlays[group_key] as Dictionary)[item_id] = {"bg": bg, "lbl": lbl}

	var hit: Button = Button.new()
	hit.set_anchors_preset(Control.PRESET_FULL_RECT)
	hit.flat = true
	hit.tooltip_text = label_text
	hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var hov_st: StyleBoxFlat = RoyalAtelierThemeBuilder.make_glass_box(Color(1, 1, 1, 0.07), RoyalAtelierThemeBuilder.GLASS_GOLD_LINE, 1, 8, 0.0, 0.0)
	hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	hit.add_theme_stylebox_override("hover", hov_st)
	hit.add_theme_stylebox_override("pressed", hov_st)
	hit.add_theme_stylebox_override("focus", hov_st)
	hit.pressed.connect(on_click)
	wrap.add_child(hit)
	return wrap


func _add_flat_palette_row(parent: VBoxContainer, colors: Array[Color], active_col: Color, picker_key: String, on_pick: Callable) -> void:
	var hb: HFlowContainer = _make_dot_flow()
	parent.add_child(hb)
	for c: Color in colors:
		var cap_c: Color = c
		var is_sel: bool = _colors_close(cap_c, active_col)
		hb.add_child(RoyalAtelierThemeBuilder.make_flat_color_dot(
			cap_c, cap_c, false, is_sel, cap_c.to_html(false),
			func() -> void:
				_push_undo_snapshot()
				on_pick.call(cap_c)
		))
	# A rebuild frees the picker and shuts its popup, so it waits until the popup closes.
	_add_flow_custom_dot(hb, picker_key, "Custom Color", active_col, func(c: Color) -> void:
		_hold_content_rebuild = true
		on_pick.call(c)
		_hold_content_rebuild = false
	)
	(_pickers[picker_key] as ColorPickerButton).popup_closed.connect(func() -> void:
		_populate_active_content()
		_sync_ui_from_profile()
	, CONNECT_DEFERRED)


func _add_flow_custom_dot(parent: Container, key: String, tip: String, initial_col: Color, on_change: Callable) -> void:
	var info: Dictionary = RoyalAtelierThemeBuilder.make_custom_color_dot(
		initial_col,
		tip,
		func(c: Color) -> void:
			if not _suppress_callbacks:
				on_change.call(c)
	)
	var cp: ColorPickerButton = info["picker"] as ColorPickerButton
	cp.pressed.connect(func() -> void: _push_undo_snapshot())
	parent.add_child(info["wrap"] as Control)
	_pickers[key] = cp
	_picker_core_styles[key] = info["core_style"] as StyleBoxFlat


func _add_inline_custom_dot(parent: HBoxContainer, key: String, label_text: String, initial_col: Color, on_change: Callable) -> void:
	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_sans(lbl, 11, COL_MUTED_TEXT)
	parent.add_child(lbl)
	_add_flow_custom_dot(parent, key, label_text, initial_col, on_change)


func _make_glass_check(label_text: String) -> CheckBox:
	var cb: CheckBox = CheckBox.new()
	cb.text = label_text
	cb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if _font_sans != null:
		cb.add_theme_font_override("font", _font_sans)
	cb.add_theme_font_size_override("font_size", 12)
	cb.add_theme_color_override("font_color", COL_IVORY_TEXT)
	cb.add_theme_color_override("font_pressed_color", COL_GOLD_TEXT)
	cb.add_theme_color_override("font_hover_color", COL_GOLD_TEXT)
	cb.add_theme_color_override("font_hover_pressed_color", COL_GOLD_TEXT)
	cb.add_theme_color_override("font_focus_color", COL_GOLD_TEXT)
	return cb


func _add_grid_slider(parent: GridContainer, key: String, label_text: String, min_v: float, max_v: float, step_v: float, on_change: Callable) -> void:
	var cell: VBoxContainer = VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_theme_constant_override("separation", 2)
	parent.add_child(cell)

	var top_hb: HBoxContainer = HBoxContainer.new()
	cell.add_child(top_hb)
	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sans(lbl, 11, COL_IVORY_TEXT)
	top_hb.add_child(lbl)

	var val_lbl: Label = Label.new()
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_apply_sans(val_lbl, 11, COL_GOLD_TEXT)
	top_hb.add_child(val_lbl)

	var sl: HSlider = HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RoyalAtelierThemeBuilder.style_glass_slider(sl)
	cell.add_child(sl)

	val_lbl.text = "%.2f" % sl.value
	sl.drag_started.connect(func() -> void: _push_undo_snapshot())
	sl.value_changed.connect(func(v: float) -> void:
		val_lbl.text = "%.2f" % v
		if not _suppress_callbacks:
			on_change.call(v)
	)
	_sliders[key] = sl
	_slider_labels[key] = val_lbl


# =============================================================================
# Phase E (Face/Eyes Cholesky Solver) + Purely Handle-Based Orthogonal Body Shaper
# =============================================================================
const SCULPT_PIN_WEIGHT: float = 8000.0
const SCULPT_DRAG_WEIGHT: float = 18.0
const SCULPT_FREE_WEIGHT: float = 1.0
const SCULPT_LAMBDA: float = 0.025
const SCULPT_HIT_RADIUS_PX: float = 22.0

const BODY_READOUT_ORDER: PackedStringArray = [
	"muscle_mass",
	"fat_mass",
	"height_meters",
	"inseam_ratio",
	"Body_Shoulder_Width",
	"Body_Arm_Tone",
	"Body_Bust_Size",
	"__bipolar_waist__",
	"Body_Hip_Width",
	"Body_Glute_Volume",
	"Body_Thigh_Fullness",
]

const BODY_HANDLE_SPECS: Dictionary = {
	"muscle_mass": {
		"label": "Muscle Tone",
		"min": 0.00,
		"max": 1.00,
		"default": 0.00,
		"step": 0.05,
		"scale_px": 140.0,
		"zone_bounds": Vector4(0.10, 1.40, 0.00, 0.52),
		"zone_z": 0.0,
	},
	"fat_mass": {
		"label": "Softness",
		"min": 0.00,
		"max": 1.00,
		"default": 0.00,
		"step": 0.05,
		"scale_px": 140.0,
		"zone_bounds": Vector4(0.10, 1.40, 0.00, 0.52),
		"zone_z": 0.0,
	},
	"height_meters": {
		"label": "Height",
		"min": 1.48,
		"max": 1.78,
		"default": 1.63,
		"step": 0.01,
		"scale_px": 220.0,
		"zone_bounds": Vector4(0.00, 1.65, 0.00, 0.55),
		"zone_z": 0.0,
	},
	"inseam_ratio": {
		"label": "Leg Ratio",
		"min": -1.00,
		"max": 1.00,
		"default": 0.00,
		"step": 0.05,
		"scale_px": 150.0,
		"zone_bounds": Vector4(0.04, 0.94, 0.00, 0.25),
		"zone_z": 0.0,
	},
	"Body_Shoulder_Width": {
		"label": "Shoulders",
		"min": -0.40,
		"max": 1.00,
		"default": 0.00,
		"step": 0.05,
		"scale_px": 115.0,
		"zone_bounds": Vector4(1.26, 1.40, 0.07, 0.24),
		"zone_z": 0.0,
	},
	"Body_Arm_Tone": {
		"label": "Arms",
		"min": -0.35,
		"max": 1.00,
		"default": 0.00,
		"step": 0.05,
		"scale_px": 105.0,
		"zone_bounds": Vector4(0.84, 1.31, 0.15, 0.55),
		"zone_z": 0.0,
	},
	"Body_Bust_Size": {
		"label": "Bust",
		"min": -0.50,
		"max": 1.00,
		"default": 0.00,
		"step": 0.05,
		"scale_px": 115.0,
		"zone_bounds": Vector4(1.10, 1.26, 0.00, 0.135),
		"zone_z": -1.0,
	},
	"__bipolar_waist__": {
		"label": "Waist",
		"min": -1.00,
		"max": 1.00,
		"default": 0.00,
		"step": 0.05,
		"scale_px": 130.0,
		"zone_bounds": Vector4(0.95, 1.09, 0.00, 0.155),
		"zone_z": 0.0,
	},
	"Body_Hip_Width": {
		"label": "Hips",
		"min": -0.40,
		"max": 1.00,
		"default": 0.00,
		"step": 0.05,
		"scale_px": 115.0,
		"zone_bounds": Vector4(0.82, 0.95, 0.05, 0.20),
		"zone_z": 0.0,
	},
	"Body_Glute_Volume": {
		"label": "Glutes",
		"min": -0.30,
		"max": 1.00,
		"default": 0.00,
		"step": 0.05,
		"scale_px": 115.0,
		"zone_bounds": Vector4(0.77, 0.94, 0.00, 0.18),
		"zone_z": 1.0,
	},
	"Body_Thigh_Fullness": {
		"label": "Thighs",
		"min": -0.35,
		"max": 1.00,
		"default": 0.00,
		"step": 0.05,
		"scale_px": 115.0,
		"zone_bounds": Vector4(0.45, 0.83, 0.01, 0.19),
		"zone_z": 0.0,
	},
}

const SCULPT_PATCH_MODES: Dictionary = {
	"nose": [
		["Nose_Petite", -0.80, 1.00],
		["Nose_Bridge", -0.60, 1.00],
		["Nose_Upturned", -0.80, 1.00],
		["Nose_Aquiline", 0.00, 1.00],
		["Nose_Width", -0.70, 1.00],
	],
	"mouth": [
		["Mouth_Width", -0.60, 1.00],
		["Mouth_Smile", 0.00, 1.00],
		["Mouth_Fullness", 0.00, 1.00],
		["Mouth_Cat", 0.00, 1.00],
		["Mouth_Downturn", 0.00, 1.00],
	],
	"brows": [
		["Brow_Arch", -1.00, 1.00],
		["Brow_Tilt", -1.00, 1.00],
		["Brow_Thick", -1.00, 1.00],
	],
	"eyes": [
		["Eye_Size", -0.60, 1.00],
		["Eye_Tilt_Up", 0.00, 1.00],
		["Eye_Tilt_Down", 0.00, 1.00],
		["Eye_Spacing", -1.00, 1.00],
		["Eye_Pos_Y", -1.00, 1.00],
		["Eye_Narrow_Kitsune", 0.00, 1.00],
	],
	"jaw": [
		["Face_Round", 0.00, 1.00],
		["Face_Heart", 0.00, 1.00],
		["Face_Oval", 0.00, 1.00],
		["Face_Square", 0.00, 1.00],
	],
}


func _build_sculpt_3d_ui() -> void:
	_sculpt_overlay_canvas = Control.new()
	_sculpt_overlay_canvas.name = "Sculpt3DOverlayCanvas"
	_sculpt_overlay_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sculpt_overlay_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sculpt_overlay_canvas.draw.connect(_draw_sculpt_3d_canvas)
	_root_control.add_child(_sculpt_overlay_canvas)

	# Layout 2B: Floating Bottom-Right Frosted-Glass "Body Tone 2D Pad" (Muscle × Softness Jewel Puck)
	_tailor_pins_card = PanelContainer.new()
	_tailor_pins_card.name = "BodyTone2DPadCard"
	_tailor_pins_card.anchor_left = 1.0
	_tailor_pins_card.anchor_right = 1.0
	_tailor_pins_card.anchor_top = 1.0
	_tailor_pins_card.anchor_bottom = 1.0
	_tailor_pins_card.offset_left = -246.0
	_tailor_pins_card.offset_right = -24.0
	_tailor_pins_card.offset_top = -238.0
	_tailor_pins_card.offset_bottom = -18.0
	_tailor_pins_card.add_theme_stylebox_override(
		"panel",
		RoyalAtelierThemeBuilder.make_glass_box(RoyalAtelierThemeBuilder.GLASS_PANEL_BG, RoyalAtelierThemeBuilder.GLASS_BORDER, 1, 12, 12.0, 10.0, 8)
	)
	_root_control.add_child(_tailor_pins_card)

	var tvb: VBoxContainer = VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 6)
	_tailor_pins_card.add_child(tvb)

	var hdr_hb: HBoxContainer = HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 6)
	tvb.add_child(hdr_hb)

	var hdr_lbl: Label = Label.new()
	hdr_lbl.text = "Body Tone 2D Pad"
	hdr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sans(hdr_lbl, 12, RoyalAtelierThemeBuilder.GLASS_SEC_LABEL)
	hdr_hb.add_child(hdr_lbl)

	_tone_pad_reset_btn = Button.new()
	_tone_pad_reset_btn.text = "↺"
	_tone_pad_reset_btn.custom_minimum_size = Vector2(24, 22)
	_tone_pad_reset_btn.tooltip_text = "Reset Muscle Tone & Softness to 0%"
	RoyalAtelierThemeBuilder.apply_glass_pill_button(_tone_pad_reset_btn, false, _font_sans, 11)
	_tone_pad_reset_btn.pressed.connect(func() -> void:
		if profile == null:
			return
		_push_undo_snapshot()
		profile.muscle_mass = 0.0
		profile.fat_mass = 0.0
		_mark_dirty(true)
		_apply_profile_to_princess(false)
		_sync_ui_from_profile()
		_set_toast("Reset Body Tone (Muscle & Softness) to 0%")
	)
	hdr_hb.add_child(_tone_pad_reset_btn)

	_tone_pad_canvas = Control.new()
	_tone_pad_canvas.name = "BodyTone2DPadCanvas"
	_tone_pad_canvas.custom_minimum_size = Vector2(196, 146)
	_tone_pad_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tone_pad_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tone_pad_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_tone_pad_canvas.focus_mode = Control.FOCUS_ALL
	_tone_pad_canvas.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_tone_pad_canvas.tooltip_text = "Drag 2D Jewel Puck: Horizontal = Softness (0..100%), Vertical = Muscle Tone (0..100%)"
	_tone_pad_canvas.draw.connect(_draw_tone_pad_canvas)
	_tone_pad_canvas.gui_input.connect(_on_tone_pad_gui_input)
	_tone_pad_canvas.focus_entered.connect(func() -> void: _tone_pad_canvas.queue_redraw())
	_tone_pad_canvas.focus_exited.connect(func() -> void: _tone_pad_canvas.queue_redraw())
	tvb.add_child(_tone_pad_canvas)

	_tone_pad_readout_lbl = Label.new()
	_tone_pad_readout_lbl.text = "Muscle 0%  •  Softness 0%"
	_tone_pad_readout_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_sans(_tone_pad_readout_lbl, 11, COL_GOLD_TEXT)
	tvb.add_child(_tone_pad_readout_lbl)

	_refresh_sculpt_3d_visibility()
	_refresh_sculpt_pin_ui()


func _draw_tone_pad_canvas() -> void:
	if _tone_pad_canvas == null:
		return
	var sz: Vector2 = _tone_pad_canvas.size
	if sz.x < 10.0 or sz.y < 10.0:
		return
	var pad_margin: float = 12.0
	var prect: Rect2 = Rect2(Vector2(pad_margin, pad_margin), sz - Vector2(pad_margin * 2.0, pad_margin * 2.0))
	var has_foc: bool = _tone_pad_canvas.has_focus() or _tone_pad_dragging

	_tone_pad_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.08, 0.05, 0.11, 0.86), true)
	_tone_pad_canvas.draw_rect(
		Rect2(Vector2.ZERO, sz),
		RoyalAtelierThemeBuilder.GLASS_GOLD_LINE if has_foc else RoyalAtelierThemeBuilder.GLASS_CARD_BORDER,
		false,
		2.0 if has_foc else 1.0
	)

	var grid_col: Color = Color(0.84, 0.72, 0.48, 0.18)
	for gi: int in range(1, 4):
		var t_g: float = float(gi) / 4.0
		var gx: float = prect.position.x + prect.size.x * t_g
		var gy: float = prect.position.y + prect.size.y * t_g
		_tone_pad_canvas.draw_line(Vector2(gx, prect.position.y), Vector2(gx, prect.end.y), grid_col, 1.0)
		_tone_pad_canvas.draw_line(Vector2(prect.position.x, gy), Vector2(prect.end.x, gy), grid_col, 1.0)
	_tone_pad_canvas.draw_rect(prect, Color(0.84, 0.72, 0.48, 0.34), false, 1.0)

	if _font_sans != null:
		var c_lbl: Color = Color(0.86, 0.78, 0.70, 0.88)
		_tone_pad_canvas.draw_string(_font_sans, Vector2(prect.position.x + 4.0, prect.position.y + 12.0), "Muscle", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, c_lbl)
		var sc_txt: String = "Strong+Curvy"
		var sc_w: float = _font_sans.get_string_size(sc_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		_tone_pad_canvas.draw_string(_font_sans, Vector2(prect.end.x - sc_w - 4.0, prect.position.y + 12.0), sc_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, c_lbl)
		_tone_pad_canvas.draw_string(_font_sans, Vector2(prect.position.x + 4.0, prect.end.y - 4.0), "Lean", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, c_lbl)
		var sf_txt: String = "Soft"
		var sf_w: float = _font_sans.get_string_size(sf_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		_tone_pad_canvas.draw_string(_font_sans, Vector2(prect.end.x - sf_w - 4.0, prect.end.y - 4.0), sf_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, c_lbl)

	var u_fat: float = clampf(profile.fat_mass if profile != null else 0.0, 0.0, 1.0)
	var v_mus: float = clampf(profile.muscle_mass if profile != null else 0.0, 0.0, 1.0)
	var puck_p: Vector2 = Vector2(
		prect.position.x + u_fat * prect.size.x,
		prect.position.y + (1.0 - v_mus) * prect.size.y
	)

	var cross_c: Color = Color(0.32, 0.92, 0.68, 0.42) if _tone_pad_dragging else Color(0.95, 0.82, 0.48, 0.28)
	_tone_pad_canvas.draw_line(Vector2(puck_p.x, prect.position.y), Vector2(puck_p.x, prect.end.y), cross_c, 1.0)
	_tone_pad_canvas.draw_line(Vector2(prect.position.x, puck_p.y), Vector2(prect.end.x, puck_p.y), cross_c, 1.0)

	var r_p: float = 9.0 if _tone_pad_dragging else 7.8
	_tone_pad_canvas.draw_circle(puck_p, r_p + 5.0, Color(0.24, 0.86, 0.58, 0.24) if _tone_pad_dragging else Color(0.96, 0.84, 0.48, 0.18))
	var outer_d: PackedVector2Array = PackedVector2Array([
		puck_p + Vector2(0.0, -r_p - 2.0), puck_p + Vector2(r_p + 2.0, 0.0),
		puck_p + Vector2(0.0, r_p + 2.0), puck_p + Vector2(-r_p - 2.0, 0.0),
	])
	var gold_d: PackedVector2Array = PackedVector2Array([
		puck_p + Vector2(0.0, -r_p), puck_p + Vector2(r_p, 0.0),
		puck_p + Vector2(0.0, r_p), puck_p + Vector2(-r_p, 0.0),
	])
	var ir: float = r_p * 0.56
	var core_d: PackedVector2Array = PackedVector2Array([
		puck_p + Vector2(0.0, -ir), puck_p + Vector2(ir, 0.0),
		puck_p + Vector2(0.0, ir), puck_p + Vector2(-ir, 0.0),
	])
	_tone_pad_canvas.draw_colored_polygon(outer_d, Color(0.10, 0.06, 0.12, 0.96))
	_tone_pad_canvas.draw_colored_polygon(gold_d, Color(0.99, 0.92, 0.70, 1.0))
	_tone_pad_canvas.draw_colored_polygon(core_d, Color(0.24, 0.84, 0.56, 1.0))


func _apply_tone_pad_local_pos(local_pos: Vector2) -> void:
	if _tone_pad_canvas == null or profile == null:
		return
	var sz: Vector2 = _tone_pad_canvas.size
	var pad_margin: float = 12.0
	var w_eff: float = maxf(16.0, sz.x - pad_margin * 2.0)
	var h_eff: float = maxf(16.0, sz.y - pad_margin * 2.0)
	var next_fat: float = clampf((local_pos.x - pad_margin) / w_eff, 0.0, 1.0)
	var next_mus: float = clampf(1.0 - (local_pos.y - pad_margin) / h_eff, 0.0, 1.0)
	set_tone_pad_values(next_mus, next_fat)


func set_tone_pad_values(muscle_val: float, fat_val: float) -> void:
	if profile == null:
		return
	profile.muscle_mass = clampf(muscle_val, 0.0, 1.0)
	profile.fat_mass = clampf(fat_val, 0.0, 1.0)
	_mark_dirty(true)
	_apply_profile_to_princess(false)
	_sync_ui_from_profile()


func _on_tone_pad_gui_input(event: InputEvent) -> void:
	if profile == null or _tone_pad_canvas == null:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_push_undo_snapshot()
			set_tone_pad_values(0.0, 0.0)
			_tone_pad_canvas.accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_tone_pad_canvas.grab_focus()
				if mb.double_click:
					_push_undo_snapshot()
					set_tone_pad_values(0.0, 0.0)
					_tone_pad_dragging = false
				else:
					_push_undo_snapshot()
					_tone_pad_dragging = true
					if princess != null and princess.has_method("set_live_sculpt_drag_active"):
						princess.set_live_sculpt_drag_active(true)
					_apply_tone_pad_local_pos(mb.position)
			else:
				_tone_pad_dragging = false
				if princess != null and princess.has_method("set_live_sculpt_drag_active"):
					princess.set_live_sculpt_drag_active(false)
				_tone_pad_canvas.queue_redraw()
			_tone_pad_canvas.accept_event()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _tone_pad_dragging:
			_apply_tone_pad_local_pos(mm.position)
			_tone_pad_canvas.accept_event()
	elif event.is_pressed():
		var d_fat: float = 0.0
		var d_mus: float = 0.0
		if event.is_action_pressed("ui_left"):
			d_fat = -0.05
		elif event.is_action_pressed("ui_right"):
			d_fat = 0.05
		elif event.is_action_pressed("ui_up"):
			d_mus = 0.05
		elif event.is_action_pressed("ui_down"):
			d_mus = -0.05
		if absf(d_fat) > 0.001 or absf(d_mus) > 0.001:
			_push_undo_snapshot()
			set_tone_pad_values(profile.muscle_mass + d_mus, profile.fat_mass + d_fat)
			_tone_pad_canvas.accept_event()


func set_mannequin_peek_enabled(enabled: bool) -> void:
	_mannequin_peek_active = enabled
	if princess != null and princess.has_method("set_mannequin_peek"):
		princess.set_mannequin_peek(_mannequin_peek_active)
	var lbl_txt: String = "Mannequin Peek: ON" if _mannequin_peek_active else "Mannequin Peek: OFF"
	if _mannequin_peek_btn != null and is_instance_valid(_mannequin_peek_btn):
		_mannequin_peek_btn.text = lbl_txt
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_mannequin_peek_btn, _mannequin_peek_active, _font_sans, 11)
	if _stage_peek_btn != null and is_instance_valid(_stage_peek_btn):
		_stage_peek_btn.text = lbl_txt
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_stage_peek_btn, _mannequin_peek_active, _font_sans, 11, not _mannequin_peek_active)


func is_mannequin_peek_enabled() -> bool:
	return _mannequin_peek_active


func _has_custom_regional_body_morphs() -> bool:
	if profile == null:
		return false
	if absf(profile.inseam_ratio) > 0.01:
		return true
	for mn: String in [
		"Body_Bust_Size", "Body_Waist_Taper", "Body_Waist_Fullness", "Body_Hip_Width",
		"Body_Glute_Volume", "Body_Thigh_Fullness", "Body_Shoulder_Width", "Body_Arm_Tone",
	]:
		if absf(profile.get_morph(mn)) > 0.01:
			return true
	return false


func get_body_handle_param_value(param_key: String) -> float:
	if profile == null:
		return 0.0
	match param_key:
		"height_meters":
			return profile.height_meters
		"inseam_ratio":
			return profile.inseam_ratio
		"muscle_mass":
			return profile.muscle_mass
		"fat_mass":
			return profile.fat_mass
		"__bipolar_waist__":
			return profile.get_bipolar_waist()
		_:
			return profile.get_morph(param_key)


func set_body_handle_param_value(param_key: String, raw_val: float) -> void:
	if profile == null or not BODY_HANDLE_SPECS.has(param_key):
		return
	var spec: Dictionary = BODY_HANDLE_SPECS[param_key] as Dictionary
	var clamped: float = clampf(raw_val, float(spec["min"]), float(spec["max"]))
	match param_key:
		"height_meters":
			profile.height_meters = clamped
		"inseam_ratio":
			profile.inseam_ratio = clamped
		"muscle_mass":
			profile.muscle_mass = clamped
		"fat_mass":
			profile.fat_mass = clamped
		"__bipolar_waist__":
			profile.set_bipolar_waist(clamped)
		_:
			profile.set_morph(param_key, clamped)


func _format_body_param_readout(param_key: String, val: float) -> String:
	if param_key == "height_meters":
		return "%.1f cm" % (val * 100.0)
	if param_key == "muscle_mass" or param_key == "fat_mass":
		var pct_m: int = int(roundf(val * 100.0))
		return "%d%%" % pct_m
	var pct: int = int(roundf(val * 100.0))
	if absi(pct) == 0:
		return "Default"
	return "%+d%%" % pct


func focus_body_handle_param(param_key: String, rotate_if_hidden: bool = true) -> void:
	if not BODY_HANDLE_SPECS.has(param_key):
		return
	_focused_body_param = param_key
	if not _sculpt_3d_enabled:
		set_sculpt_3d_enabled(true)
	if rotate_if_hidden and param_key == "Body_Glute_Volume":
		var yaw_mod: float = fposmod(_turntable_yaw_target, 360.0)
		if absf(yaw_mod - 180.0) < 28.0:
			_manual_orbited = false
			_turntable_yaw_target = 222.0
	_refresh_body_readouts_and_tone_pad()
	_sync_active_body_zone_highlight()
	if _sculpt_overlay_canvas != null:
		_sculpt_overlay_canvas.queue_redraw()


func reset_single_body_param(param_key: String) -> void:
	if profile == null or not BODY_HANDLE_SPECS.has(param_key):
		return
	var spec: Dictionary = BODY_HANDLE_SPECS[param_key] as Dictionary
	var def_v: float = float(spec["default"])
	if absf(get_body_handle_param_value(param_key) - def_v) < 0.0005:
		return
	_push_undo_snapshot()
	set_body_handle_param_value(param_key, def_v)
	_mark_dirty(true)
	_apply_profile_to_princess(false)
	_sync_ui_from_profile()
	_set_toast("Reset %s to default" % String(spec["label"]))


func _on_body_readout_row_gui_input(event: InputEvent, param_key: String, btn: Button) -> void:
	if profile == null or not BODY_HANDLE_SPECS.has(param_key) or not event.is_pressed():
		return
	var dir: float = 0.0
	if event.is_action_pressed("ui_left"):
		dir = -1.0
	elif event.is_action_pressed("ui_right"):
		dir = 1.0
	if absf(dir) > 0.5:
		var spec: Dictionary = BODY_HANDLE_SPECS[param_key] as Dictionary
		var step_v: float = float(spec["step"])
		if not event.is_echo():
			_push_undo_snapshot()
		set_body_handle_param_value(param_key, get_body_handle_param_value(param_key) + dir * step_v)
		_mark_dirty(true)
		_apply_profile_to_princess(false)
		_sync_ui_from_profile()
		if btn != null:
			btn.accept_event()


func _get_active_body_highlight_param() -> String:
	if _main_mode != 0 or _persona_sec != 0 or _ui_hidden or not _sculpt_3d_enabled:
		return ""
	if not _sculpt_dragging_id.is_empty() and _sculpt_id_to_idx.has(_sculpt_dragging_id):
		var d_lm: Dictionary = _sculpt_landmarks[int(_sculpt_id_to_idx[_sculpt_dragging_id])]
		if String(d_lm["group"]) == "body":
			return String(d_lm.get("param_key", ""))
	if not _sculpt_hovered_id.is_empty() and _sculpt_id_to_idx.has(_sculpt_hovered_id):
		var h_lm: Dictionary = _sculpt_landmarks[int(_sculpt_id_to_idx[_sculpt_hovered_id])]
		if String(h_lm["group"]) == "body":
			return String(h_lm.get("param_key", ""))
	return _focused_body_param


func _sync_active_body_zone_highlight() -> void:
	if princess == null or not princess.has_method("set_sculpt_zone_highlight"):
		return
	var active_p: String = _get_active_body_highlight_param()
	if active_p.is_empty() or not BODY_HANDLE_SPECS.has(active_p):
		princess.clear_sculpt_zone_highlight()
		return
	var spec: Dictionary = BODY_HANDLE_SPECS[active_p] as Dictionary
	var is_dragging_now: bool = not _sculpt_dragging_id.is_empty()
	var hl_col: Color = Color(0.26, 0.94, 0.64, 0.62) if is_dragging_now else Color(0.96, 0.85, 0.52, 0.44)
	princess.set_sculpt_zone_highlight(spec["zone_bounds"] as Vector4, float(spec["zone_z"]), hl_col)


func _refresh_body_readouts_and_tone_pad() -> void:
	if profile == null:
		return
	var active_p: String = _get_active_body_highlight_param()
	for p_key: Variant in _body_readout_rows.keys():
		var ks: String = String(p_key)
		if not BODY_HANDLE_SPECS.has(ks):
			continue
		var entry: Dictionary = _body_readout_rows[ks] as Dictionary
		var spec: Dictionary = BODY_HANDLE_SPECS[ks] as Dictionary
		var cur_v: float = get_body_handle_param_value(ks)
		var def_v: float = float(spec["default"])
		var is_mod: bool = absf(cur_v - def_v) >= 0.005
		var is_act: bool = (ks == active_p)
		var r_btn: Button = entry["row_btn"] as Button
		var k_lbl: Label = entry["key_lbl"] as Label
		var v_lbl: Label = entry["val_lbl"] as Label
		var x_btn: Button = entry["reset_btn"] as Button
		if is_instance_valid(r_btn) and (not entry.has("last_act") or bool(entry["last_act"]) != is_act):
			entry["last_act"] = is_act
			RoyalAtelierThemeBuilder.apply_glass_pill_button(r_btn, is_act, _font_sans, 11)
		if is_instance_valid(k_lbl):
			k_lbl.add_theme_color_override("font_color", Color(0.62, 0.98, 0.80, 1.0) if is_act else COL_IVORY_TEXT)
		if is_instance_valid(v_lbl):
			v_lbl.text = _format_body_param_readout(ks, cur_v)
			v_lbl.add_theme_color_override(
				"font_color",
				Color(0.62, 0.98, 0.80, 1.0) if is_act else (COL_GOLD_TEXT if (is_mod or ks == "height_meters") else COL_MUTED_TEXT)
			)
		if is_instance_valid(x_btn):
			x_btn.disabled = not is_mod
			x_btn.modulate.a = 1.0 if is_mod else 0.40

	if _tone_pad_readout_lbl != null and is_instance_valid(_tone_pad_readout_lbl):
		_tone_pad_readout_lbl.text = "Muscle %d%%  •  Softness %d%%" % [
			int(roundf(profile.muscle_mass * 100.0)),
			int(roundf(profile.fat_mass * 100.0)),
		]
	if _tone_pad_reset_btn != null and is_instance_valid(_tone_pad_reset_btn):
		var tone_mod: bool = (profile.muscle_mass >= 0.005 or profile.fat_mass >= 0.005)
		_tone_pad_reset_btn.disabled = not tone_mod
		_tone_pad_reset_btn.modulate.a = 1.0 if tone_mod else 0.42
	if _tone_pad_canvas != null and is_instance_valid(_tone_pad_canvas):
		_tone_pad_canvas.queue_redraw()


func set_sculpt_3d_enabled(enabled: bool) -> void:
	_sculpt_3d_enabled = enabled
	_sculpt_dragging_id = ""
	_sculpt_hovered_id = ""
	_body_drag_param_key = ""
	if princess != null and princess.has_method("set_live_sculpt_drag_active"):
		princess.set_live_sculpt_drag_active(false)
	if _sculpt_toggle_btn != null:
		_sculpt_toggle_btn.text = "Sculpt: ON" if _sculpt_3d_enabled else "Sculpt: OFF"
		RoyalAtelierThemeBuilder.apply_glass_pill_button(_sculpt_toggle_btn, _sculpt_3d_enabled, _font_sans, 12, not _sculpt_3d_enabled)
	_refresh_sculpt_3d_visibility()
	_sync_active_body_zone_highlight()
	_set_toast(
		"3D Handles ON — Drag Caliper: Sculpt Isolated Region  •  Double/R-Click Handle: Reset"
		if _sculpt_3d_enabled
		else "3D Handles OFF — L-Drag: Orbit  •  R-Drag: Pan  •  Wheel: Zoom"
	)


func is_sculpt_3d_enabled() -> bool:
	return _sculpt_3d_enabled


func toggle_sculpt_pin(pin_id: String) -> void:
	_ensure_sculpt_basis_cached()
	if not _sculpt_id_to_idx.has(pin_id):
		return
	var lm: Dictionary = _sculpt_landmarks[int(_sculpt_id_to_idx[pin_id])]
	if String(lm["group"]) == "body":
		return
	var mirror_id: String = String(lm.get("mirror", ""))
	var now_pinned: bool = not _sculpt_pinned_ids.has(pin_id)
	if now_pinned:
		_sculpt_pinned_ids[pin_id] = true
		if not mirror_id.is_empty():
			_sculpt_pinned_ids[mirror_id] = true
	else:
		_sculpt_pinned_ids.erase(pin_id)
		if not mirror_id.is_empty():
			_sculpt_pinned_ids.erase(mirror_id)
	_refresh_sculpt_pin_ui()
	if _sculpt_overlay_canvas != null:
		_sculpt_overlay_canvas.queue_redraw()
	var lbl_s: String = String(lm.get("label", pin_id))
	_set_toast(("♦ Locked %s proportion pin" % lbl_s) if now_pinned else ("Unlocked %s pin" % lbl_s))


func clear_sculpt_pins() -> void:
	_sculpt_pinned_ids.clear()
	_refresh_sculpt_pin_ui()
	if _sculpt_overlay_canvas != null:
		_sculpt_overlay_canvas.queue_redraw()
	_set_toast("Cleared all 3D Facial Sculpt Lock Pins")


func _is_sculpt_tab_active() -> bool:
	return (_main_mode == 0) and (_persona_sec == 0 or _persona_sec == 1 or _persona_sec == 2)


func _get_active_sculpt_group() -> String:
	if _main_mode != 0:
		return ""
	return "body" if _persona_sec == 0 else ("face" if (_persona_sec == 1 or _persona_sec == 2) else "")


func _refresh_sculpt_3d_visibility() -> void:
	var tab_ok: bool = (not _ui_hidden) and _is_sculpt_tab_active()
	var is_body_sec: bool = (not _ui_hidden) and (_main_mode == 0) and (_persona_sec == 0)
	if _sculpt_stage_sep != null:
		_sculpt_stage_sep.visible = tab_ok
	if _sculpt_toggle_btn != null:
		_sculpt_toggle_btn.visible = tab_ok
	if _stage_peek_btn != null:
		_stage_peek_btn.visible = is_body_sec
	if _sculpt_overlay_canvas != null:
		_sculpt_overlay_canvas.visible = tab_ok and _sculpt_3d_enabled
	var right_drawer_open: bool = (_studio_drawer != null and _studio_drawer.visible) or (_restyle_paintbox != null and _restyle_paintbox.visible)
	if _tailor_pins_card != null:
		_tailor_pins_card.visible = is_body_sec and _sculpt_3d_enabled and (not right_drawer_open)
	if not is_body_sec and princess != null and princess.has_method("clear_sculpt_zone_highlight"):
		princess.clear_sculpt_zone_highlight()
	else:
		_sync_active_body_zone_highlight()
	_refresh_sculpt_pin_ui()


func _refresh_sculpt_pin_ui() -> void:
	var grp: String = _get_active_sculpt_group()
	if grp == "body":
		if _sculpt_clear_pins_btn != null:
			_sculpt_clear_pins_btn.visible = false
		return
	var active_pin_groups: Dictionary = {}
	for pid_k: Variant in _sculpt_pinned_ids.keys():
		var pid_s: String = String(pid_k)
		if _sculpt_id_to_idx.has(pid_s):
			var lm: Dictionary = _sculpt_landmarks[int(_sculpt_id_to_idx[pid_s])]
			if grp.is_empty() or String(lm["group"]) == grp:
				var canon_k: String = String(lm.get("canon_pair", pid_s))
				active_pin_groups[canon_k] = true
	var n_locked: int = active_pin_groups.size()
	if _sculpt_clear_pins_btn != null:
		_sculpt_clear_pins_btn.visible = (not _ui_hidden) and _is_sculpt_tab_active() and (n_locked > 0) and _sculpt_3d_enabled
		if n_locked > 0:
			_sculpt_clear_pins_btn.text = "Unpin (%d)" % n_locked


func _ensure_sculpt_basis_cached() -> void:
	if _sculpt_basis_ready or princess == null or princess.appearance == null:
		return
	var skel: Skeleton3D = princess.appearance.get_skeleton()
	if skel == null:
		return

	var wardrobe_meshes: Array[MeshInstance3D] = []
	var raw_w: Variant = princess.get("_wardrobe_skinned_nodes")
	if raw_w is Dictionary:
		for k_s: Variant in (raw_w as Dictionary).keys():
			var arr_w: Variant = (raw_w as Dictionary)[k_s]
			if arr_w is Array:
				for it_w: Variant in (arr_w as Array):
					if it_w is MeshInstance3D:
						wardrobe_meshes.append(it_w as MeshInstance3D)

	# Scan base Princess skin surfaces once to locate exact anatomical BlendShape landmark vertices
	var candidates: Array[Dictionary] = []
	var mesh_list: Array[MeshInstance3D] = princess.appearance.get_mesh_instances()
	for mi_idx: int in range(mesh_list.size()):
		var mi: MeshInstance3D = mesh_list[mi_idx]
		if not is_instance_valid(mi) or mi.mesh == null or wardrobe_meshes.has(mi):
			continue
		var mname: String = String(mi.name).to_lower()
		if mname.contains("hair") or mname.contains("lash") or mname.contains("brow") or mname.contains("iris") or mname.contains("eye"):
			continue
		var mesh: Mesh = mi.mesh
		var bs_map: Dictionary = {}
		for bsi: int in range(mesh.get_blend_shape_count()):
			bs_map[String(mesh.get_blend_shape_name(bsi))] = bsi

		for si: int in range(mesh.get_surface_count()):
			var mat_s: Material = mi.get_active_material(si)
			if mat_s is ShaderMaterial:
				var sh_p: String = (mat_s as ShaderMaterial).shader.resource_path if (mat_s as ShaderMaterial).shader != null else ""
				if sh_p.contains("iris") or sh_p.contains("sclera") or sh_p.contains("eyelash") or sh_p.contains("brow"):
					continue
			var arr: Array = mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES] if arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
			var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] if arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
			var bs_all: Array = mesh.surface_get_blend_shape_arrays(si) if mesh.get_blend_shape_count() > 0 else []
			var nv: int = verts.size()
			var stride: int = bones.size() / maxi(1, nv)

			for vi: int in range(nv):
				var v0: Vector3 = verts[vi]
				var n0: Vector3 = norms[vi] if vi < norms.size() else Vector3.UP
				candidates.append({
					"mi": mi,
					"si": si,
					"vi": vi,
					"v0": v0,
					"n0": n0,
					"stride": stride,
					"bones": bones,
					"weights": weights,
					"bs_map": bs_map,
					"bs_all": bs_all,
				})

	if candidates.is_empty():
		return

	# Canonical base_princess.glb forward is -Z in local mesh space (facing +Z camera at yaw 180 deg)
	var fwd_sign: float = -1.0
	var s_nose_tip: Dictionary = _pick_basis_candidate(candidates, "nose_tip", 0.0, 1.44, fwd_sign)
	var ref_ny: float = (s_nose_tip["v0"] as Vector3).y if not s_nose_tip.is_empty() else 1.435

	var specs: Array[Array] = [
		# [id, label, group, patch, mode_query, side_sign, ref_y, mirror_id, canon_pair, param_key]
		["nose_tip", "Nose Tip", "face", "nose", "nose_tip", 0.0, ref_ny, "", "nose_tip", ""],
		["nose_bridge", "Nose Bridge", "face", "nose", "nose_bridge", 0.0, ref_ny, "", "nose_bridge", ""],
		["nose_ala_l", "Nose Width", "face", "nose", "nose_ala", 1.0, ref_ny, "nose_ala_r", "nose_ala", ""],
		["nose_ala_r", "Nose Width", "face", "nose", "nose_ala", -1.0, ref_ny, "nose_ala_l", "nose_ala", ""],
		["lip_peak", "Lip Fullness", "face", "mouth", "lip_peak", 0.0, ref_ny, "", "lip_peak", ""],
		["mouth_corner_l", "Lip Corner", "face", "mouth", "mouth_corner", 1.0, ref_ny, "mouth_corner_r", "mouth_corner", ""],
		["mouth_corner_r", "Lip Corner", "face", "mouth", "mouth_corner", -1.0, ref_ny, "mouth_corner_l", "mouth_corner", ""],
		["brow_arch_l", "Brow Arch", "face", "brows", "brow_arch", 1.0, ref_ny, "brow_arch_r", "brow_arch", ""],
		["brow_arch_r", "Brow Arch", "face", "brows", "brow_arch", -1.0, ref_ny, "brow_arch_l", "brow_arch", ""],
		["eye_canthus_l", "Eye Corner", "face", "eyes", "eye_canthus", 1.0, ref_ny, "eye_canthus_r", "eye_canthus", ""],
		["eye_canthus_r", "Eye Corner", "face", "eyes", "eye_canthus", -1.0, ref_ny, "eye_canthus_l", "eye_canthus", ""],
		["jaw_angle_l", "Jaw Angle", "face", "jaw", "jaw_angle", 1.0, ref_ny, "jaw_angle_r", "jaw_angle", ""],
		["jaw_angle_r", "Jaw Angle", "face", "jaw", "jaw_angle", -1.0, ref_ny, "jaw_angle_l", "jaw_angle", ""],
		["chin_tip", "Chin Tip", "face", "jaw", "chin_tip", 0.0, ref_ny, "", "chin_tip", ""],
		# 9 Orthogonal 1-to-1 Body Handles (2 Stadiometer Rail Handles + 7 Bilateral Outer-Silhouette Calipers)
		["crown_height", "Height", "body", "body", "crown_top", 0.0, 1.60, "", "crown_height", "height_meters"],
		["inseam_ratio", "Leg Ratio", "body", "body", "pelvis_mid", 0.0, 0.90, "", "inseam_ratio", "inseam_ratio"],
		["shoulder_l", "Shoulders", "body", "body", "shoulder", 1.0, 1.33, "shoulder_r", "shoulder", "Body_Shoulder_Width"],
		["shoulder_r", "Shoulders", "body", "body", "shoulder", -1.0, 1.33, "shoulder_l", "shoulder", "Body_Shoulder_Width"],
		["arm_l", "Arms", "body", "body", "arm", 1.0, 1.17, "arm_r", "arm", "Body_Arm_Tone"],
		["arm_r", "Arms", "body", "body", "arm", -1.0, 1.17, "arm_l", "arm", "Body_Arm_Tone"],
		["bust_l", "Bust", "body", "body", "bust", 1.0, 1.18, "bust_r", "bust", "Body_Bust_Size"],
		["bust_r", "Bust", "body", "body", "bust", -1.0, 1.18, "bust_l", "bust", "Body_Bust_Size"],
		["waist_l", "Waist", "body", "body", "waist", 1.0, 1.02, "waist_r", "waist", "__bipolar_waist__"],
		["waist_r", "Waist", "body", "body", "waist", -1.0, 1.02, "waist_l", "waist", "__bipolar_waist__"],
		["hip_l", "Hips", "body", "body", "hip", 1.0, 0.895, "hip_r", "hip", "Body_Hip_Width"],
		["hip_r", "Hips", "body", "body", "hip", -1.0, 0.895, "hip_l", "hip", "Body_Hip_Width"],
		["glute_l", "Glutes", "body", "body", "glute", 1.0, 0.85, "glute_r", "glute", "Body_Glute_Volume"],
		["glute_r", "Glutes", "body", "body", "glute", -1.0, 0.85, "glute_l", "glute", "Body_Glute_Volume"],
		["thigh_l", "Thighs", "body", "body", "thigh", 1.0, 0.69, "thigh_r", "thigh", "Body_Thigh_Fullness"],
		["thigh_r", "Thighs", "body", "body", "thigh", -1.0, 0.69, "thigh_l", "thigh", "Body_Thigh_Fullness"],
	]

	_sculpt_landmarks.clear()
	_sculpt_id_to_idx.clear()

	for sp_def: Array in specs:
		var cand: Dictionary = s_nose_tip if String(sp_def[0]) == "nose_tip" else _pick_basis_candidate(
			candidates, String(sp_def[4]), float(sp_def[5]), float(sp_def[6]), fwd_sign
		)
		if cand.is_empty():
			continue
		var vi_c: int = int(cand["vi"])
		var v0_c: Vector3 = cand["v0"] as Vector3
		var n0_c: Vector3 = cand["n0"] as Vector3
		var stride_c: int = int(cand["stride"])
		var bones_c: PackedInt32Array = cand["bones"] as PackedInt32Array
		var weights_c: PackedFloat32Array = cand["weights"] as PackedFloat32Array
		var bs_map_c: Dictionary = cand["bs_map"] as Dictionary
		var bs_all_c: Array = cand["bs_all"] as Array

		var b_indices: PackedInt32Array = PackedInt32Array()
		var b_weights: PackedFloat32Array = PackedFloat32Array()
		if stride_c > 0 and bones_c.size() >= (vi_c + 1) * stride_c:
			var base_o: int = vi_c * stride_c
			for k_s: int in range(stride_c):
				var wk: float = weights_c[base_o + k_s]
				if wk > 0.0001:
					b_indices.append(bones_c[base_o + k_s])
					b_weights.append(wk)

		var morph_deltas: Dictionary = {}
		for m_name: Variant in bs_map_c.keys():
			var mn_s: String = String(m_name)
			var bsi_m: int = int(bs_map_c[mn_s])
			if bsi_m >= 0 and bsi_m < bs_all_c.size() and bs_all_c[bsi_m][Mesh.ARRAY_VERTEX] != null:
				var bsv: Vector3 = (bs_all_c[bsi_m][Mesh.ARRAY_VERTEX] as PackedVector3Array)[vi_c]
				var dlt: Vector3 = bsv if (bsv.length() < 0.25 and v0_c.length() > 0.5) else (bsv - v0_c)
				if dlt.length_squared() > 1.0e-10:
					morph_deltas[mn_s] = dlt

		var pid_s: String = String(sp_def[0])
		var side_f: float = float(sp_def[5])

		# Reinforce delicate anime shader-backed facial channels (nose_sculpt_*, brow_*, lip)
		if pid_s == "nose_tip":
			morph_deltas["Nose_Upturned"] = (morph_deltas.get("Nose_Upturned", Vector3.ZERO) as Vector3) + Vector3(0.0, 0.013, -0.003)
			morph_deltas["Nose_Petite"] = (morph_deltas.get("Nose_Petite", Vector3.ZERO) as Vector3) + Vector3(0.0, 0.002, 0.015)
		elif pid_s == "nose_bridge":
			morph_deltas["Nose_Bridge"] = (morph_deltas.get("Nose_Bridge", Vector3.ZERO) as Vector3) + Vector3(0.0, 0.004, -0.013)
			morph_deltas["Nose_Aquiline"] = (morph_deltas.get("Nose_Aquiline", Vector3.ZERO) as Vector3) + Vector3(0.0, -0.004, -0.011)
		elif pid_s.begins_with("nose_ala"):
			morph_deltas["Nose_Width"] = (morph_deltas.get("Nose_Width", Vector3.ZERO) as Vector3) + Vector3(side_f * 0.012, 0.0, 0.0)
		elif pid_s.begins_with("brow_arch"):
			morph_deltas["Brow_Arch"] = (morph_deltas.get("Brow_Arch", Vector3.ZERO) as Vector3) + Vector3(0.0, 0.014, 0.0)
			morph_deltas["Brow_Tilt"] = (morph_deltas.get("Brow_Tilt", Vector3.ZERO) as Vector3) + Vector3(side_f * 0.008, 0.010, 0.0)
			morph_deltas["Brow_Thick"] = (morph_deltas.get("Brow_Thick", Vector3.ZERO) as Vector3) + Vector3(0.0, 0.0, -0.012)
		elif pid_s == "lip_peak":
			morph_deltas["Mouth_Fullness"] = (morph_deltas.get("Mouth_Fullness", Vector3.ZERO) as Vector3) + Vector3(0.0, -0.005, -0.012)
		elif pid_s.begins_with("mouth_corner"):
			morph_deltas["Mouth_Width"] = (morph_deltas.get("Mouth_Width", Vector3.ZERO) as Vector3) + Vector3(side_f * 0.013, 0.0, 0.0)
			morph_deltas["Mouth_Smile"] = (morph_deltas.get("Mouth_Smile", Vector3.ZERO) as Vector3) + Vector3(0.0, 0.012, 0.0)
			morph_deltas["Mouth_Downturn"] = (morph_deltas.get("Mouth_Downturn", Vector3.ZERO) as Vector3) + Vector3(0.0, -0.012, 0.0)

		var idx_out: int = _sculpt_landmarks.size()
		_sculpt_landmarks.append({
			"id": pid_s,
			"label": String(sp_def[1]),
			"group": String(sp_def[2]),
			"patch": String(sp_def[3]),
			"mirror": String(sp_def[7]),
			"canon_pair": String(sp_def[8]),
			"param_key": String(sp_def[9]),
			"is_rail": (pid_s == "crown_height" or pid_s == "inseam_ratio"),
			"side_sign": side_f,
			"mi": cand["mi"],
			"v0": v0_c,
			"n0": n0_c,
			"b_indices": b_indices,
			"b_weights": b_weights,
			"morph_deltas": morph_deltas,
			"wp": Vector3.ZERO,
			"wn": Vector3.FORWARD,
			"anchor_sp": Vector2(-9999.0, -9999.0),
			"sp": Vector2(-9999.0, -9999.0),
			"drag_axis": Vector2.RIGHT,
			"show_label": false,
			"on_screen": false,
		})
		_sculpt_id_to_idx[pid_s] = idx_out

	_sculpt_basis_ready = not _sculpt_landmarks.is_empty()


static func _cand_bs_len(cand: Dictionary, bs_name: String) -> float:
	var bmap: Dictionary = cand["bs_map"] as Dictionary
	if not bmap.has(bs_name):
		return 0.0
	var idx: int = int(bmap[bs_name])
	var ball: Array = cand["bs_all"] as Array
	if idx < 0 or idx >= ball.size() or ball[idx][Mesh.ARRAY_VERTEX] == null:
		return 0.0
	var vi: int = int(cand["vi"])
	var v0: Vector3 = cand["v0"] as Vector3
	var bsv: Vector3 = (ball[idx][Mesh.ARRAY_VERTEX] as PackedVector3Array)[vi]
	var dlt: Vector3 = bsv if (bsv.length() < 0.25 and v0.length() > 0.5) else (bsv - v0)
	return dlt.length()


func _pick_basis_candidate(candidates: Array[Dictionary], mode_id: String, side_sign: float, ref_y: float, fwd_sign: float) -> Dictionary:
	var best: Dictionary = {}
	var best_score: float = -1.0e18
	for c: Dictionary in candidates:
		var v0: Vector3 = c["v0"] as Vector3
		var n0: Vector3 = c["n0"] as Vector3
		var fz: float = v0.z * fwd_sign
		var nf: float = n0.z * fwd_sign
		var score: float = -1.0e18

		match mode_id:
			"nose_tip":
				if absf(v0.x) < 0.008 and v0.y > 1.38 and v0.y < 1.50 and fz > 0.04 and nf > 0.15:
					score = fz * 14.0 + _cand_bs_len(c, "Nose_Upturned") * 40.0 + _cand_bs_len(c, "Nose_Petite") * 30.0
			"nose_bridge":
				if absf(v0.x) < 0.008 and v0.y > ref_y + 0.018 and v0.y < ref_y + 0.036 and fz > 0.03 and nf > 0.15:
					score = _cand_bs_len(c, "Nose_Bridge") * 60.0 + fz * 8.0
			"nose_ala":
				if v0.x * side_sign > 0.008 and absf(v0.x) < 0.024 and absf(v0.y - (ref_y - 0.003)) < 0.012 and fz > 0.035:
					score = _cand_bs_len(c, "Nose_Width") * 75.0 + fz * 6.0
			"lip_peak":
				if absf(v0.x) < 0.007 and v0.y < ref_y - 0.014 and v0.y > ref_y - 0.034 and fz > 0.03 and nf > 0.10:
					score = _cand_bs_len(c, "Mouth_Fullness") * 45.0 + fz * 10.0
			"chin_tip":
				if absf(v0.x) < 0.010 and v0.y < ref_y - 0.046 and v0.y > ref_y - 0.082 and fz > 0.02 and nf > 0.05:
					score = fz * 10.0 - absf(v0.y - (ref_y - 0.060)) * 18.0
			"mouth_corner":
				if v0.x * side_sign > 0.012 and absf(v0.x) < 0.034 and v0.y < ref_y - 0.014 and v0.y > ref_y - 0.036 and fz > 0.02:
					score = _cand_bs_len(c, "Mouth_Width") * 80.0 + fz * 4.0
			"brow_arch":
				if v0.x * side_sign > 0.020 and absf(v0.x) < 0.048 and v0.y > ref_y + 0.038 and v0.y < ref_y + 0.062 and fz > 0.03:
					score = _cand_bs_len(c, "Brow_Arch") * 70.0 + fz * 6.0 - absf(absf(v0.x) - 0.033) * 14.0
			"eye_canthus":
				if v0.x * side_sign > 0.034 and absf(v0.x) < 0.056 and v0.y > ref_y + 0.012 and v0.y < ref_y + 0.036 and fz > 0.015:
					score = _cand_bs_len(c, "Eye_Tilt_Up") * 75.0 + fz * 6.0
			"jaw_angle":
				if v0.x * side_sign > 0.036 and absf(v0.x) < 0.066 and v0.y < ref_y - 0.024 and v0.y > ref_y - 0.052 and fz > -0.01:
					score = _cand_bs_len(c, "Face_Square") * 65.0 + absf(v0.x) * 5.0 + fz * 4.0
			"shoulder":
				if v0.x * side_sign > 0.135 and absf(v0.x) < 0.210 and v0.y > 1.30 and v0.y < 1.375:
					score = absf(v0.x) * 14.0 + _cand_bs_len(c, "Body_Shoulder_Width") * 38.0
			"arm":
				if v0.x * side_sign > 0.165 and absf(v0.x) < 0.350 and v0.y > 1.07 and v0.y < 1.25:
					score = _cand_bs_len(c, "Body_Arm_Tone") * 95.0 + absf(v0.x) * 6.0 - absf(v0.y - 1.17) * 14.0
			"bust":
				if v0.x * side_sign > 0.042 and absf(v0.x) < 0.118 and v0.y > 1.14 and v0.y < 1.24 and fz > 0.05:
					score = _cand_bs_len(c, "Body_Bust_Size") * 55.0 + fz * 12.0 + absf(v0.x) * 6.0
			"waist":
				if v0.x * side_sign > 0.075 and absf(v0.x) < 0.145 and v0.y > 0.99 and v0.y < 1.055 and absf(fz) < 0.055:
					score = absf(v0.x) * 14.0 + _cand_bs_len(c, "Body_Waist_Taper") * 55.0 - absf(v0.y - 1.02) * 18.0
			"hip":
				if v0.x * side_sign > 0.110 and absf(v0.x) < 0.182 and v0.y > 0.855 and v0.y < 0.935 and absf(fz) < 0.060:
					score = absf(v0.x) * 16.0 + _cand_bs_len(c, "Body_Hip_Width") * 45.0 - absf(v0.y - 0.895) * 16.0
			"glute":
				if v0.x * side_sign > 0.032 and absf(v0.x) < 0.120 and v0.y > 0.77 and v0.y < 0.885 and fz < -0.045:
					score = _cand_bs_len(c, "Body_Glute_Volume") * 75.0 + (-fz) * 14.0 - absf(v0.y - 0.822) * 18.0
			"thigh":
				if v0.x * side_sign > 0.105 and absf(v0.x) < 0.185 and v0.y > 0.64 and v0.y < 0.74 and absf(fz) < 0.058:
					score = absf(v0.x) * 24.0 + _cand_bs_len(c, "Body_Thigh_Fullness") * 55.0 - absf(v0.y - 0.69) * 16.0
			"crown_top":
				if absf(v0.x) < 0.025 and v0.y > 1.54:
					score = v0.y * 10.0
			"pelvis_mid":
				if absf(v0.x) < 0.035 and v0.y > 0.84 and v0.y < 0.96 and fz > 0.02:
					score = 20.0 - absf(v0.y - 0.90) * 30.0 - absf(v0.x) * 20.0

		if score > best_score:
			best_score = score
			best = c
	return best


func _eval_landmark_world_pos_and_normal(lm: Dictionary, skel: Skeleton3D) -> Array[Vector3]:
	var mi: MeshInstance3D = lm["mi"] as MeshInstance3D
	var v_def: Vector3 = lm["v0"] as Vector3
	var n0: Vector3 = lm["n0"] as Vector3
	if not is_instance_valid(mi) or mi.mesh == null:
		return [v_def, n0]

	var mdeltas: Dictionary = lm["morph_deltas"] as Dictionary
	var mesh: Mesh = mi.mesh
	for bsi: int in range(mesh.get_blend_shape_count()):
		var w_bs: float = mi.get_blend_shape_value(bsi)
		if absf(w_bs) > 0.0001:
			var bsn: String = String(mesh.get_blend_shape_name(bsi))
			if mdeltas.has(bsn):
				v_def += (mdeltas[bsn] as Vector3) * w_bs

	var skin: Skin = mi.skin
	var b_idx_arr: PackedInt32Array = lm["b_indices"] as PackedInt32Array
	var b_w_arr: PackedFloat32Array = lm["b_weights"] as PackedFloat32Array
	var p_sk: Vector3 = Vector3.ZERO
	var n_sk: Vector3 = Vector3.ZERO
	var w_sum: float = 0.0
	var bone_cnt: int = skel.get_bone_count()
	var bind_cnt: int = skin.get_bind_count() if skin != null else 0

	if skin != null and bind_cnt > 0 and not b_idx_arr.is_empty():
		for k: int in range(b_idx_arr.size()):
			var bi_k: int = b_idx_arr[k]
			var wk: float = b_w_arr[k]
			if bi_k >= 0 and bi_k < bind_cnt:
				var sb_idx: int = skin.get_bind_bone(bi_k)
				if sb_idx < 0:
					sb_idx = skel.find_bone(skin.get_bind_name(bi_k))
				if sb_idx >= 0 and sb_idx < bone_cnt:
					var sm: Transform3D = skel.get_bone_global_pose(sb_idx) * skin.get_bind_pose(bi_k)
					p_sk += (sm * v_def) * wk
					n_sk += (sm.basis * n0) * wk
					w_sum += wk

	if w_sum <= 0.0001:
		p_sk = v_def
		n_sk = n0
	var skel_xf: Transform3D = skel.global_transform
	return [skel_xf * p_sk, (skel_xf.basis * n_sk).normalized()]


func _get_body_reference_world_pos(canon_pair: String, side_sign: float, wp_fallback: Vector3, skel: Skeleton3D) -> Vector3:
	var skel_xf: Transform3D = skel.global_transform
	match canon_pair:
		"arm":
			var ua_name: String = "LeftUpperArm" if side_sign > 0.0 else "RightUpperArm"
			var la_name: String = "LeftLowerArm" if side_sign > 0.0 else "RightLowerArm"
			var i_ua: int = skel.find_bone(ua_name)
			var i_la: int = skel.find_bone(la_name)
			if i_ua >= 0 and i_la >= 0:
				var p_ua: Vector3 = skel_xf * skel.get_bone_global_pose(i_ua).origin
				var p_la: Vector3 = skel_xf * skel.get_bone_global_pose(i_la).origin
				return p_ua.lerp(p_la, 0.45)
		"thigh":
			var ul_name: String = "LeftUpperLeg" if side_sign > 0.0 else "RightUpperLeg"
			var ll_name: String = "LeftLowerLeg" if side_sign > 0.0 else "RightLowerLeg"
			var i_ul: int = skel.find_bone(ul_name)
			var i_ll: int = skel.find_bone(ll_name)
			if i_ul >= 0 and i_ll >= 0:
				var p_ul: Vector3 = skel_xf * skel.get_bone_global_pose(i_ul).origin
				var p_ll: Vector3 = skel_xf * skel.get_bone_global_pose(i_ll).origin
				return p_ul.lerp(p_ll, 0.45)
	var hips_i: int = skel.find_bone("Hips")
	var spine_center: Vector3 = (skel_xf * skel.get_bone_global_pose(hips_i).origin) if hips_i >= 0 else Vector3.ZERO
	return Vector3(spine_center.x, wp_fallback.y, spine_center.z)


func _update_sculpt_3d_overlay() -> void:
	if _ui_hidden or not _sculpt_3d_enabled or not _is_sculpt_tab_active():
		return
	if princess == null or princess.appearance == null or _camera == null:
		return
	_ensure_sculpt_basis_cached()
	if not _sculpt_basis_ready:
		return
	var skel: Skeleton3D = princess.appearance.get_skeleton()
	if skel == null:
		return

	var vp_rect: Rect2 = get_viewport().get_visible_rect()
	var left_cut: float = vp_rect.size.x * 0.342
	var right_drawer_open: bool = (_studio_drawer != null and _studio_drawer.visible) or (_restyle_paintbox != null and _restyle_paintbox.visible)
	var right_cut: float = (vp_rect.size.x - 468.0) if right_drawer_open else (vp_rect.size.x - 16.0)
	var grp: String = _get_active_sculpt_group()

	if grp == "face":
		_stadiometer_visible = false
		for i: int in range(_sculpt_landmarks.size()):
			var lm: Dictionary = _sculpt_landmarks[i]
			if String(lm["group"]) != "face":
				lm["on_screen"] = false
				continue
			var wn_pair: Array[Vector3] = _eval_landmark_world_pos_and_normal(lm, skel)
			var wp: Vector3 = wn_pair[0] + wn_pair[1] * 0.0022
			var wn: Vector3 = wn_pair[1]
			lm["wp"] = wp
			lm["wn"] = wn
			if _camera.is_position_behind(wp):
				lm["on_screen"] = false
				continue
			var to_cam: Vector3 = (_camera.global_position - wp).normalized()
			var sp: Vector2 = _camera.unproject_position(wp)
			lm["anchor_sp"] = sp
			lm["sp"] = sp
			lm["on_screen"] = (wn.dot(to_cam) > -0.06) and (sp.x >= left_cut) and (sp.x <= right_cut) and (sp.y >= 16.0) and (sp.y <= vp_rect.size.y - 16.0)
	else:
		# Orthogonal Option-A Outer-Silhouette Calipers + Vertical Stadiometer Rail
		var skel_xf: Transform3D = skel.global_transform
		var hips_i: int = skel.find_bone("Hips")
		var hips_ws: Vector3 = (skel_xf * skel.get_bone_global_pose(hips_i).origin) if hips_i >= 0 else Vector3(0.0, 0.90, 0.0)
		var live_crown_m: float = princess.appearance.get_predicted_crown_height_m()
		var crown_ws: Vector3 = Vector3(hips_ws.x, live_crown_m, hips_ws.z)
		var foot_ws: Vector3 = Vector3(hips_ws.x, maxf(0.0, princess.appearance.get_predicted_foot_sole_y_m()), hips_ws.z)

		var center_sp: Vector2 = _camera.unproject_position(hips_ws)
		_stadiometer_center_x = center_sp.x
		var crown_sp: Vector2 = _camera.unproject_position(crown_ws)
		var foot_sp: Vector2 = _camera.unproject_position(foot_ws)
		var max_body_x: float = center_sp.x + 70.0
		var yaw_rad_b: float = deg_to_rad(_turntable_yaw_deg)
		var side_amt: float = absf(sin(yaw_rad_b))
		var front_cos: float = cos(deg_to_rad(_turntable_yaw_deg - 180.0))
		var is_side_view: bool = side_amt > 0.68
		var cam_right_ws: Vector3 = _camera.global_transform.basis.x
		var rig_right_ws: Vector3 = (skel_xf.basis.x).normalized()
		var rig_fwd_ws: Vector3 = -(skel_xf.basis.z).normalized()
		var front_screen_sign: float = 1.0 if rig_fwd_ws.dot(cam_right_ws) >= 0.0 else -1.0

		# Pass 1: Evaluate non-rail body landmarks & outer-silhouette caliper offsets
		for i_b: int in range(_sculpt_landmarks.size()):
			var lm_b: Dictionary = _sculpt_landmarks[i_b]
			if String(lm_b["group"]) != "body":
				lm_b["on_screen"] = false
				continue
			if bool(lm_b["is_rail"]):
				continue

			var wn_b: Array[Vector3] = _eval_landmark_world_pos_and_normal(lm_b, skel)
			var wp_b: Vector3 = wn_b[0]
			var nrm_b: Vector3 = wn_b[1]
			var cpair: String = String(lm_b["canon_pair"])
			var s_sign: float = float(lm_b["side_sign"])
			var ref_ws: Vector3 = _get_body_reference_world_pos(cpair, s_sign, wp_b, skel)

			# In Front / mild-3/4 views, slide Bust calipers smoothly from anterior apex onto outer lateral bust contour
			if cpair == "bust" and front_cos > -0.20:
				var lat_blend: float = 1.0 - clampf((side_amt - 0.18) / 0.40, 0.0, 1.0)
				wp_b += rig_right_ws * (s_sign * 0.056 * lat_blend)

			# In 3/4 & Side views (front hemisphere), anchor Glutes cleanly on the visible posterior glute contour edge
			if cpair == "glute" and front_cos >= -0.15 and side_amt > 0.28:
				var glute_back_d: float = maxf(0.088, absf((wp_b - ref_ws).dot(rig_fwd_ws)))
				var back_lat_dir: Vector3 = (-cam_right_ws * front_screen_sign).normalized()
				wp_b = ref_ws - rig_fwd_ws * glute_back_d + back_lat_dir * (0.048 * (1.0 - side_amt * 0.55))

			# In Side Profile view, shift radial cylinder handles (arm, waist, thigh) onto the visible anterior contour edge
			if is_side_view and (cpair == "waist" or cpair == "thigh" or cpair == "arm"):
				var rad_est: float = maxf(0.035, Vector2(wp_b.x - ref_ws.x, wp_b.z - ref_ws.z).length() * 0.88)
				wp_b = ref_ws + rig_fwd_ws * rad_est

			lm_b["wp"] = wp_b
			lm_b["wn"] = nrm_b
			if _camera.is_position_behind(wp_b):
				lm_b["on_screen"] = false
				continue

			var raw_sp: Vector2 = _camera.unproject_position(wp_b)
			var ref_sp: Vector2 = _camera.unproject_position(ref_ws)
			max_body_x = maxf(max_body_x, raw_sp.x)

			var to_cam_b: Vector3 = (_camera.global_position - wp_b).normalized()
			var facing_b: bool = true
			if cpair == "glute":
				facing_b = (side_amt > 0.28) or (front_cos < -0.15)
			elif cpair == "bust":
				facing_b = (front_cos > -0.25) and (nrm_b.dot(to_cam_b) > -0.26 or side_amt > 0.45)

			# Compute screen-space outward caliper & 1-to-1 drag axis
			var mdeltas_b: Dictionary = lm_b["morph_deltas"] as Dictionary
			var pkey_b: String = String(lm_b["param_key"])
			var morph_probe_key: String = "Body_Waist_Fullness" if pkey_b == "__bipolar_waist__" else pkey_b
			var d3_local: Vector3 = mdeltas_b.get(morph_probe_key, Vector3.ZERO) as Vector3
			var d3_ws: Vector3 = skel_xf.basis * d3_local
			var proj_delta: Vector2 = _camera.unproject_position(wp_b + d3_ws * 2.0) - raw_sp

			var radial_2d: Vector2 = raw_sp - ref_sp
			if cpair != "bust" and cpair != "glute":
				radial_2d.y *= 0.22
			var fallback_dir: Vector2 = Vector2(front_screen_sign, 0.0) if is_side_view else Vector2(-1.0 if raw_sp.x < center_sp.x else 1.0, 0.0)
			if cpair == "glute" and front_cos >= -0.15:
				fallback_dir = Vector2(-front_screen_sign, 0.0)
			var out_2d: Vector2 = radial_2d.normalized() if radial_2d.length() > 2.0 else fallback_dir

			var axis_2d: Vector2 = out_2d
			if cpair == "glute" and front_cos >= -0.15:
				var back_2d: Vector2 = Vector2(-front_screen_sign, 0.08).normalized()
				out_2d = back_2d
				axis_2d = proj_delta.normalized() if (proj_delta.length() > 3.5 and proj_delta.dot(back_2d) > 0.2) else back_2d
			elif cpair == "bust" and side_amt > 0.48 and proj_delta.length() > 4.2:
				axis_2d = proj_delta.normalized()
				out_2d = axis_2d
			elif (cpair == "bust" or cpair == "glute") and proj_delta.length() > 4.2 and proj_delta.normalized().dot(out_2d) > 0.25:
				axis_2d = (out_2d * 0.55 + proj_delta.normalized() * 0.45).normalized()
			elif proj_delta.length() > 5.0 and proj_delta.normalized().dot(out_2d) > 0.35:
				axis_2d = (out_2d * 0.65 + proj_delta.normalized() * 0.35).normalized()

			var caliper_sp: Vector2 = raw_sp + out_2d * 15.0
			lm_b["anchor_sp"] = raw_sp
			lm_b["sp"] = caliper_sp
			lm_b["drag_axis"] = axis_2d
			lm_b["show_label"] = false
			lm_b["on_screen"] = facing_b and (caliper_sp.x >= left_cut + 8.0) and (caliper_sp.x <= right_cut - 10.0) and (caliper_sp.y >= 20.0) and (caliper_sp.y <= vp_rect.size.y - 24.0)

		# Pass 2: De-duplicate overlapping L/R mirror calipers in Side/3-4 views & pick primary stage-left label side
		var pair_map: Dictionary = {}
		for i_p: int in range(_sculpt_landmarks.size()):
			var lm_p: Dictionary = _sculpt_landmarks[i_p]
			if String(lm_p["group"]) != "body" or bool(lm_p["is_rail"]) or not bool(lm_p["on_screen"]):
				continue
			var cp_k: String = String(lm_p["canon_pair"])
			if not pair_map.has(cp_k):
				pair_map[cp_k] = []
			(pair_map[cp_k] as Array).append(i_p)

		for cp_key: Variant in pair_map.keys():
			var idxs: Array = pair_map[cp_key] as Array
			if idxs.size() == 2:
				var lm0: Dictionary = _sculpt_landmarks[int(idxs[0])]
				var lm1: Dictionary = _sculpt_landmarks[int(idxs[1])]
				var sp0: Vector2 = lm0["sp"] as Vector2
				var sp1: Vector2 = lm1["sp"] as Vector2
				var cpair_s: String = String(cp_key)
				if sp0.distance_to(sp1) < 38.0 or cpair_s == "glute" or (cpair_s == "bust" and side_amt > 0.48) or is_side_view:
					# Keep only the camera-nearer / outer-contour twin so two diamonds never overlap
					var d0: float = (lm0["wp"] as Vector3).distance_to(_camera.global_position)
					var d1: float = (lm1["wp"] as Vector3).distance_to(_camera.global_position)
					if cpair_s == "glute":
						# Keep the twin furthest toward the posterior silhouette contour on screen
						var back_sign: float = -front_screen_sign
						if (sp0.x - center_sp.x) * back_sign >= (sp1.x - center_sp.x) * back_sign:
							lm1["on_screen"] = false
							lm0["show_label"] = true
						else:
							lm0["on_screen"] = false
							lm1["show_label"] = true
					elif d0 <= d1:
						lm1["on_screen"] = false
						lm0["show_label"] = true
					else:
						lm0["on_screen"] = false
						lm1["show_label"] = true
				else:
					# Both L and R outer-silhouette calipers visible: label the stage-left caliper so stage-right stays clear for Stadiometer Rail
					if sp0.x <= sp1.x:
						lm0["show_label"] = true
					else:
						lm1["show_label"] = true
			elif idxs.size() == 1:
				_sculpt_landmarks[int(idxs[0])]["show_label"] = true

		# Pass 3: Position Vertical Stadiometer Rail (`Crown Height` & `Leg Ratio`) cleanly to stage-right of Princess & right-side tags
		var has_right_contour_tag: bool = false
		for lm_chk: Dictionary in _sculpt_landmarks:
			if bool(lm_chk["on_screen"]) and String(lm_chk["group"]) == "body" and not bool(lm_chk["is_rail"]) and bool(lm_chk["show_label"]):
				if (lm_chk["sp"] as Vector2).x >= center_sp.x + 2.0:
					has_right_contour_tag = true
					break
		var tone_card_top: float = (vp_rect.size.y - 246.0) if (_tailor_pins_card != null and _tailor_pins_card.visible) else vp_rect.size.y
		var rail_max_x: float = (vp_rect.size.x - 256.0) if (foot_sp.y > tone_card_top and _tailor_pins_card != null and _tailor_pins_card.visible) else (right_cut - 118.0)
		var rail_pad_x: float = 136.0 if has_right_contour_tag else 86.0
		_stadiometer_x = clampf(max_body_x + rail_pad_x, center_sp.x + 158.0, maxf(center_sp.x + 162.0, rail_max_x))
		_stadiometer_y_crown = clampf(crown_sp.y, 58.0, vp_rect.size.y - 120.0)
		_stadiometer_y_foot = clampf(foot_sp.y, _stadiometer_y_crown + 80.0, vp_rect.size.y - 28.0)
		_stadiometer_y_hips = clampf(center_sp.y, _stadiometer_y_crown + 36.0, _stadiometer_y_foot - 36.0)
		_stadiometer_visible = (_stadiometer_x >= left_cut + 40.0 and _stadiometer_x <= right_cut - 20.0)

		if _sculpt_id_to_idx.has("crown_height"):
			var lm_cr: Dictionary = _sculpt_landmarks[int(_sculpt_id_to_idx["crown_height"])]
			lm_cr["wp"] = crown_ws
			lm_cr["anchor_sp"] = crown_sp
			lm_cr["sp"] = Vector2(_stadiometer_x, _stadiometer_y_crown)
			lm_cr["drag_axis"] = Vector2(0.0, -1.0)
			lm_cr["show_label"] = true
			lm_cr["on_screen"] = _stadiometer_visible
		if _sculpt_id_to_idx.has("inseam_ratio"):
			var lm_in: Dictionary = _sculpt_landmarks[int(_sculpt_id_to_idx["inseam_ratio"])]
			lm_in["wp"] = hips_ws
			lm_in["anchor_sp"] = center_sp
			lm_in["sp"] = Vector2(_stadiometer_x, _stadiometer_y_hips)
			lm_in["drag_axis"] = Vector2(0.0, -1.0)
			lm_in["show_label"] = true
			lm_in["on_screen"] = _stadiometer_visible

	if _sculpt_overlay_canvas != null and _sculpt_overlay_canvas.visible:
		_sculpt_overlay_canvas.queue_redraw()


func _find_pin_at_screen_pos(pos: Vector2) -> String:
	var best_id: String = ""
	var best_d2: float = SCULPT_HIT_RADIUS_PX * SCULPT_HIT_RADIUS_PX
	var grp: String = _get_active_sculpt_group()
	for lm: Dictionary in _sculpt_landmarks:
		if not bool(lm["on_screen"]) or String(lm["group"]) != grp:
			continue
		var d2: float = pos.distance_squared_to(lm["sp"] as Vector2)
		if d2 <= best_d2:
			best_d2 = d2
			best_id = String(lm["id"])
	return best_id


func _begin_body_handle_drag(hit_id: String, start_px: Vector2) -> void:
	if not _sculpt_id_to_idx.has(hit_id):
		return
	var lm: Dictionary = _sculpt_landmarks[int(_sculpt_id_to_idx[hit_id])]
	var p_key: String = String(lm.get("param_key", ""))
	if p_key.is_empty() or not BODY_HANDLE_SPECS.has(p_key):
		return
	_push_undo_snapshot()
	_mark_dirty(true)
	_sculpt_dragging_id = hit_id
	_body_drag_param_key = p_key
	_focused_body_param = p_key
	_body_drag_anchor_px = start_px
	_body_drag_start_val = get_body_handle_param_value(p_key)
	var ax: Vector2 = lm.get("drag_axis", Vector2.RIGHT) as Vector2
	_body_drag_screen_axis = ax.normalized() if ax.length_squared() > 0.001 else Vector2.RIGHT
	_is_orbiting = false
	var cur_ro: String = _format_body_param_readout(p_key, _body_drag_start_val)
	_sculpt_last_readout = "%s: %s  •  Isolated" % [String(lm["label"]), cur_ro]
	_sync_active_body_zone_highlight()
	_refresh_body_readouts_and_tone_pad()
	if _sculpt_overlay_canvas != null:
		_sculpt_overlay_canvas.queue_redraw()


func _update_body_handle_drag(cur_px: Vector2) -> void:
	if _sculpt_dragging_id.is_empty() or _body_drag_param_key.is_empty() or not BODY_HANDLE_SPECS.has(_body_drag_param_key):
		return
	var spec: Dictionary = BODY_HANDLE_SPECS[_body_drag_param_key] as Dictionary
	var scale_px: float = maxf(30.0, float(spec["scale_px"]))
	var projected_px: float = (cur_px - _body_drag_anchor_px).dot(_body_drag_screen_axis)
	var span_v: float = 0.30 if _body_drag_param_key == "height_meters" else 1.0
	var next_val: float = _body_drag_start_val + (projected_px / scale_px) * span_v
	set_body_handle_param_value(_body_drag_param_key, next_val)
	_apply_profile_to_princess(false)
	if _body_drag_param_key == "height_meters" and not _manual_panned and _cam_dist_target > 2.2:
		set_camera_preset("full")
	_sync_ui_from_profile()
	_sync_active_body_zone_highlight()
	var eff_v: float = get_body_handle_param_value(_body_drag_param_key)
	_sculpt_last_readout = "%s: %s  •  Isolated" % [String(spec["label"]), _format_body_param_readout(_body_drag_param_key, eff_v)]


func drag_body_handle_from_to(handle_id: String, start_px: Vector2, end_px: Vector2) -> void:
	_ensure_sculpt_basis_cached()
	_update_sculpt_3d_overlay()
	_begin_body_handle_drag(handle_id, start_px)
	_update_body_handle_drag(end_px)
	_sculpt_dragging_id = ""
	_body_drag_param_key = ""
	_sync_active_body_zone_highlight()


func _handle_sculpt_3d_input(event: InputEvent, left_edge: float) -> bool:
	if _ui_hidden or not _sculpt_3d_enabled or not _is_sculpt_tab_active():
		return false

	var grp: String = _get_active_sculpt_group()

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and grp == "body" and mb.position.x >= left_edge:
			var r_hit: String = _find_pin_at_screen_pos(mb.position)
			if not r_hit.is_empty() and _sculpt_id_to_idx.has(r_hit):
				var r_lm: Dictionary = _sculpt_landmarks[int(_sculpt_id_to_idx[r_hit])]
				var r_pkey: String = String(r_lm.get("param_key", ""))
				if not r_pkey.is_empty():
					reset_single_body_param(r_pkey)
					return true

		if mb.button_index == MOUSE_BUTTON_LEFT:
			if not mb.pressed:
				if not _sculpt_dragging_id.is_empty():
					_sculpt_dragging_id = ""
					_body_drag_param_key = ""
					if princess != null and princess.has_method("set_live_sculpt_drag_active"):
						princess.set_live_sculpt_drag_active(false)
					_sync_active_body_zone_highlight()
					_refresh_body_readouts_and_tone_pad()
					if _sculpt_overlay_canvas != null:
						_sculpt_overlay_canvas.queue_redraw()
					return true
				return false
			if mb.position.x < left_edge:
				return false
			var hit_id: String = _find_pin_at_screen_pos(mb.position)
			if hit_id.is_empty():
				return false
			var lm_hit: Dictionary = _sculpt_landmarks[int(_sculpt_id_to_idx[hit_id])]
			if String(lm_hit["group"]) == "body":
				var b_pkey: String = String(lm_hit.get("param_key", ""))
				if mb.double_click and not b_pkey.is_empty():
					reset_single_body_param(b_pkey)
					return true
				_begin_body_handle_drag(hit_id, mb.position)
				if princess != null and princess.has_method("set_live_sculpt_drag_active"):
					princess.set_live_sculpt_drag_active(true)
				return true

			# Face & Eyes Cholesky Landmark Pins
			if mb.alt_pressed:
				toggle_sculpt_pin(hit_id)
				return true
			if _sculpt_pinned_ids.has(hit_id):
				_set_toast("♦ %s is Pinned — Alt+Click pin to unlock before dragging" % String(lm_hit["label"]))
				return true
			_push_undo_snapshot()
			_mark_dirty(true)
			_sculpt_dragging_id = hit_id
			_is_orbiting = false
			_sculpt_last_readout = "L-Drag XY  •  Shift: Depth"
			_set_toast("Sculpting %s — Shift+Drag for Depth, Alt+Click to Lock Pin" % String(lm_hit["label"]))
			if _sculpt_overlay_canvas != null:
				_sculpt_overlay_canvas.queue_redraw()
			return true

	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if not _sculpt_dragging_id.is_empty():
			if not _body_drag_param_key.is_empty():
				_update_body_handle_drag(mm.position)
			else:
				_apply_sculpt_landmark_drag(_sculpt_dragging_id, mm.relative, mm.shift_pressed)
			return true
		if not _is_orbiting and not _is_panning and mm.position.x >= left_edge:
			var hov: String = _find_pin_at_screen_pos(mm.position)
			if hov != _sculpt_hovered_id:
				_sculpt_hovered_id = hov
				if _root_control != null:
					_root_control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not hov.is_empty() else Control.CURSOR_ARROW
				_sync_active_body_zone_highlight()
				_refresh_body_readouts_and_tone_pad()
				if _sculpt_overlay_canvas != null:
					_sculpt_overlay_canvas.queue_redraw()

	return false


func _get_sculpt_mode_value(mode_key: String) -> float:
	if profile == null:
		return 0.0
	return profile.get_morph(mode_key)


func _set_sculpt_mode_value(mode_key: String, val: float) -> void:
	if profile == null:
		return
	profile.set_morph(mode_key, val)


static func _cholesky_factor(mat_ata: PackedFloat64Array, cols: int, lambda_reg: float) -> PackedFloat64Array:
	var l_mat: PackedFloat64Array = PackedFloat64Array()
	l_mat.resize(cols * cols)
	l_mat.fill(0.0)
	for i: int in range(cols):
		for j: int in range(i + 1):
			var q: float = mat_ata[i * cols + j] + (lambda_reg if i == j else 0.0)
			for k: int in range(j):
				q -= l_mat[i * cols + k] * l_mat[j * cols + k]
			l_mat[i * cols + j] = sqrt(maxf(q, 1.0e-12)) if i == j else (q / l_mat[j * cols + j])
	return l_mat


static func _cholesky_solve(l_mat: PackedFloat64Array, rhs: PackedFloat64Array, cols: int) -> PackedFloat64Array:
	var y_vec: PackedFloat64Array = PackedFloat64Array()
	var x_vec: PackedFloat64Array = PackedFloat64Array()
	y_vec.resize(cols)
	x_vec.resize(cols)
	for i: int in range(cols):
		var v: float = rhs[i]
		for k: int in range(i):
			v -= l_mat[i * cols + k] * y_vec[k]
		y_vec[i] = v / l_mat[i * cols + i]
	for ii: int in range(cols):
		var i_rev: int = cols - 1 - ii
		var v2: float = y_vec[i_rev]
		for k2: int in range(i_rev + 1, cols):
			v2 -= l_mat[k2 * cols + i_rev] * x_vec[k2]
		x_vec[i_rev] = v2 / l_mat[i_rev * cols + i_rev]
	return x_vec


func _apply_sculpt_landmark_drag(pin_id: String, pixel_delta: Vector2, depth_mode: bool) -> void:
	_ensure_sculpt_basis_cached()
	if profile == null or princess == null or _camera == null or not _sculpt_id_to_idx.has(pin_id):
		return
	if pixel_delta.length_squared() < 0.01:
		return

	var drag_lm: Dictionary = _sculpt_landmarks[int(_sculpt_id_to_idx[pin_id])]
	var grp: String = String(drag_lm["group"])

	# Strict 1-to-1 Orthogonal Body Handle Drag (Zero Cross-Parameter Leakage!)
	if grp == "body":
		_update_sculpt_3d_overlay()
		var p_key_b: String = String(drag_lm.get("param_key", ""))
		if p_key_b.is_empty() or not BODY_HANDLE_SPECS.has(p_key_b):
			return
		var spec_b: Dictionary = BODY_HANDLE_SPECS[p_key_b] as Dictionary
		var axis_b: Vector2 = drag_lm.get("drag_axis", Vector2.RIGHT) as Vector2
		if axis_b.length_squared() < 0.001:
			axis_b = Vector2(0.0, -1.0) if bool(drag_lm["is_rail"]) else Vector2(-1.0 if float(drag_lm["side_sign"]) > 0.0 else 1.0, 0.0)
		var proj_b: float = (-pixel_delta.y if depth_mode else pixel_delta.dot(axis_b.normalized()))
		var scale_b: float = maxf(30.0, float(spec_b["scale_px"]))
		var span_b: float = 0.30 if p_key_b == "height_meters" else 1.0
		var cur_b: float = get_body_handle_param_value(p_key_b)
		set_body_handle_param_value(p_key_b, cur_b + (proj_b / scale_b) * span_b)
		_focused_body_param = p_key_b
		_apply_profile_to_princess(false)
		_sync_ui_from_profile()
		_sync_active_body_zone_highlight()
		var eff_b: float = get_body_handle_param_value(p_key_b)
		_sculpt_last_readout = "%s: %s  •  Isolated" % [String(spec_b["label"]), _format_body_param_readout(p_key_b, eff_b)]
		return

	# Promote discrete jaw preset to continuous 4-morph jaw basis when sculpting jawline/chin
	if grp == "face" and (pin_id.begins_with("jaw_") or pin_id == "chin_tip") and profile.jaw_shape != &"pointy":
		var mapped_jaw: String = String(PrincessAppearance.JAW_MORPH_MAP.get(profile.jaw_shape, ""))
		if not mapped_jaw.is_empty():
			profile.set_morph(mapped_jaw, 1.0)
		profile.jaw_shape = &"pointy"

	# Convert screen-pixel delta into world-space 3D displacement at the landmark's depth, then into rig-local rest space
	var vp_h: float = maxf(200.0, get_viewport().get_visible_rect().size.y)
	var wp_lm: Vector3 = drag_lm["wp"] as Vector3
	var dist_cam: float = maxf(0.25, wp_lm.distance_to(_camera.global_position))
	var m_per_px: float = (2.0 * dist_cam * tan(deg_to_rad(_camera.fov) * 0.5)) / vp_h
	var gain: float = 1.45

	var cam_b: Basis = _camera.global_transform.basis
	var delta_ws: Vector3 = Vector3.ZERO
	if depth_mode:
		delta_ws = cam_b.z * (-pixel_delta.y * m_per_px * gain * 1.25)
	else:
		delta_ws = (cam_b.x * pixel_delta.x - cam_b.y * pixel_delta.y) * (m_per_px * gain)

	var skel: Skeleton3D = princess.appearance.get_skeleton()
	var inv_rig_basis: Basis = skel.global_transform.basis.orthonormalized().transposed() if skel != null else Basis.IDENTITY
	var delta_local: Vector3 = inv_rig_basis * delta_ws

	var patch_id: String = String(drag_lm["patch"])
	var raw_modes: Array = SCULPT_PATCH_MODES.get(patch_id, []) as Array
	var cols: int = raw_modes.size()

	var patch_lms: Array[Dictionary] = []
	for lm_c: Dictionary in _sculpt_landmarks:
		if String(lm_c["patch"]) == patch_id:
			patch_lms.append(lm_c)
	var n_lm: int = patch_lms.size()
	if n_lm == 0 or cols == 0:
		return

	var rows: int = n_lm * 3
	var a_mat: PackedFloat64Array = PackedFloat64Array()
	var w_rows: PackedFloat64Array = PackedFloat64Array()
	var d_rows: PackedFloat64Array = PackedFloat64Array()
	a_mat.resize(rows * cols)
	a_mat.fill(0.0)
	w_rows.resize(rows)
	d_rows.resize(rows)
	d_rows.fill(0.0)

	var mirror_drag_id: String = String(drag_lm.get("mirror", ""))
	var delta_cm: Vector3 = delta_local * 100.0
	var mirror_delta_cm: Vector3 = Vector3(-delta_cm.x, delta_cm.y, delta_cm.z)

	for i: int in range(n_lm):
		var lm_i: Dictionary = patch_lms[i]
		var lid: String = String(lm_i["id"])
		var mdeltas_i: Dictionary = lm_i["morph_deltas"] as Dictionary
		var is_pinned_i: bool = _sculpt_pinned_ids.has(lid)
		var is_drag_i: bool = (lid == pin_id) or (not mirror_drag_id.is_empty() and lid == mirror_drag_id)
		var row_w: float = SCULPT_PIN_WEIGHT if is_pinned_i else (SCULPT_DRAG_WEIGHT if is_drag_i else SCULPT_FREE_WEIGHT)

		for axis_k: int in range(3):
			w_rows[3 * i + axis_k] = row_w

		if lid == pin_id:
			d_rows[3 * i + 0] = delta_cm.x
			d_rows[3 * i + 1] = delta_cm.y
			d_rows[3 * i + 2] = delta_cm.z
		elif not mirror_drag_id.is_empty() and lid == mirror_drag_id:
			d_rows[3 * i + 0] = mirror_delta_cm.x
			d_rows[3 * i + 1] = mirror_delta_cm.y
			d_rows[3 * i + 2] = mirror_delta_cm.z

		for j: int in range(cols):
			var m_entry: Array = raw_modes[j] as Array
			var m_key: String = String(m_entry[0])
			if mdeltas_i.has(m_key):
				var dv_cm: Vector3 = (mdeltas_i[m_key] as Vector3) * 100.0
				a_mat[(3 * i + 0) * cols + j] = dv_cm.x
				a_mat[(3 * i + 1) * cols + j] = dv_cm.y
				a_mat[(3 * i + 2) * cols + j] = dv_cm.z

	var ata: PackedFloat64Array = PackedFloat64Array()
	var rhs1: PackedFloat64Array = PackedFloat64Array()
	ata.resize(cols * cols)
	ata.fill(0.0)
	rhs1.resize(cols)
	rhs1.fill(0.0)

	for i_c: int in range(cols):
		for j_c: int in range(i_c + 1):
			var acc: float = 0.0
			for r: int in range(rows):
				acc += w_rows[r] * a_mat[r * cols + i_c] * a_mat[r * cols + j_c]
			ata[i_c * cols + j_c] = acc
			ata[j_c * cols + i_c] = acc
		var b_acc: float = 0.0
		for r2: int in range(rows):
			b_acc += a_mat[r2 * cols + i_c] * w_rows[r2] * d_rows[r2]
		rhs1[i_c] = b_acc

	var l_fac: PackedFloat64Array = _cholesky_factor(ata, cols, SCULPT_LAMBDA)
	var x_sol: PackedFloat64Array = _cholesky_solve(l_fac, rhs1, cols)

	for i_s: int in range(n_lm):
		var lid_s: String = String(patch_lms[i_s]["id"])
		var is_drag_s: bool = (lid_s == pin_id) or (not mirror_drag_id.is_empty() and lid_s == mirror_drag_id)
		if is_drag_s or _sculpt_pinned_ids.has(lid_s):
			continue
		for axis_s: int in range(3):
			var r_s: int = 3 * i_s + axis_s
			var pred: float = 0.0
			for j_s: int in range(cols):
				pred += a_mat[r_s * cols + j_s] * x_sol[j_s]
			d_rows[r_s] = -0.65 * pred

	var rhs2: PackedFloat64Array = PackedFloat64Array()
	rhs2.resize(cols)
	rhs2.fill(0.0)
	for i_c2: int in range(cols):
		var b2: float = 0.0
		for r3: int in range(rows):
			b2 += a_mat[r3 * cols + i_c2] * w_rows[r3] * d_rows[r3]
		rhs2[i_c2] = b2
	x_sol = _cholesky_solve(l_fac, rhs2, cols)

	var drag_mdeltas: Dictionary = drag_lm["morph_deltas"] as Dictionary
	var dominant_key: String = ""
	var dominant_val: float = 0.0
	var dominant_score: float = -1.0
	for j_u: int in range(cols):
		var m_entry_u: Array = raw_modes[j_u] as Array
		var m_key_u: String = String(m_entry_u[0])
		var min_u: float = float(m_entry_u[1])
		var max_u: float = float(m_entry_u[2])
		var dx_j: float = clampf(x_sol[j_u], -0.18, 0.18)
		var cur_v: float = _get_sculpt_mode_value(m_key_u)
		var next_v: float = clampf(cur_v + dx_j, min_u, max_u)
		_set_sculpt_mode_value(m_key_u, next_v)
		var lm_infl: float = (drag_mdeltas[m_key_u] as Vector3).length() if drag_mdeltas.has(m_key_u) else 0.0
		var ro_score: float = lm_infl * (absf(next_v - cur_v) * 6.0 + absf(next_v))
		if ro_score > dominant_score and lm_infl > 1.0e-4:
			dominant_score = ro_score
			dominant_key = m_key_u
			dominant_val = next_v

	if pin_id.begins_with("brow_arch"):
		profile.brow_pos_y = clampf(profile.brow_pos_y + delta_local.y * 14.0, -1.0, 1.0)

	_apply_profile_to_princess(false)
	_sync_ui_from_profile()
	if not dominant_key.is_empty():
		var pretty_k: String = dominant_key.replace("Face_", "").replace("_", " ").capitalize()
		_sculpt_last_readout = "%s  %+.2f%s" % [pretty_k, dominant_val, " (Depth)" if depth_mode else ""]


func _draw_caliper_chevron(center: Vector2, dir: Vector2, dist: float, arm: float, col: Color, width: float = 1.8) -> void:
	var n: Vector2 = dir.normalized()
	var p_perp: Vector2 = Vector2(-n.y, n.x)
	var tip: Vector2 = center + n * dist
	_sculpt_overlay_canvas.draw_line(tip, tip - n * arm + p_perp * (arm * 0.72), col, width, true)
	_sculpt_overlay_canvas.draw_line(tip, tip - n * arm - p_perp * (arm * 0.72), col, width, true)


func _draw_sculpt_3d_canvas() -> void:
	if _sculpt_overlay_canvas == null or _ui_hidden or not _sculpt_3d_enabled or not _is_sculpt_tab_active():
		return

	var col_plum: Color = Color(0.10, 0.06, 0.12, 0.94)
	var col_gold: Color = Color(0.95, 0.82, 0.48, 1.0)
	var col_gold_dim: Color = Color(0.92, 0.78, 0.46, 0.52)
	var col_gold_bright: Color = Color(0.99, 0.93, 0.74, 1.0)
	var col_ivory: Color = Color(0.98, 0.95, 0.90, 1.0)
	var col_emerald: Color = Color(0.24, 0.88, 0.60, 1.0)
	var col_ruby: Color = Color(0.84, 0.18, 0.32, 1.0)
	var grp: String = _get_active_sculpt_group()

	if grp == "body":
		# 1. Draw Vertical Stadiometer Rail (Crown Height & Pelvis / Leg Ratio)
		if _stadiometer_visible:
			var rx: float = _stadiometer_x
			var y_top: float = _stadiometer_y_crown
			var y_bot: float = _stadiometer_y_foot
			_sculpt_overlay_canvas.draw_line(Vector2(rx, y_top), Vector2(rx, y_bot), Color(0.10, 0.06, 0.12, 0.78), 6.0, true)
			_sculpt_overlay_canvas.draw_line(Vector2(rx, y_top), Vector2(rx, y_bot), col_gold_dim, 2.0, true)
			_sculpt_overlay_canvas.draw_line(Vector2(rx - 9.0, y_bot), Vector2(rx + 9.0, y_bot), col_gold, 1.8, true)
			var n_ticks: int = 16
			for ti: int in range(1, n_ticks):
				var ty: float = lerpf(y_top, y_bot, float(ti) / float(n_ticks))
				var tw: float = 6.0 if (ti % 4 == 0) else 3.2
				_sculpt_overlay_canvas.draw_line(Vector2(rx - tw, ty), Vector2(rx, ty), Color(0.95, 0.82, 0.48, 0.38), 1.0, true)

		var active_body_p: String = _get_active_body_highlight_param()
		var used_pill_rects: Array[Rect2] = []

		# 2. Draw Option-A Outer-Silhouette Caliper Handles + Stadiometer Diamond Handles
		for lm_b: Dictionary in _sculpt_landmarks:
			if not bool(lm_b["on_screen"]) or String(lm_b["group"]) != "body":
				continue
			var pid_b: String = String(lm_b["id"])
			var sp_b: Vector2 = lm_b["sp"] as Vector2
			var anc_b: Vector2 = lm_b["anchor_sp"] as Vector2
			var lbl_b: String = String(lm_b["label"])
			var pkey_b: String = String(lm_b.get("param_key", ""))
			var is_rail_b: bool = bool(lm_b["is_rail"])
			var ax_b: Vector2 = (lm_b.get("drag_axis", Vector2.RIGHT) as Vector2).normalized()
			if ax_b.length_squared() < 0.001:
				ax_b = Vector2(0.0, -1.0) if is_rail_b else Vector2.RIGHT

			var is_dragging_b: bool = (pid_b == _sculpt_dragging_id) or (not _sculpt_dragging_id.is_empty() and pkey_b == _body_drag_param_key)
			var is_hov_b: bool = (not is_dragging_b) and ((pid_b == _sculpt_hovered_id) or (pkey_b == active_body_p and not active_body_p.is_empty()))
			var cur_val_b: float = get_body_handle_param_value(pkey_b)
			var def_val_b: float = float((BODY_HANDLE_SPECS[pkey_b] as Dictionary)["default"]) if BODY_HANDLE_SPECS.has(pkey_b) else 0.0
			var is_mod_b: bool = absf(cur_val_b - def_val_b) >= 0.005

			# Leader tick from skin contour (or crown/pelvis) to outer caliper handle
			var line_col: Color = col_emerald if is_dragging_b else (col_gold_bright if is_hov_b else col_gold_dim)
			if anc_b.distance_to(sp_b) > 4.0:
				if is_rail_b:
					_sculpt_overlay_canvas.draw_line(Vector2(anc_b.x, sp_b.y), sp_b, line_col, 1.4 if (is_dragging_b or is_hov_b) else 1.0, true)
				else:
					_sculpt_overlay_canvas.draw_line(anc_b, sp_b, line_col, 1.5 if (is_dragging_b or is_hov_b) else 1.1, true)
					_sculpt_overlay_canvas.draw_circle(anc_b, 2.2, line_col)

			if is_dragging_b:
				_sculpt_overlay_canvas.draw_circle(sp_b, 18.0, Color(0.24, 0.88, 0.60, 0.24))
			elif is_hov_b:
				_sculpt_overlay_canvas.draw_circle(sp_b, 15.0, Color(0.98, 0.86, 0.48, 0.20))

			# Bilateral Caliper Chevrons (< ◆ > or ▲ ◆ ▼ on rail)
			var chev_col: Color = col_emerald if is_dragging_b else (col_gold_bright if is_hov_b else col_gold)
			var chev_dist: float = 15.0 if is_dragging_b else (13.2 if is_hov_b else 11.4)
			var chev_arm: float = 4.6 if (is_dragging_b or is_hov_b) else 3.6
			_draw_caliper_chevron(sp_b, ax_b, chev_dist, chev_arm, chev_col, 2.0 if is_dragging_b else 1.5)
			_draw_caliper_chevron(sp_b, -ax_b, chev_dist, chev_arm, chev_col, 2.0 if is_dragging_b else 1.5)

			var rad_b: float = 8.4 if is_dragging_b else (7.2 if is_hov_b else 5.8)
			var outer_b: PackedVector2Array = PackedVector2Array([
				sp_b + Vector2(0.0, -rad_b - 2.0), sp_b + Vector2(rad_b + 2.0, 0.0),
				sp_b + Vector2(0.0, rad_b + 2.0), sp_b + Vector2(-rad_b - 2.0, 0.0),
			])
			var gold_b: PackedVector2Array = PackedVector2Array([
				sp_b + Vector2(0.0, -rad_b), sp_b + Vector2(rad_b, 0.0),
				sp_b + Vector2(0.0, rad_b), sp_b + Vector2(-rad_b, 0.0),
			])
			var ir_b: float = rad_b * 0.56
			var core_b: PackedVector2Array = PackedVector2Array([
				sp_b + Vector2(0.0, -ir_b), sp_b + Vector2(ir_b, 0.0),
				sp_b + Vector2(0.0, ir_b), sp_b + Vector2(-ir_b, 0.0),
			])
			_sculpt_overlay_canvas.draw_colored_polygon(outer_b, col_plum)
			_sculpt_overlay_canvas.draw_colored_polygon(gold_b, col_emerald if is_dragging_b else (col_gold_bright if is_hov_b else col_gold))
			_sculpt_overlay_canvas.draw_colored_polygon(core_b, col_emerald if is_dragging_b else (col_gold_bright if (is_hov_b or is_mod_b) else col_ivory))

			# Clean Stage Pill Tag (always shown on primary side & Stadiometer rail; expanded emerald badge when active/hovered)
			var show_tag: bool = bool(lm_b["show_label"]) or (pid_b == _sculpt_dragging_id) or (pid_b == _sculpt_hovered_id)
			if show_tag and _font_sans != null:
				var val_str: String = _format_body_param_readout(pkey_b, cur_val_b)
				var tag_txt: String = lbl_b
				if is_dragging_b:
					tag_txt = "%s: %s • Isolated" % [lbl_b, val_str]
				elif is_rail_b or is_mod_b or is_hov_b:
					tag_txt = "%s  %s" % [lbl_b, val_str] if val_str != "Default" else lbl_b

				var f_sz: int = 12 if (is_dragging_b or is_hov_b) else 11
				var t_sz: Vector2 = _font_sans.get_string_size(tag_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, f_sz)
				var pw: float = t_sz.x + 16.0
				var ph: float = 23.0 if (is_dragging_b or is_hov_b) else 20.0
				var vp_w_b: float = get_viewport().get_visible_rect().size.x
				var place_right_b: bool = is_rail_b or (sp_b.x >= _stadiometer_center_x + 2.0)
				if place_right_b and (sp_b.x + 18.0 + pw > vp_w_b - 14.0):
					place_right_b = false
				var px_off: float = 18.0 if place_right_b else (-18.0 - pw)
				var prect_b: Rect2 = Rect2(Vector2(sp_b.x + px_off, sp_b.y - ph * 0.5), Vector2(pw, ph))
				for urect: Rect2 in used_pill_rects:
					if prect_b.grow(2.0).intersects(urect):
						prect_b.position.y = urect.end.y + 3.0
				used_pill_rects.append(prect_b)
				if absf((prect_b.position.y + ph * 0.5) - sp_b.y) > 4.0:
					var tick_x: float = prect_b.position.x if place_right_b else prect_b.end.x
					_sculpt_overlay_canvas.draw_line(sp_b, Vector2(tick_x, prect_b.position.y + ph * 0.5), line_col, 1.0, true)
				var bg_c: Color = Color(0.10, 0.24, 0.19, 0.94) if is_dragging_b else (Color(0.16, 0.10, 0.20, 0.92) if is_hov_b else Color(0.10, 0.06, 0.13, 0.84))
				var bd_c: Color = col_emerald if is_dragging_b else (col_gold_bright if is_hov_b else Color(0.84, 0.72, 0.48, 0.46))
				var tx_c: Color = Color(0.66, 1.0, 0.84, 1.0) if is_dragging_b else (col_gold_bright if (is_hov_b or is_mod_b or is_rail_b) else col_ivory)
				_sculpt_overlay_canvas.draw_rect(prect_b, bg_c, true)
				_sculpt_overlay_canvas.draw_rect(prect_b, bd_c, false, 1.6 if (is_dragging_b or is_hov_b) else 1.0)
				_sculpt_overlay_canvas.draw_string(_font_sans, prect_b.position + Vector2(8.0, ph * 0.5 + 4.0), tag_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, f_sz, tx_c)
		return

	# Face & Eyes Landmark Diamond Pins
	for lm: Dictionary in _sculpt_landmarks:
		if not bool(lm["on_screen"]) or String(lm["group"]) != grp:
			continue
		var pid: String = String(lm["id"])
		var sp: Vector2 = lm["sp"] as Vector2
		var lbl_s: String = String(lm["label"])
		var is_pinned: bool = _sculpt_pinned_ids.has(pid)
		var is_active: bool = (pid == _sculpt_dragging_id)
		var is_hovered: bool = (not is_active) and (pid == _sculpt_hovered_id)

		var rad: float = 9.5 if is_active else (7.8 if (is_pinned or is_hovered) else 6.0)
		if is_active:
			_sculpt_overlay_canvas.draw_circle(sp, 17.0, Color(0.24, 0.84, 0.56, 0.24))
			var arr_l: Vector2 = sp + Vector2(-24.0, 0.0)
			var arr_r: Vector2 = sp + Vector2(24.0, 0.0)
			var arr_u: Vector2 = sp + Vector2(0.0, -22.0)
			_sculpt_overlay_canvas.draw_line(arr_l, sp + Vector2(-11.0, 0.0), col_gold_bright, 2.0, true)
			_sculpt_overlay_canvas.draw_line(sp + Vector2(11.0, 0.0), arr_r, col_gold_bright, 2.0, true)
			_sculpt_overlay_canvas.draw_line(sp + Vector2(0.0, -11.0), arr_u, col_emerald, 2.0, true)
			_sculpt_overlay_canvas.draw_colored_polygon(PackedVector2Array([arr_r + Vector2(4.0, 0.0), arr_r + Vector2(-3.0, -4.0), arr_r + Vector2(-3.0, 4.0)]), col_gold_bright)
			_sculpt_overlay_canvas.draw_colored_polygon(PackedVector2Array([arr_l + Vector2(-4.0, 0.0), arr_l + Vector2(3.0, -4.0), arr_l + Vector2(3.0, 4.0)]), col_gold_bright)
			_sculpt_overlay_canvas.draw_colored_polygon(PackedVector2Array([arr_u + Vector2(0.0, -4.0), arr_u + Vector2(-4.0, 3.0), arr_u + Vector2(4.0, 3.0)]), col_emerald)
		elif is_hovered:
			_sculpt_overlay_canvas.draw_circle(sp, 14.0, Color(0.98, 0.86, 0.46, 0.22))

		var outer_d: PackedVector2Array = PackedVector2Array([
			sp + Vector2(0.0, -rad - 2.2),
			sp + Vector2(rad + 2.2, 0.0),
			sp + Vector2(0.0, rad + 2.2),
			sp + Vector2(-rad - 2.2, 0.0),
		])
		var gold_d: PackedVector2Array = PackedVector2Array([
			sp + Vector2(0.0, -rad),
			sp + Vector2(rad, 0.0),
			sp + Vector2(0.0, rad),
			sp + Vector2(-rad, 0.0),
		])
		var inner_r: float = rad * 0.56
		var jewel_d: PackedVector2Array = PackedVector2Array([
			sp + Vector2(0.0, -inner_r),
			sp + Vector2(inner_r, 0.0),
			sp + Vector2(0.0, inner_r),
			sp + Vector2(-inner_r, 0.0),
		])
		_sculpt_overlay_canvas.draw_colored_polygon(outer_d, col_plum)
		_sculpt_overlay_canvas.draw_colored_polygon(gold_d, col_gold_bright if (is_active or is_hovered) else col_gold)
		var core_c: Color = col_emerald if is_active else (col_ruby if is_pinned else (col_gold_bright if is_hovered else col_ivory))
		_sculpt_overlay_canvas.draw_colored_polygon(jewel_d, core_c)

		if is_pinned:
			_sculpt_overlay_canvas.draw_arc(sp + Vector2(0.0, -rad - 1.5), 3.6, PI, TAU, 10, col_gold_bright, 1.8, true)

		if is_active and _font_serif != null and _font_sans != null:
			var head_t: String = "✦ " + lbl_s.to_upper()
			var sub_t: String = _sculpt_last_readout if not _sculpt_last_readout.is_empty() else "L-Drag XY  •  Shift: Depth"
			var w1: float = _font_serif.get_string_size(head_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			var w2: float = _font_sans.get_string_size(sub_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			var bw: float = maxf(w1, w2) + 22.0
			var vp_w: float = get_viewport().get_visible_rect().size.x
			var place_right: bool = (sp.x + 48.0 + bw < vp_w - 28.0)
			var call_off: Vector2 = Vector2(44.0, -14.0) if place_right else Vector2(-44.0 - bw, -14.0)
			var brect: Rect2 = Rect2(sp + call_off + Vector2(0.0, -20.0), Vector2(bw, 44.0))
			var pin_start: Vector2 = sp + Vector2(10.0 if place_right else -10.0, -2.0)
			var badge_attach: Vector2 = Vector2(brect.position.x if place_right else brect.end.x, brect.position.y + 22.0)
			var elbow: Vector2 = Vector2((pin_start.x + badge_attach.x) * 0.5, badge_attach.y)
			_sculpt_overlay_canvas.draw_line(pin_start, elbow, col_gold_bright, 1.8, true)
			_sculpt_overlay_canvas.draw_line(elbow, badge_attach, col_gold_bright, 1.8, true)
			_sculpt_overlay_canvas.draw_rect(brect, Color(0.13, 0.07, 0.13, 0.96), true)
			_sculpt_overlay_canvas.draw_rect(brect, col_gold_bright, false, 2.0)
			_sculpt_overlay_canvas.draw_string(_font_serif, brect.position + Vector2(11.0, 17.0), head_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col_gold_bright)
			_sculpt_overlay_canvas.draw_string(_font_sans, brect.position + Vector2(11.0, 35.0), sub_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col_ivory)
		elif is_hovered and _font_sans != null:
			var h_txt: String = ("♦ %s [Pinned • Alt+Click]" % lbl_s) if is_pinned else ("✦ %s  •  Alt+Click Pin" % lbl_s)
			var h_sz: Vector2 = _font_sans.get_string_size(h_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
			var h_rect: Rect2 = Rect2(sp + Vector2(14.0, -13.0), Vector2(h_sz.x + 16.0, 24.0))
			_sculpt_overlay_canvas.draw_rect(h_rect, Color(0.13, 0.07, 0.13, 0.94), true)
			_sculpt_overlay_canvas.draw_rect(h_rect, col_ruby if is_pinned else col_gold_bright, false, 1.5)
			_sculpt_overlay_canvas.draw_string(_font_sans, h_rect.position + Vector2(8.0, 16.0), h_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col_ivory)
