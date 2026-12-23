extends Node

const DATA_ROOT: String = "res://data"

signal database_reloaded(hair_count: int, garment_count: int)

const MOUNT_DISPLAY_ORDER: Dictionary = {
	&"mount_pony": 0,
	&"mount_horse": 1,
	&"mount_unicorn": 2,
	&"mount_kirin": 3,
	&"mount_lion": 4,
	&"mount_pegasus": 10,
	&"mount_griffin": 11,
	&"mount_wyvern": 12,
	&"mount_alicorn": 13,
	&"mount_dragon": 14,
}

var hair_modules: Dictionary = {}
var garments: Dictionary = {}
var mounts: Dictionary = {}


func _ready() -> void:
	reload_database()


func reload_database() -> void:
	hair_modules.clear()
	garments.clear()
	mounts.clear()
	if DirAccess.open(DATA_ROOT) != null:
		_scan_directory(DATA_ROOT)
	database_reloaded.emit(hair_modules.size(), garments.size())


func register_hair_module(item: HairModuleData) -> void:
	if item != null and item.is_valid():
		hair_modules[item.id] = item


func register_garment(item: GarmentData) -> void:
	if item != null and item.is_valid():
		garments[item.id] = item


func register_mount(item: MountData) -> void:
	if item != null and item.is_valid():
		mounts[item.id] = item


func get_hair_module(id: StringName) -> HairModuleData:
	return hair_modules.get(id, null) as HairModuleData


func get_garment(id: StringName) -> GarmentData:
	return garments.get(id, null) as GarmentData


func get_mount(id: StringName) -> MountData:
	return mounts.get(id, null) as MountData


func get_mounts_by_domain(domain: MountData.MountDomain) -> Array[MountData]:
	var result: Array[MountData] = []
	for key: Variant in mounts.keys():
		var item: MountData = mounts[key] as MountData
		if item != null and item.domain == domain:
			result.append(item)
	result.sort_custom(func(a: MountData, b: MountData) -> bool:
		if int(a.tier) != int(b.tier):
			return int(a.tier) < int(b.tier)
		var oa: int = int(MOUNT_DISPLAY_ORDER.get(a.id, 999))
		var ob: int = int(MOUNT_DISPLAY_ORDER.get(b.id, 999))
		if oa != ob:
			return oa < ob
		return String(a.id) < String(b.id)
	)
	return result


func get_hair_modules_by_slot(slot: HairModuleData.HairSlot) -> Array[HairModuleData]:
	var result: Array[HairModuleData] = []
	for key: Variant in hair_modules.keys():
		var item: HairModuleData = hair_modules[key] as HairModuleData
		if item != null and item.slot == slot:
			result.append(item)
	result.sort_custom(func(a: HairModuleData, b: HairModuleData) -> bool: return String(a.id) < String(b.id))
	return result


func get_garments_by_slot(slot: GarmentData.GarmentSlot) -> Array[GarmentData]:
	var result: Array[GarmentData] = []
	for key: Variant in garments.keys():
		var item: GarmentData = garments[key] as GarmentData
		if item != null and item.slot == slot:
			result.append(item)
	result.sort_custom(func(a: GarmentData, b: GarmentData) -> bool:
		if a.sort_order != b.sort_order:
			return a.sort_order < b.sort_order
		return String(a.id) < String(b.id)
	)
	return result


func _scan_directory(dir_path: String) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry_name: String = dir.get_next()
	while not entry_name.is_empty():
		if not entry_name.begins_with("."):
			var full_path: String = dir_path.path_join(entry_name)
			if dir.current_is_dir():
				_scan_directory(full_path)
			elif entry_name.ends_with(".tres") or entry_name.ends_with(".tres.remap"):
				var load_path: String = full_path.trim_suffix(".remap")
				var res: Resource = ResourceLoader.load(load_path)
				if res is HairModuleData:
					register_hair_module(res as HairModuleData)
				elif res is GarmentData:
					register_garment(res as GarmentData)
				elif res is MountData:
					register_mount(res as MountData)
		entry_name = dir.get_next()
	dir.list_dir_end()
