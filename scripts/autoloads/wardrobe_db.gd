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
var custom_garments: Dictionary = {}
var custom_designs: Dictionary = {}
var mounts: Dictionary = {}


func _ready() -> void:
	reload_database()


func reload_database() -> void:
	hair_modules.clear()
	garments.clear()
	custom_garments.clear()
	custom_designs.clear()
	mounts.clear()
	if DirAccess.open(DATA_ROOT) != null:
		_scan_directory(DATA_ROOT)
	_load_custom_garments()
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
	if garments.has(id):
		return garments[id] as GarmentData
	return custom_garments.get(id, null) as GarmentData


func register_custom_design(des: CustomGarmentDesign) -> GarmentData:
	if des == null or des.design_id.is_empty():
		return null
	custom_designs[des.design_id] = des
	if des.is_skin_conformal:
		return null
	var base_gd: GarmentData = garments.get(des.base_item_id, null) as GarmentData
	if base_gd == null and not garments.is_empty():
		for gk: Variant in garments.keys():
			var cand: GarmentData = garments[gk] as GarmentData
			if cand != null and cand.slot == des.slot:
				base_gd = cand
				break
	var cgd: GarmentData = des.to_garment_data(base_gd)
	if cgd != null and cgd.is_valid():
		custom_garments[des.design_id] = cgd
		return cgd
	return null


func get_custom_design(id: StringName) -> CustomGarmentDesign:
	return custom_designs.get(id, null) as CustomGarmentDesign


func get_custom_lingerie_designs(lingerie_slot: int) -> Array[CustomGarmentDesign]:
	var out: Array[CustomGarmentDesign] = []
	for k: Variant in custom_designs.keys():
		var des: CustomGarmentDesign = custom_designs[k] as CustomGarmentDesign
		if des != null and des.is_skin_conformal and des.lingerie_slot == lingerie_slot:
			out.append(des)
	out.sort_custom(func(a: CustomGarmentDesign, b: CustomGarmentDesign) -> bool: return String(a.design_id) < String(b.design_id))
	return out


func delete_custom_design(id: StringName) -> void:
	if custom_designs.has(id):
		var des: CustomGarmentDesign = custom_designs[id] as CustomGarmentDesign
		custom_designs.erase(id)
		custom_garments.erase(id)
		if des != null:
			var abs_dir: String = ProjectSettings.globalize_path(des.get_design_dir())
			if DirAccess.dir_exists_absolute(abs_dir):
				var d: DirAccess = DirAccess.open(abs_dir)
				if d != null:
					d.list_dir_begin()
					var fn: String = d.get_next()
					while not fn.is_empty():
						if not fn.begins_with(".") and not d.current_is_dir():
							d.remove(fn)
						fn = d.get_next()
					d.list_dir_end()
				DirAccess.remove_absolute(abs_dir)


func _load_custom_garments() -> void:
	var saved: Array[CustomGarmentDesign] = CustomGarmentDesign.load_all_saved_designs()
	for des: CustomGarmentDesign in saved:
		register_custom_design(des)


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


func get_garments_by_slot(slot: GarmentData.GarmentSlot, include_custom: bool = false) -> Array[GarmentData]:
	var result: Array[GarmentData] = []
	if include_custom:
		for ckey: Variant in custom_garments.keys():
			if String(ckey).begins_with("__"):
				continue
			var citem: GarmentData = custom_garments[ckey] as GarmentData
			if citem != null and citem.slot == slot:
				result.append(citem)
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
