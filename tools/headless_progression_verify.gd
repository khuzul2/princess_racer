extends SceneTree

## Headless verification for Royal Ribbons, princes, craft levels, tailor tier
## unlocks, wardrobe lock marks, and Princes & Crafts UI.
## Runs exclusively against a throwaway temporary directory so it NEVER touches
## user://characters or the player's real savegame.

const SAVE_MANAGER_SCRIPT: Script = preload("res://scripts/autoloads/save_manager.gd")
const PRINCES_AND_CRAFTS_SCENE: String = "res://scenes/ui/princes_and_crafts.tscn"

var _failures: int = 0
var _tmp_root: String = ""


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_tmp_root = ProjectSettings.globalize_path("user://_progression_verify_tmp_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_tmp_root)

	_test_economy_numbers_and_princes()
	_test_award_finish_bonus_and_collection()
	_test_craft_level_requirements_and_costs()
	_test_standard_save_rule_at_every_tailor_level()
	_test_debug_refused_for_standard_and_allowed_for_free()
	_test_separate_state_per_character_and_corrupt_backup()
	await _test_princes_and_crafts_ui_free_vs_standard()

	_remove_dir_recursive(_tmp_root)

	if _failures > 0:
		print("FAIL: %d progression check(s) failed." % _failures)
		quit(1)
		return
	print("PASS: progression economy, craft levels, tailor unlocks, Standard guards, isolation, and UI.")
	quit(0)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		print("FAIL: ", msg)


func _make_case_dir(label: String) -> String:
	var d: String = _tmp_root.path_join(label)
	DirAccess.make_dir_recursive_absolute(d)
	return d


func _make_local_save_manager(base_dir: String) -> Node:
	var sm: Node = SAVE_MANAGER_SCRIPT.new()
	sm.call("set_roster_base_dir", base_dir)
	return sm


func _find_garment_id_for_tier(tier: String) -> StringName:
	var all_tiers: Dictionary = OutfitTiers.get_all_tiers()
	for gid: Variant in all_tiers.keys():
		if String(all_tiers[gid]) == tier:
			return StringName(String(gid))
	return &""


func _slot_for_garment_id(gid: StringName) -> String:
	var wdb: Node = root.get_node_or_null("WardrobeDB")
	if wdb != null and wdb.has_method("get_garment"):
		var g: Variant = wdb.call("get_garment", gid)
		if g is GarmentData:
			return GarmentData.slot_to_key((g as GarmentData).slot)
	return ""


func _test_economy_numbers_and_princes() -> void:
	Progression.reload_economy()
	_assert(Progression.get_ribbons_for_place(1) == 100, "1st place gives 100 ribbons")
	_assert(Progression.get_ribbons_for_place(2) == 75, "2nd place gives 75 ribbons")
	_assert(Progression.get_ribbons_for_place(3) == 60, "3rd place gives 60 ribbons")
	_assert(Progression.get_ribbons_for_place(4) == 45, "4th place gives 45 ribbons")
	for p: int in [5, 6, 7, 8]:
		_assert(Progression.get_ribbons_for_place(p) == 30, "%dth place gives 30 ribbons" % p)
	_assert(Progression.get_ribbons_for_place(0) == 0 and Progression.get_ribbons_for_place(9) == 0, "out-of-range places give 0 ribbons")

	_assert(Progression.get_level_cost(1) == 100, "Bronze cost is 100")
	_assert(Progression.get_level_cost(2) == 200, "Silver cost is 200")
	_assert(Progression.get_level_cost(3) == 350, "Gold cost is 350")
	_assert(Progression.get_level_cost(4) == 500, "Platinum cost is 500")
	_assert(Progression.get_extra_prince_bonus_ribbons() == 100, "extra_prince_bonus_ribbons is 100")

	var all_p: Array[Dictionary] = Progression.get_all_princes()
	var crafts: Array[Dictionary] = Progression.get_craft_definitions()
	var colls: Array[Dictionary] = Progression.get_collection_definitions()
	_assert(all_p.size() == 10, "10 prince types defined (got %d)" % all_p.size())
	_assert(crafts.size() == 6, "6 crafts with levels defined (got %d)" % crafts.size())
	_assert(colls.size() == 4, "4 collection-only princes defined (got %d)" % colls.size())

	for cid: String in ["tailor", "cook", "blacksmith", "carpenter", "handler", "cleaner"]:
		_assert(Progression.is_level_craft(cid), "%s is a level craft" % cid)
	for col_id: String in ["lazy", "bard", "gardener", "astrologer"]:
		_assert(Progression.is_valid_prince(col_id) and not Progression.is_level_craft(col_id), "%s is collection-only" % col_id)


func _test_award_finish_bonus_and_collection() -> void:
	var prog: Progression = Progression.new(CharacterRoster.MODE_STANDARD)
	_assert(prog.ribbons == 0 and prog.get_prince_count("tailor") == 0, "starts at zero")

	# 2nd place awards ribbons only, NO prince
	var r2: Dictionary = prog.award_finish(2, "tailor")
	_assert(bool(r2["ok"]) and int(r2["place_ribbons"]) == 75 and not bool(r2["prince_awarded"]), "2nd place gives 75 ribbons and no prince")
	_assert(prog.ribbons == 75 and prog.get_prince_count("tailor") == 0, "tailor count still 0 after 2nd place")

	# 4 first-place finishes give 4 tailor princes + 400 ribbons (no bonus yet)
	for i: int in range(4):
		var r1: Dictionary = prog.award_finish(1, "tailor")
		_assert(bool(r1["ok"]) and bool(r1["prince_awarded"]) and int(r1["bonus_ribbons"]) == 0, "1st place #%d grants tailor prince without bonus" % (i + 1))
	_assert(prog.get_prince_count("tailor") == 4, "4 tailor princes held")
	_assert(prog.ribbons == 475, "ribbons total 475 after 2nd + four 1st finishes")

	# 5th first-place finish for tailor (already at 4 princes): pays +100 extra_prince_bonus_ribbons!
	var r_extra: Dictionary = prog.award_finish(1, "tailor")
	_assert(bool(r_extra["ok"]) and not bool(r_extra["prince_awarded"]) and int(r_extra["bonus_ribbons"]) == 100 and int(r_extra["total_ribbons_awarded"]) == 200, "5th tailor awards 100 bonus ribbons (200 total)")
	_assert(prog.get_prince_count("tailor") == 4, "tailor prince count stays at 4 after bonus")
	_assert(prog.ribbons == 675, "ribbons total 675 after extra prince bonus")

	# Collection prince (bard) increments past 4 with NO extra-prince bonus
	for j: int in range(5):
		var rb: Dictionary = prog.award_finish(1, "bard")
		_assert(bool(rb["prince_awarded"]) and int(rb["bonus_ribbons"]) == 0, "collection prince bard #%d awarded without bonus" % (j + 1))
	_assert(prog.get_prince_count("bard") == 5, "collection prince bard count reaches 5")


func _test_craft_level_requirements_and_costs() -> void:
	var prog: Progression = Progression.new(CharacterRoster.MODE_STANDARD)
	_assert(prog.open_tiers() == PackedStringArray(["base"]), "tailor level 0 opens only base")

	# Neither princes nor ribbons -> refused with reason
	var c0: Dictionary = prog.can_level_up("tailor")
	_assert(not bool(c0["ok"]) and not String(c0["reason"]).is_empty(), "cannot level up at 0 princes / 0 ribbons")

	# Give ribbons only (via 2nd places) -> still refused for missing prince
	prog.award_finish(2, "tailor")
	prog.award_finish(2, "tailor")
	var c_no_prince: Dictionary = prog.can_level_up("tailor")
	_assert(not bool(c_no_prince["ok"]) and String(c_no_prince["reason"]).find("prince") >= 0, "refused when missing prince even with enough ribbons")

	# Win 1st place for 1 tailor prince -> can level up to Bronze (cost 100)
	prog.award_finish(1, "tailor")
	var ribbons_before: int = prog.ribbons
	var up1: Dictionary = prog.level_up("tailor")
	_assert(bool(up1["ok"]) and prog.get_craft_level("tailor") == 1, "leveled tailor to Bronze (1)")
	_assert(prog.ribbons == ribbons_before - 100, "Bronze deducted 100 ribbons")
	_assert(prog.get_prince_count("tailor") == 1, "princes are NOT consumed on level up")
	_assert(prog.open_tiers() == PackedStringArray(["base", "bronze"]), "tailor level 1 opens base + bronze")

	# Needs 2 princes for Silver (still has only 1)
	var c_need2: Dictionary = prog.can_level_up("tailor")
	_assert(not bool(c_need2["ok"]) and int(c_need2["princes_needed"]) == 2, "Silver requires 2 princes")

	# Win 3 more tailor princes (now 4 princes) + enough ribbons to reach Platinum
	for _i: int in range(12):
		prog.award_finish(1, "tailor")
	var r_pre2: int = prog.ribbons
	_assert(bool(prog.level_up("tailor")["ok"]) and prog.ribbons == r_pre2 - 200, "Silver deducted 200")
	_assert(prog.open_tiers() == PackedStringArray(["base", "bronze", "silver"]), "tailor level 2 opens up to silver")

	var r_pre3: int = prog.ribbons
	_assert(bool(prog.level_up("tailor")["ok"]) and prog.ribbons == r_pre3 - 350, "Gold deducted 350")
	_assert(prog.open_tiers() == PackedStringArray(["base", "bronze", "silver", "gold"]), "tailor level 3 opens up to gold")

	var r_pre4: int = prog.ribbons
	_assert(bool(prog.level_up("tailor")["ok"]) and prog.ribbons == r_pre4 - 500, "Platinum deducted 500")
	_assert(prog.open_tiers() == PackedStringArray(["base", "bronze", "silver", "gold", "platinum"]), "tailor level 4 opens all 5 tiers")
	_assert(prog.get_prince_count("tailor") == 4, "all 4 princes remain unconsumed at Platinum")

	# Cannot level past Platinum
	var c_max: Dictionary = prog.can_level_up("tailor")
	_assert(not bool(c_max["ok"]), "cannot level past Platinum")

	# Collection prince cannot be leveled
	var c_col: Dictionary = prog.can_level_up("lazy")
	_assert(not bool(c_col["ok"]), "collection prince cannot be leveled")

	# Other crafts record their level independently without changing tailor open_tiers
	var prog2: Progression = Progression.new(CharacterRoster.MODE_STANDARD)
	prog2.award_finish(1, "cook")
	_assert(bool(prog2.level_up("cook")["ok"]) and prog2.get_craft_level("cook") == 1, "cook levels to 1")
	_assert(prog2.open_tiers() == PackedStringArray(["base"]), "cook level does not open outfit tiers")


func _test_standard_save_rule_at_every_tailor_level() -> void:
	var case_dir: String = _make_case_dir("tailor_save_tiers")
	var sm: Node = _make_local_save_manager(case_dir)
	var std_res: Dictionary = sm.call("create_character", "Princess TailorTest", CharacterRoster.MODE_STANDARD) as Dictionary
	_assert(bool(std_res.get("ok", false)), "created Standard princess")

	# Resolve one real garment per tier from outfit_tiers.json
	var tier_items: Dictionary = {}
	var tier_slots: Dictionary = {}
	for t: String in Progression.LEVEL_TIERS:
		var gid: StringName = _find_garment_id_for_tier(t)
		var sk: String = _slot_for_garment_id(gid)
		if not gid.is_empty() and not sk.is_empty():
			tier_items[t] = gid
			tier_slots[t] = sk

	_assert(tier_items.has("base") and tier_items.has("bronze") and tier_items.has("silver") and tier_items.has("gold"), "found garments for base..gold tiers")

	var prog: Progression = sm.get("current_progression") as Progression
	# Give 4 tailor princes and plenty of ribbons via legitimate award_finish
	for _i: int in range(15):
		prog.award_finish(1, "tailor")
	_assert(sm.call("save_progression", prog) == OK, "saved initial progression for Standard princess")

	for lvl: int in range(5):
		if lvl > 0:
			var up_res: Dictionary = prog.level_up("tailor")
			_assert(bool(up_res["ok"]), "tailor leveled to %d" % lvl)
			_assert(sm.call("save_progression", prog) == OK, "saved tailor level %d" % lvl)

		var expected_open: PackedStringArray = prog.open_tiers()
		for check_tier: String in Progression.LEVEL_TIERS:
			var should_allow: bool = expected_open.has(check_tier)
			# Lock mark check
			_assert(OutfitTiers.should_show_lock_mark(check_tier, sm) == (not should_allow), "Standard lock mark for %s at tailor lv %d is %s" % [check_tier, lvl, str(not should_allow)])
			if not tier_items.has(check_tier):
				continue
			var gid: StringName = tier_items[check_tier] as StringName
			var sk: String = String(tier_slots[check_tier])
			_assert(bool(sm.call("is_wardrobe_item_allowed", gid)) == should_allow, "is_wardrobe_item_allowed(%s) == %s at tailor lv %d" % [String(gid), str(should_allow), lvl])

			# Try saving that garment
			var prof: PrincessProfile = sm.call("load_profile") as PrincessProfile
			prof.set_equipped_item(sk, gid)
			_assert(sm.call("save_profile", prof) == OK, "save_profile succeeded at tailor lv %d" % lvl)
			var reloaded: PrincessProfile = sm.call("load_profile") as PrincessProfile
			if should_allow:
				_assert(reloaded.get_equipped_item(sk) == gid, "tier %s garment %s saved at tailor lv %d" % [check_tier, String(gid), lvl])
			else:
				_assert(reloaded.get_equipped_item(sk) != gid, "tier %s garment %s blocked from saving at tailor lv %d" % [check_tier, String(gid), lvl])

	sm.free()


func _test_debug_refused_for_standard_and_allowed_for_free() -> void:
	var case_dir: String = _make_case_dir("debug_guards")
	var sm: Node = _make_local_save_manager(case_dir)
	var free_id: String = String(sm.call("get_active_character_id"))

	# Free mode: debug_* allowed, locks hidden by default, shown only when show_standard_locks is true
	var free_prog: Progression = sm.get("current_progression") as Progression
	_assert(not OutfitTiers.should_show_lock_mark("gold", sm), "Free mode hides lock marks by default")
	_assert(bool(free_prog.debug_add_ribbons(100)["ok"]) and free_prog.ribbons == 100, "Free debug_add_ribbons works")
	_assert(bool(free_prog.debug_award_finish(1, "tailor")["ok"]) and free_prog.get_prince_count("tailor") == 1, "Free debug_award_finish works")
	_assert(bool(free_prog.debug_set_show_standard_locks(true)["ok"]), "Free debug_set_show_standard_locks(true) works")
	_assert(OutfitTiers.should_show_lock_mark("gold", sm), "Free mode shows lock marks on unopened tiers while show_standard_locks is ON")
	_assert(not OutfitTiers.should_show_lock_mark("base", sm), "Free mode never shows lock mark on open base tier")
	_assert(bool(sm.call("is_wardrobe_item_allowed", &"crown_01a_sovereign_imperial")), "Free mode still allows saving gold items even when show_standard_locks is ON")
	_assert(bool(free_prog.debug_reset()["ok"]) and free_prog.ribbons == 0 and free_prog.get_prince_count("tailor") == 0 and not free_prog.show_standard_locks, "Free debug_reset clears everything")
	sm.call("save_progression", free_prog)

	# Standard mode: ALL debug_* refused, award_finish still works
	var std_res: Dictionary = sm.call("create_character", "Princess Strict", CharacterRoster.MODE_STANDARD) as Dictionary
	_assert(bool(std_res.get("ok", false)), "created Standard princess for debug guard test")
	var std_prog: Progression = sm.get("current_progression") as Progression
	_assert(not bool(std_prog.debug_add_ribbons(100)["ok"]) and std_prog.ribbons == 0, "Standard refuses debug_add_ribbons")
	_assert(not bool(std_prog.debug_award_finish(1, "tailor")["ok"]) and std_prog.ribbons == 0, "Standard refuses debug_award_finish")
	_assert(not bool(std_prog.debug_set_show_standard_locks(true)["ok"]) and not std_prog.show_standard_locks, "Standard refuses debug_set_show_standard_locks")
	_assert(bool(std_prog.award_finish(1, "cook")["ok"]) and std_prog.ribbons == 100 and std_prog.get_prince_count("cook") == 1, "Standard allows game award_finish")
	_assert(not bool(std_prog.debug_reset()["ok"]) and std_prog.ribbons == 100, "Standard refuses debug_reset and preserves state")

	_assert(sm.call("switch_character", free_id) == OK, "switched back to Free princess")
	sm.free()


func _test_separate_state_per_character_and_corrupt_backup() -> void:
	var case_dir: String = _make_case_dir("separate_and_corrupt")
	var sm: Node = _make_local_save_manager(case_dir)
	var id1: String = String(sm.call("get_active_character_id"))

	# Princess 1 gets 250 ribbons and 2 tailor princes + Bronze tailor
	var p1: Progression = sm.get("current_progression") as Progression
	p1.award_finish(1, "tailor")
	p1.award_finish(1, "tailor")
	p1.award_finish(2, "tailor")
	p1.level_up("tailor")
	_assert(sm.call("save_progression", p1) == OK, "saved princess 1 progression")
	var roster: CharacterRoster = sm.get("character_roster") as CharacterRoster
	_assert(not FileAccess.file_exists(roster.get_progression_path_for(id1) + ".tmp"), "atomic progression write left no .tmp")

	# Princess 2 starts completely fresh at zero
	var c2: Dictionary = sm.call("create_character", "Princess Second", CharacterRoster.MODE_STANDARD) as Dictionary
	var id2: String = String(c2["id"])
	var p2: Progression = sm.get("current_progression") as Progression
	_assert(p2.ribbons == 0 and p2.get_prince_count("tailor") == 0 and p2.get_craft_level("tailor") == 0, "new princess starts at zero progression")
	p2.award_finish(1, "astrologer")
	_assert(sm.call("save_progression", p2) == OK, "saved princess 2 progression")

	# Switch back to Princess 1 -> her state is intact
	_assert(sm.call("switch_character", id1) == OK, "switched to princess 1")
	var p1_re: Progression = sm.get("current_progression") as Progression
	_assert(p1_re.ribbons == 175 and p1_re.get_prince_count("tailor") == 2 and p1_re.get_craft_level("tailor") == 1 and p1_re.get_prince_count("astrologer") == 0, "princess 1 progression isolated and restored")

	# Switch back to Princess 2 -> her state is intact
	_assert(sm.call("switch_character", id2) == OK, "switched to princess 2")
	var p2_re: Progression = sm.get("current_progression") as Progression
	_assert(p2_re.ribbons == 100 and p2_re.get_prince_count("astrologer") == 1 and p2_re.get_craft_level("tailor") == 0, "princess 2 progression isolated and restored")

	# Corrupt progression.json -> backed up to .corrupt and falls back to all zeros
	var prog2_path: String = roster.get_progression_path_for(id2)
	var bad_txt: String = "{corrupt progression!!"
	var f: FileAccess = FileAccess.open(prog2_path, FileAccess.WRITE)
	f.store_string(bad_txt)
	f.close()
	var p2_corrupt: Progression = sm.call("load_progression") as Progression
	_assert(p2_corrupt.ribbons == 0 and p2_corrupt.get_prince_count("astrologer") == 0, "corrupt progression.json falls back to zero")
	_assert(FileAccess.file_exists(prog2_path + ".corrupt"), "corrupt progression.json backed up to .corrupt")
	_assert(FileAccess.get_file_as_string(prog2_path + ".corrupt") == bad_txt, ".corrupt preserves original broken bytes")

	sm.free()


func _test_princes_and_crafts_ui_free_vs_standard() -> void:
	var case_dir: String = _make_case_dir("ui_scene_test")
	var sm: Node = _make_local_save_manager(case_dir)
	var packed: PackedScene = ResourceLoader.load(PRINCES_AND_CRAFTS_SCENE) as PackedScene
	_assert(packed != null, "princes_and_crafts.tscn loads as PackedScene")
	if packed == null:
		sm.free()
		return

	# 1. Free princess: test tools ARE built
	var free_ui: Node = packed.instantiate()
	free_ui.set("save_manager_override", sm)
	root.add_child(free_ui)
	await process_frame
	await process_frame
	_assert(bool(free_ui.call("has_test_tools")), "Princes & Crafts builds test tools for Free princess")
	free_ui.queue_free()
	await process_frame

	# 2. Standard princess: test tools are NOT built at all
	var std_res: Dictionary = sm.call("create_character", "Princess StandardUI", CharacterRoster.MODE_STANDARD) as Dictionary
	_assert(bool(std_res.get("ok", false)), "created Standard princess for UI test")
	var std_ui: Node = packed.instantiate()
	std_ui.set("save_manager_override", sm)
	root.add_child(std_ui)
	await process_frame
	await process_frame
	_assert(not bool(std_ui.call("has_test_tools")), "Princes & Crafts does NOT build test tools for Standard princess")
	_assert(std_ui.get("_reset_modal") == null, "Reset modal is NOT built for Standard princess")
	std_ui.queue_free()
	await process_frame

	sm.free()


func _remove_dir_recursive(path: String) -> void:
	var dir: DirAccess = DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var full: String = path.path_join(entry)
			if dir.current_is_dir():
				_remove_dir_recursive(full)
			else:
				DirAccess.remove_absolute(full)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)
