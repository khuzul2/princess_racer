class_name CastleNav
extends RefCounted

## Lightweight scene-return and initial-view handoff for the 3D Castle Screen.
## Keeps scripts/racing/ untouched while letting every sub-screen (Royal Persona,
## Royal Stables, Princes & Crafts, Solo/Tailor Race, Proving Grounds) return
## cleanly to the castle when launched from it.

const CASTLE_SCREEN_SCENE: String = "res://scenes/ui/castle_screen.tscn"
const MAIN_MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"

static var _return_hub_scene: String = ""
static var _pending_creator_mode: int = -1
static var _pending_mounts_domain: int = -1


static func set_return_hub(scene_path: String) -> void:
	_return_hub_scene = scene_path.strip_edges()


static func clear_return_hub() -> void:
	_return_hub_scene = ""


static func get_return_hub() -> String:
	return _return_hub_scene


static func peek_resolved_scene_path(requested_path: String) -> String:
	if requested_path == MAIN_MENU_SCENE and not _return_hub_scene.is_empty():
		return _return_hub_scene
	return requested_path


static func resolve_scene_path(requested_path: String) -> String:
	if requested_path == MAIN_MENU_SCENE and not _return_hub_scene.is_empty():
		var target: String = _return_hub_scene
		_return_hub_scene = ""
		return target
	return requested_path


static func request_creator_mode(mode_idx: int) -> void:
	_pending_creator_mode = clampi(mode_idx, 0, 2)


static func consume_creator_mode() -> int:
	var val: int = _pending_creator_mode
	_pending_creator_mode = -1
	return val


static func request_mounts_domain(domain_idx: int) -> void:
	_pending_mounts_domain = clampi(domain_idx, 0, 1)


static func consume_mounts_domain() -> int:
	var val: int = _pending_mounts_domain
	_pending_mounts_domain = -1
	return val


static func clear_pending_requests() -> void:
	_pending_creator_mode = -1
	_pending_mounts_domain = -1
