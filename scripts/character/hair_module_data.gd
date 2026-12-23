class_name HairModuleData
extends Resource

enum HairSlot {
	SCALP = 0,
	BANGS = 1,
	BACK = 2,
}

@export var id: StringName = &""
@export var display_name: String = ""
@export var slot: HairSlot = HairSlot.SCALP
@export var scene_path: String = ""
@export var archetype: String = ""
@export var active_spring_chains: PackedStringArray = PackedStringArray()
@export var default_palette: PackedColorArray = PackedColorArray([
	Color(0.94, 0.76, 0.34, 1.0),
	Color(0.78, 0.52, 0.18, 1.0),
	Color(1.0, 0.93, 0.72, 1.0),
])
@export var uses_bangs_stencil: bool = false


func is_valid() -> bool:
	return not id.is_empty() and not scene_path.is_empty()
