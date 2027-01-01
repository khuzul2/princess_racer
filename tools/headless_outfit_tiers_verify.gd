extends SceneTree

## Verifies data/progression/outfit_tiers.json against every GarmentData under data/.
## Fails (exit 1) if any garment/accessory .tres id has no tier or any tier value is invalid.
## Warns (without failing) if outfit_tiers.json lists ids that have no matching .tres.
##
##   godot --headless --script res://tools/headless_outfit_tiers_verify.gd

## The same tree that WardrobeDB loads garments from.
const SCAN_DIRS: Array[String] = ["res://data"]

var _failures: int = 0
var _warnings: int = 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_verify()
	if _failures > 0:
		print("FAIL: %d outfit tier error(s) (%d warning(s))." % [_failures, _warnings])
		quit(1)
		return
	print("PASS: outfit_tiers.json verified (%d warning(s))." % _warnings)
	quit(0)


func _fail(msg: String) -> void:
	_failures += 1
	print("FAIL: ", msg)


func _warn(msg: String) -> void:
	_warnings += 1
	print("WARN: ", msg)


func _collect_tres_ids(dir_path: String, out_ids: Dictionary) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		_fail("Cannot open directory: %s" % dir_path)
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if not entry.begins_with("."):
			var full_path: String = dir_path.path_join(entry)
			if dir.current_is_dir():
				_collect_tres_ids(full_path, out_ids)
			elif entry.ends_with(".tres") or entry.ends_with(".tres.remap"):
				var load_path: String = full_path.trim_suffix(".remap")
				var res: Resource = ResourceLoader.load(load_path)
				if res is GarmentData:
					var gd: GarmentData = res as GarmentData
					var gid: String = String(gd.id)
					if gid.is_empty():
						_fail("Empty GarmentData.id in %s" % load_path)
					else:
						out_ids[gid] = load_path
		entry = dir.get_next()
	dir.list_dir_end()


func _verify() -> void:
	if not FileAccess.file_exists(OutfitTiers.DATA_PATH):
		_fail("Missing %s" % OutfitTiers.DATA_PATH)
		return

	var known_ids: Dictionary = {}
	for d: String in SCAN_DIRS:
		_collect_tres_ids(d, known_ids)

	if known_ids.is_empty():
		_fail("No garment or accessory .tres files found.")
		return

	OutfitTiers.reload()
	var all_tiers: Dictionary = OutfitTiers.get_all_tiers()
	if all_tiers.is_empty():
		_fail("No tiers loaded from %s" % OutfitTiers.DATA_PATH)
		return

	var sorted_known: Array[String] = []
	for k: Variant in known_ids.keys():
		sorted_known.append(String(k))
	sorted_known.sort()

	for gid: String in sorted_known:
		var tier: String = OutfitTiers.tier_of(gid)
		if tier.is_empty():
			_fail("Missing tier for id '%s' (%s)" % [gid, String(known_ids[gid])])

	var sorted_listed: Array[String] = []
	for k: Variant in all_tiers.keys():
		sorted_listed.append(String(k))
	sorted_listed.sort()

	for listed_id: String in sorted_listed:
		var tier_val: String = String(all_tiers[listed_id])
		if not OutfitTiers.is_valid_tier(tier_val):
			_fail("Invalid tier '%s' for id '%s'" % [tier_val, listed_id])
		if not known_ids.has(listed_id):
			_warn("Listed id '%s' has no .tres in data/garments or data/accessories" % listed_id)

	# Smoke-check badge & filter row helpers.
	for t: String in OutfitTiers.ordered_tiers():
		var badge: Control = OutfitTiers.make_badge(t)
		if badge.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			_fail("Badge for tier '%s' does not have MOUSE_FILTER_IGNORE" % t)
		badge.free()
	var empty_items: Array[GarmentData] = []
	var filter_row: HBoxContainer = OutfitTiers.make_filter_row(empty_items, "", func(_t: String) -> void: pass)
	if filter_row.get_child_count() != OutfitTiers.ordered_tiers().size() + 1:
		_fail("Filter row child count mismatch: %d" % filter_row.get_child_count())
	filter_row.free()

	print("Checked %d .tres pieces and %d tier entries." % [sorted_known.size(), sorted_listed.size()])
