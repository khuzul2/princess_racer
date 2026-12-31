extends SceneTree

## Wardrobe checks for Royal Persona:
## W1 every garment has a card picture that is not blank,
## W2 every garment puts a visible mesh on the princess,
## W3 opening, using and closing a custom colour picker does not crash the game.
## W3 fails as an engine crash, so its non-zero exit code is the failure.
##
##   godot --headless --script res://tools/headless_wardrobe_ui_verify.gd

const CREATOR_SCENE: String = "res://scenes/ui/character_creator.tscn"
const PRINCESS_SCENE: String = "res://scenes/entities/princess_character.tscn"

var _failures: int = 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await _wait(2)
	await _check_garments()
	await _check_colour_pickers()
	if _failures > 0:
		print("FAIL: %d wardrobe check(s) failed." % _failures)
		quit(1)
		return
	print("PASS: wardrobe cards, garment meshes and custom colour pickers.")
	quit(0)


func _wait(frames: int) -> void:
	for i: int in range(frames):
		await process_frame


func _fail(message: String) -> void:
	_failures += 1
	print("FAIL: ", message)


func _check_garments() -> void:
	var wdb: Node = root.get_node("WardrobeDB")
	var princess: PrincessCharacter = (load(PRINCESS_SCENE) as PackedScene).instantiate() as PrincessCharacter
	root.add_child(princess)
	princess.ensure_initialized()
	await _wait(2)
	var count: int = 0
	for slot: int in range(GarmentData.SLOT_KEYS.size()):
		for gd: GarmentData in wdb.call("get_garments_by_slot", slot):
			count += 1
			_check_card(gd)
			var prof: PrincessProfile = PrincessProfile.new()
			for key: String in GarmentData.SLOT_KEYS:
				prof.set_equipped_item(key, &"")
			prof.set_equipped_item(GarmentData.slot_to_key(gd.slot), gd.id)
			princess.apply_profile(prof, false)
			await process_frame
			var visible_meshes: int = 0
			for mesh: MeshInstance3D in princess.get_wardrobe_slot_meshes(GarmentData.slot_to_key(gd.slot)):
				if mesh.mesh != null and mesh.is_visible_in_tree():
					visible_meshes += 1
			if visible_meshes == 0:
				_fail("W2 %s shows no mesh on the princess" % gd.id)
	if count == 0:
		_fail("no garments found")
	print("Checked %d garments." % count)
	princess.queue_free()


func _check_card(gd: GarmentData) -> void:
	if not ResourceLoader.exists(gd.icon_path):
		_fail("W1 %s has no card picture" % gd.id)
		return
	var image: Image = (load(gd.icon_path) as Texture2D).get_image()
	var used: Rect2i = image.get_used_rect()
	if used.size.x < 20 or used.size.y < 8:
		_fail("W1 %s has a blank card picture" % gd.id)


func _check_colour_pickers() -> void:
	var wdb: Node = root.get_node("WardrobeDB")
	var creator: Node = (load(CREATOR_SCENE) as PackedScene).instantiate()
	root.add_child(creator)
	await _wait(10)
	creator.select_main_mode(1)
	await _wait(3)
	# One clothing slot and one jewelry slot: the two paintbox layouts.
	for slot: int in [GarmentData.GarmentSlot.BOTTOM, GarmentData.GarmentSlot.NECKLACE]:
		var key: String = GarmentData.slot_to_key(slot)
		var first: GarmentData = wdb.call("get_garments_by_slot", slot)[0]
		creator.select_paperdoll_tile(creator._find_paperdoll_idx_for_slot(slot))
		creator.profile.set_equipped_item(key, first.id)
		creator._restyle_paintbox_open = true
		creator._apply_profile_to_princess(false)
		creator._populate_active_content()
		await _wait(3)
		for picker_key: String in ["wpal_0", "wpal_active_wheel"]:
			if not creator._pickers.has(picker_key):
				_fail("W3 %s has no %s picker" % [key, picker_key])
				continue
			var button: ColorPickerButton = creator._pickers[picker_key]
			button.get_popup().popup_centered()
			await _wait(2)
			button.get_picker().color_changed.emit(Color(0.2, 0.6, 0.8))
			await _wait(1)
			button.get_popup().hide()
			await _wait(3)
	creator.queue_free()
