class_name GarmentData
extends Resource

enum GarmentSlot {
	INNER_TOP = 0,
	MID_TOP = 1,
	OUTER_COAT = 2,
	BOTTOM = 3,
	LEGWEAR = 4,
	GLOVES = 5,
	SHOES = 6,
	HAT = 7,
	CROWN = 8,
	EYEWEAR = 9,
	EARRINGS = 10,
	BRACELETS = 11,
	RINGS = 12,
	NECKLACE = 13,
}

enum ArmorWeightClass {
	LIGHT = 0,
	MEDIUM = 1,
	HEAVY = 2,
}

enum FabricMaterialClass {
	SILK_POPLIN = 0,
	ROYAL_BROCADE = 1,
	PLUSH_VELVET_DRAPE = 2,
	SUPPLE_LEATHER = 3,
	FORGED_PLATE_METAL = 4,
	GLASS_ORGANZA_LACE = 5,
}

const SLOT_KEYS: PackedStringArray = [
	"INNER_TOP",
	"MID_TOP",
	"OUTER_COAT",
	"BOTTOM",
	"LEGWEAR",
	"GLOVES",
	"SHOES",
	"HAT",
	"CROWN",
	"EYEWEAR",
	"EARRINGS",
	"BRACELETS",
	"RINGS",
	"NECKLACE",
]

@export var id: StringName = &""
@export var display_name: String = ""
@export var slot: GarmentSlot = GarmentSlot.INNER_TOP
@export var sort_order: int = 0
@export var scene_path: String = ""
@export var icon_path: String = ""
@export var socket_id: StringName = &""
@export_range(0, 127, 1) var hidden_body_zones: int = 0
@export var active_cloth_chains: PackedStringArray = PackedStringArray()
@export var armor_weight_class: ArmorWeightClass = ArmorWeightClass.LIGHT
@export var fabric_class: FabricMaterialClass = FabricMaterialClass.SILK_POPLIN
@export_range(1, 5, 1) var layer_tier: int = 1
@export var skirt_shell_radii: Vector4 = Vector4.ZERO
@export_range(0.0, 0.25, 0.002) var rear_bustle_pad: float = 0.0
@export var tuck_torso_waist: bool = false
@export var tuck_sleeves: bool = false
@export var tuck_lower_cuff: bool = false
@export_range(0.0, 1.0, 0.01) var hat_crown_compress: float = 0.0
@export_range(-0.05, 0.25, 0.002) var hat_brim_y: float = 0.065
@export var use_matcap: bool = false
@export var is_sheer: bool = false
## A dress: sits in the BOTTOM slot and replaces the inner top and corset as well.
@export var one_piece: bool = false
## Skirt radius where the quiver hangs, for a skirt whose train makes the shell radius too large there. 0 = use the shell.
@export var quiver_skirt_radius: float = 0.0
@export_range(0, 9, 1) var pattern_id: int = 0
@export_range(0.0, 2.0, 0.02) var wind_flutter_strength: float = 0.0
@export_range(0.05, 2.0, 0.05) var float_gravity_scale: float = 1.0
@export var default_palette: PackedColorArray = PackedColorArray([
	Color(0.86, 0.22, 0.36, 1.0),
	Color(0.97, 0.94, 0.89, 1.0),
	Color(0.92, 0.75, 0.30, 1.0),
])


func is_valid() -> bool:
	return not id.is_empty() and not scene_path.is_empty()


static func slot_to_key(s: GarmentSlot) -> String:
	var idx: int = int(s)
	if idx >= 0 and idx < SLOT_KEYS.size():
		return SLOT_KEYS[idx]
	return "INNER_TOP"


static func key_to_slot(key: String) -> GarmentSlot:
	var upper: String = key.strip_edges().to_upper()
	var idx: int = SLOT_KEYS.find(upper)
	if idx >= 0:
		return idx as GarmentSlot
	# Legacy aliases
	if upper == "HEADPIECE":
		return GarmentSlot.CROWN
	if upper == "ACCESSORY":
		return GarmentSlot.EARRINGS
	return GarmentSlot.INNER_TOP


static func is_one_piece_id(item_id: StringName) -> bool:
	return String(item_id).begins_with("dress_")


static func is_socket_slot(s: GarmentSlot) -> bool:
	return int(s) >= int(GarmentSlot.HAT)


static func is_jewelry_slot(s: GarmentSlot) -> bool:
	return (
		s == GarmentSlot.CROWN
		or s == GarmentSlot.EYEWEAR
		or s == GarmentSlot.EARRINGS
		or s == GarmentSlot.BRACELETS
		or s == GarmentSlot.RINGS
		or s == GarmentSlot.NECKLACE
	)


static func is_bilateral_slot(s: GarmentSlot) -> bool:
	return s == GarmentSlot.EARRINGS or s == GarmentSlot.BRACELETS or s == GarmentSlot.RINGS
