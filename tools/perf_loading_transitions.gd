extends SceneTree

## Times every screen change in real time: total wait until the new screen has
## drawn 10 frames, and the longest frame in between (the freeze the player sees).
## Run windowed, never with --fixed-fps or --headless:
##   godot --path . --audio-driver Dummy --script res://tools/perf_loading_transitions.gd
## "-- --shots=<folder>" also saves pictures of the loading screen.

const MENU: String = "res://scenes/ui/main_menu.tscn"

var _last_usec: int = 0
var _worst_ms: float = 0.0
var _shot_dir: String = ""


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			_shot_dir = arg.trim_prefix("--shots=")
	_run.call_deferred()


func _run() -> void:
	print("TIMING engine_start_to_script_ms=%d" % Time.get_ticks_msec())
	await _measure("startup -> menu", func() -> void: change_scene_to_file(MENU), "MainMenu")
	await _measure("menu -> persona", func() -> void: current_scene.call("_on_creator_pressed"), "character_creator")
	await _measure("persona -> menu", func() -> void: current_scene.call("_on_back_requested"), "main_menu")
	await _measure("menu -> stables", func() -> void: current_scene.call("_on_mounts_pressed"), "mounts_configurator")
	await _measure("stables -> persona", func() -> void: current_scene.call("_request_leave_to", "res://scenes/ui/character_creator.tscn"), "character_creator")
	await _measure("persona -> stables", func() -> void: current_scene.call("_request_leave_to", "res://scenes/ui/mounts_configurator.tscn"), "mounts_configurator")
	await _measure("stables -> menu", func() -> void: current_scene.call("_on_back_requested"), "main_menu")
	for round_no: int in [1, 2]:
		await _measure("menu -> grounds #%d" % round_no, func() -> void: current_scene.call("_on_race_pressed"), "royal_proving_grounds")
		await _measure("grounds -> menu #%d" % round_no, func() -> void: current_scene.call("_on_return_to_menu"), "main_menu")
	print("TIMING done")
	quit(0)


func _on_screen(script_name: String) -> bool:
	var scene: Node = current_scene
	if scene == null or not scene.is_node_ready():
		return false
	var script: Script = scene.get_script() as Script
	if script == null:
		return false
	var file: String = script.resource_path.get_file().get_basename()
	return file == script_name or file == script_name.to_snake_case()


func _measure(label: String, go: Callable, script_name: String) -> void:
	for i: int in 30:
		await process_frame
	var t0: int = Time.get_ticks_usec()
	_last_usec = t0
	_worst_ms = 0.0
	go.call()
	var frames_after: int = 0
	var shot_no: int = 0
	var shot_usec: int = 0
	while frames_after < 10:
		await process_frame
		var now: int = Time.get_ticks_usec()
		_worst_ms = maxf(_worst_ms, float(now - _last_usec) / 1000.0)
		_last_usec = now
		var loading: Node = root.get_node_or_null("RoyalLoadingScreen")
		if _on_screen(script_name) and loading == null:
			frames_after += 1
		if not _shot_dir.is_empty() and loading != null and now - shot_usec > 350000:
			shot_usec = now
			shot_no += 1
			root.get_texture().get_image().save_png("%s/%s_%02d.png" % [_shot_dir, label.validate_filename().replace(" ", "_"), shot_no])
			_last_usec = Time.get_ticks_usec()
		if now - t0 > 60000000:
			print("TIMING %s TIMEOUT" % label)
			quit(1)
			return
	print("TIMING %-22s total_ms=%6.0f longest_frame_ms=%6.0f" % [label, float(Time.get_ticks_usec() - t0) / 1000.0, _worst_ms])
