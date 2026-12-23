class_name MountData
extends Resource

enum MountDomain {
	GROUND = 0,
	SKY = 1,
}

enum MountTier {
	CORE = 0,
	MASTER_SOVEREIGN = 1,
}

@export var id: StringName = &""
@export var display_name: String = ""
@export var subtitle: String = ""
@export var domain: MountDomain = MountDomain.GROUND
@export var tier: MountTier = MountTier.CORE

@export var scene_path: String = ""
@export var body_mask_path: String = ""
@export var wing_mask_path: String = ""
@export var accent_mask_path: String = ""

@export var has_wings: bool = false
@export var wingspan_m: float = 0.0
@export var ignores_heavy_armor_penalty: bool = false

@export_range(0.0, 1.0, 0.01) var stat_speed: float = 0.5
@export_range(0.0, 1.0, 0.01) var stat_drift: float = 0.5
@export_range(0.0, 1.0, 0.01) var stat_hp: float = 0.5
@export_range(0.0, 1.0, 0.01) var stat_armor_cap: float = 0.5

@export var label_body: String = "Primary Coat"
@export var label_secondary: String = "Secondary & Belly"
@export var label_mane: String = "Mane & Tail"
@export var label_wings: String = "Wings"
@export var label_accents: String = "Hooves & Accents"

@export var default_config: Dictionary = {}


func is_valid() -> bool:
	return not id.is_empty() and not display_name.is_empty() and not scene_path.is_empty()
