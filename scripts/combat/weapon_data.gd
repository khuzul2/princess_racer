class_name WeaponData
extends Resource

enum WeaponCategory {
	UNARMED = 0,
	SWORD = 1,
	LANCE = 2,
	BOW = 3,
}

@export var id: StringName = &""
@export var display_name: String = ""
@export var subtitle: String = ""
@export var category: WeaponCategory = WeaponCategory.SWORD
@export var scene_path: String = ""
@export var socket_id: StringName = &"weapon_grip_r"
@export var companion_quiver_path: String = ""
@export var companion_quiver_socket_id: StringName = &"quiver_hip_r"
@export var projectile_arrow_path: String = ""
@export var reach_meters: float = 1.15
@export var base_damage: float = 25.0
@export var wind_flutter_strength: float = 0.25
@export var default_palette: PackedColorArray = PackedColorArray([
	Color(0.78, 0.56, 0.33, 1.0),
	Color(0.56, 0.11, 0.20, 1.0),
	Color(0.90, 0.75, 0.35, 1.0),
])
@export var companion_quiver_palette: PackedColorArray = PackedColorArray([
	Color(0.37, 0.21, 0.13, 1.0),
	Color(0.60, 0.11, 0.21, 1.0),
	Color(0.90, 0.75, 0.35, 1.0),
])


func is_valid() -> bool:
	return not id.is_empty() and not scene_path.is_empty()
