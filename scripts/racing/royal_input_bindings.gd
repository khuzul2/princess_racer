class_name RoyalInputBindings
extends RefCounted

# Canonical cross-device input actions for On-Foot Exploration, Ground Racing & Sky-Wing Flight.
# Supports WASD + Arrows, Mouse Look, and Standard Gamepad / Joy-Con (Left Stick, Right Stick, A/B/X/Y).

static var _registered: bool = false


static func ensure_registered() -> void:
	if _registered and InputMap.has_action(&"move_forward"):
		return
	_registered = true

	_bind_action(&"move_forward", [KEY_W, KEY_UP] as Array[Key], [] as Array[JoyButton], [
		{"axis": JOY_AXIS_LEFT_Y, "val": -1.0},
	] as Array[Dictionary])
	_bind_action(&"move_back", [KEY_S, KEY_DOWN] as Array[Key], [] as Array[JoyButton], [
		{"axis": JOY_AXIS_LEFT_Y, "val": 1.0},
	] as Array[Dictionary])
	_bind_action(&"move_left", [KEY_A, KEY_LEFT] as Array[Key], [] as Array[JoyButton], [
		{"axis": JOY_AXIS_LEFT_X, "val": -1.0},
	] as Array[Dictionary])
	_bind_action(&"move_right", [KEY_D, KEY_RIGHT] as Array[Key], [] as Array[JoyButton], [
		{"axis": JOY_AXIS_LEFT_X, "val": 1.0},
	] as Array[Dictionary])

	_bind_action(&"cam_look_left", [KEY_J] as Array[Key], [] as Array[JoyButton], [
		{"axis": JOY_AXIS_RIGHT_X, "val": -1.0},
	] as Array[Dictionary])
	_bind_action(&"cam_look_right", [KEY_L] as Array[Key], [] as Array[JoyButton], [
		{"axis": JOY_AXIS_RIGHT_X, "val": 1.0},
	] as Array[Dictionary])
	_bind_action(&"cam_look_up", [KEY_I] as Array[Key], [] as Array[JoyButton], [
		{"axis": JOY_AXIS_RIGHT_Y, "val": -1.0},
	] as Array[Dictionary])
	_bind_action(&"cam_look_down", [KEY_K] as Array[Key], [] as Array[JoyButton], [
		{"axis": JOY_AXIS_RIGHT_Y, "val": 1.0},
	] as Array[Dictionary])

	# Button A (Space / Joy Bottom Action): Jump on foot, Jump & Hold-to-Drift on Ground, Leap/Wingbeat & Hold-Sky-Drift in Air
	_bind_action(&"action_jump_drift", [KEY_SPACE] as Array[Key], [JOY_BUTTON_A] as Array[JoyButton], [] as Array[Dictionary])

	# Sprint (Hold Left Shift / L3 / LB / RT on foot) & Mount Signature Ability
	_bind_action(&"action_sprint_boost", [KEY_SHIFT] as Array[Key], [JOY_BUTTON_LEFT_STICK, JOY_BUTTON_LEFT_SHOULDER] as Array[JoyButton], [
		{"axis": JOY_AXIS_TRIGGER_RIGHT, "val": 1.0},
	] as Array[Dictionary])

	# Combat Dodge-Roll on foot (Left Alt / Gamepad B-Circle)
	_bind_action(&"action_dodge_roll", [KEY_ALT] as Array[Key], [JOY_BUTTON_B] as Array[JoyButton], [] as Array[Dictionary])

	# Mount / Dismount / Armory Rack Interaction (E / F / Joy Y)
	_bind_action(&"action_interact_mount", [KEY_E, KEY_F] as Array[Key], [JOY_BUTTON_Y] as Array[JoyButton], [] as Array[Dictionary])

	# Primary Weapon Attack / Fire Bow (Left Mouse Button / V / Joy X / RB)
	_bind_action(&"action_primary_attack", [KEY_V] as Array[Key], [JOY_BUTTON_X, JOY_BUTTON_RIGHT_SHOULDER] as Array[JoyButton], [] as Array[Dictionary], [MOUSE_BUTTON_LEFT] as Array[MouseButton])

	# Secondary Heavy Attack / Couch Jousting Lance / Over-the-Shoulder Bow Aim (Right Mouse Button / LT)
	_bind_action(&"action_secondary_aim_heavy", [] as Array[Key], [] as Array[JoyButton], [
		{"axis": JOY_AXIS_TRIGGER_LEFT, "val": 1.0},
	] as Array[Dictionary], [MOUSE_BUTTON_RIGHT] as Array[MouseButton])

	# Soft/Hard Combat Target Lock (Middle Mouse Button / Q / R3 Right-Stick Click)
	_bind_action(&"action_target_lock", [KEY_Q] as Array[Key], [JOY_BUTTON_RIGHT_STICK] as Array[JoyButton], [] as Array[Dictionary], [MOUSE_BUTTON_MIDDLE] as Array[MouseButton])

	# Royal Wooden Armory Hotbar ([1] Sword • [2] Lance • [3] Bow • [4/H] Sheathe / D-Pad)
	_bind_action(&"action_weapon_1", [KEY_1] as Array[Key], [JOY_BUTTON_DPAD_LEFT] as Array[JoyButton], [] as Array[Dictionary])
	_bind_action(&"action_weapon_2", [KEY_2] as Array[Key], [JOY_BUTTON_DPAD_UP] as Array[JoyButton], [] as Array[Dictionary])
	_bind_action(&"action_weapon_3", [KEY_3] as Array[Key], [JOY_BUTTON_DPAD_RIGHT] as Array[JoyButton], [] as Array[Dictionary])
	_bind_action(&"action_weapon_4", [KEY_4, KEY_H] as Array[Key], [JOY_BUTTON_DPAD_DOWN] as Array[JoyButton], [] as Array[Dictionary])

	# Hold-for-Temporary UI Cursor (F1 — Option C1)
	_bind_action(&"ui_hold_cursor", [KEY_F1] as Array[Key], [] as Array[JoyButton], [] as Array[Dictionary])

	# Brake / Air-Brake Flare / Descend (Ctrl / C)
	_bind_action(&"action_brake_descend", [KEY_CTRL, KEY_C] as Array[Key], [] as Array[JoyButton], [] as Array[Dictionary])

	# Paddock Whistle Quick-Swap / Recall (R)
	_bind_action(&"action_whistle_mounts", [KEY_R] as Array[Key], [] as Array[JoyButton], [] as Array[Dictionary])

	# Toggle Feel & Stage Lab Drawer (Tab / Joy Back-Select)
	_bind_action(&"ui_toggle_feel_lab", [KEY_TAB] as Array[Key], [JOY_BUTTON_BACK] as Array[JoyButton], [] as Array[Dictionary])

	# Reset Position to Paddock Courtyard (Backspace / F5)
	_bind_action(&"action_reset_paddock", [KEY_F5, KEY_BACKSPACE] as Array[Key], [] as Array[JoyButton], [] as Array[Dictionary])

	# Optional Flight Free-Look Hold (Left Alt or Middle Mouse Button — Option F1!)
	_bind_action(&"action_flight_free_look", [KEY_ALT] as Array[Key], [] as Array[JoyButton], [] as Array[Dictionary], [MOUSE_BUTTON_MIDDLE] as Array[MouseButton])

	# Bug 2A Fix: Strip KEY_SPACE from Godot's built-in ui_accept so jumping/flapping with Space
	# can NEVER accidentally fire a previously focused HUD popover button (like mount_pony)!
	if InputMap.has_action(&"ui_accept"):
		var to_remove: Array[InputEvent] = []
		for ev: InputEvent in InputMap.action_get_events(&"ui_accept"):
			if ev is InputEventKey:
				var kev: InputEventKey = ev as InputEventKey
				if kev.keycode == KEY_SPACE or kev.physical_keycode == KEY_SPACE:
					to_remove.append(ev)
		for rem: InputEvent in to_remove:
			InputMap.action_erase_event(&"ui_accept", rem)


static func get_move_vector() -> Vector2:
	ensure_registered()
	return Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")


static func get_camera_stick_vector() -> Vector2:
	ensure_registered()
	return Input.get_vector(&"cam_look_left", &"cam_look_right", &"cam_look_up", &"cam_look_down")


static func _bind_action(
	action_name: StringName,
	keys: Array[Key],
	joy_buttons: Array[JoyButton],
	joy_axes: Array[Dictionary],
	mouse_buttons: Array[MouseButton] = []
) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, 0.18)
	else:
		InputMap.action_erase_events(action_name)

	for k_v: Key in keys:
		var ev_k: InputEventKey = InputEventKey.new()
		ev_k.physical_keycode = k_v
		InputMap.action_add_event(action_name, ev_k)

	for mb_v: MouseButton in mouse_buttons:
		var ev_m: InputEventMouseButton = InputEventMouseButton.new()
		ev_m.button_index = mb_v
		InputMap.action_add_event(action_name, ev_m)

	for jb_v: JoyButton in joy_buttons:
		var ev_b: InputEventJoypadButton = InputEventJoypadButton.new()
		ev_b.button_index = jb_v
		InputMap.action_add_event(action_name, ev_b)

	for d: Dictionary in joy_axes:
		var ev_a: InputEventJoypadMotion = InputEventJoypadMotion.new()
		ev_a.axis = int(d.get("axis", 0)) as JoyAxis
		ev_a.axis_value = float(d.get("val", 1.0))
		InputMap.action_add_event(action_name, ev_a)
