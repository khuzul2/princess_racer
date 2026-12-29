extends SceneTree

# Deterministic Vulkan Forward+ Before/After Visual & Performance Benchmark Harness
# Usage:
#   godot --rendering-driver vulkan --script res://tools/render_before_after_ab.gd -- --workstream=all --phase=before --out-dir=test_output/ab_eval
#   godot --rendering-driver vulkan --script res://tools/render_before_after_ab.gd -- --workstream=clouds --phase=after --out-dir=test_output/ab_eval
#   godot --rendering-driver vulkan --script res://tools/render_before_after_ab.gd -- --workstream=clouds --phase=compare --out-dir=test_output/ab_eval

const PROVING_GROUNDS_SCENE: String = "res://scenes/tracks/royal_proving_grounds.tscn"
const CREATOR_SCENE: String = "res://scenes/ui/character_creator.tscn"

var _workstream: String = "all"
var _phase: String = "before"
var _out_dir: String = "test_output/ab_eval"
var _skip_video: bool = false
var _impostor_mode: int = -1
var _backdrop_mode: int = -1
var _clouds_enabled: int = -1


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for arg: String in args:
		if arg.begins_with("--workstream="):
			_workstream = arg.substr(13).strip_edges().to_lower()
		elif arg.begins_with("--phase="):
			_phase = arg.substr(8).strip_edges().to_lower()
		elif arg.begins_with("--out-dir="):
			_out_dir = arg.substr(10).strip_edges()
		elif arg == "--skip-video":
			_skip_video = true
		elif arg.begins_with("--impostor-mode="):
			_impostor_mode = int(arg.substr(16))
		elif arg.begins_with("--backdrop-mode="):
			_backdrop_mode = int(arg.substr(16))
		elif arg.begins_with("--clouds="):
			_clouds_enabled = int(arg.substr(9))

	var abs_out: String = _out_dir
	if not abs_out.is_absolute_path():
		abs_out = ProjectSettings.globalize_path("res://").path_join(_out_dir)
	DirAccess.make_dir_recursive_absolute(abs_out)

	if _phase == "compare":
		_build_comparisons(abs_out)
		quit(0)
		return

	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(get_root().get_viewport_rid(), true)

	await process_frame
	await process_frame

	var telemetry: Dictionary = {
		"phase": _phase,
		"workstream": _workstream,
		"renderer": RenderingServer.get_video_adapter_name(),
		"shots": {},
	}

	var run_pg: bool = (_workstream == "all" or _workstream == "clouds" or _workstream == "impostors")
	var run_cc: bool = (_workstream == "all" or _workstream == "backdrop")

	if run_pg:
		await _capture_proving_grounds(abs_out, telemetry["shots"] as Dictionary)
	if run_cc:
		await _capture_configurator(abs_out, telemetry["shots"] as Dictionary)

	var tele_path: String = abs_out.path_join("telemetry_%s_%s.json" % [_workstream, _phase])
	var f: FileAccess = FileAccess.open(tele_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(telemetry, "\t"))
		f.close()
	print("[render_before_after_ab] Wrote telemetry: %s" % tele_path)

	# Also write merged telemetry_<phase>.json so --phase=compare finds workstream-specific or "all" runs
	var merged_path: String = abs_out.path_join("telemetry_%s.json" % _phase)
	var merged: Dictionary = {}
	if FileAccess.file_exists(merged_path):
		var existing: Variant = JSON.parse_string(FileAccess.get_file_as_string(merged_path))
		if existing is Dictionary:
			merged = existing as Dictionary
	if not merged.has("shots") or not (merged["shots"] is Dictionary):
		merged["shots"] = {}
	merged["renderer"] = telemetry["renderer"]
	merged["phase"] = _phase
	var dst_shots: Dictionary = merged["shots"] as Dictionary
	var src_shots: Dictionary = telemetry["shots"] as Dictionary
	for k: Variant in src_shots.keys():
		dst_shots[k] = src_shots[k]
	var mf: FileAccess = FileAccess.open(merged_path, FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(merged, "\t"))
		mf.close()

	print("[render_before_after_ab] Completed phase=%s workstream=%s" % [_phase, _workstream])
	quit(0)


func _measure_steady_metrics(sample_frames: int = 40) -> Dictionary:
	var vp_rid: RID = get_root().get_viewport_rid()
	for _w: int in range(12):
		await process_frame

	var wall_samples: Array[float] = []
	var rgpu_samples: Array[float] = []
	var rcpu_samples: Array[float] = []
	var sum_draws: float = 0.0
	var sum_prims: float = 0.0
	var last_vram_mb: float = 0.0

	var prev_usec: int = Time.get_ticks_usec()
	for _i: int in range(sample_frames):
		await process_frame
		var now_usec: int = Time.get_ticks_usec()
		var dt_ms: float = float(now_usec - prev_usec) / 1000.0
		prev_usec = now_usec
		wall_samples.append(dt_ms)
		rgpu_samples.append(RenderingServer.viewport_get_measured_render_time_gpu(vp_rid))
		rcpu_samples.append(RenderingServer.viewport_get_measured_render_time_cpu(vp_rid))
		sum_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		sum_prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		last_vram_mb = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0)

	wall_samples.sort()
	rgpu_samples.sort()
	rcpu_samples.sort()

	var mean_wall: float = _mean(wall_samples)
	var mean_rgpu: float = _mean(rgpu_samples)
	var mean_rcpu: float = _mean(rcpu_samples)
	var p95_idx: int = clampi(int(float(sample_frames) * 0.95), 0, sample_frames - 1)
	var p95_rgpu: float = rgpu_samples[p95_idx]
	var mean_draws: int = int(roundf(sum_draws / float(sample_frames)))
	var mean_prims: int = int(roundf(sum_prims / float(sample_frames)))
	return {
		"wall_ms": snappedf(mean_wall, 0.01),
		"fps": snappedf(1000.0 / maxf(0.1, mean_wall), 0.1),
		"r_gpu_ms": snappedf(mean_rgpu, 0.01),
		"r_gpu_p95_ms": snappedf(p95_rgpu, 0.01),
		"r_cpu_ms": snappedf(mean_rcpu, 0.01),
		"draws": mean_draws,
		"prims": mean_prims,
		"vram_mb": snappedf(last_vram_mb, 0.1),
	}


func _mean(arr: Array[float]) -> float:
	if arr.is_empty():
		return 0.0
	var s: float = 0.0
	for v: float in arr:
		s += v
	return s / float(arr.size())


func _grab_viewport_image() -> Image:
	RenderingServer.force_draw(false)
	await process_frame
	var img: Image = get_root().get_texture().get_image()
	if img != null and img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	return img


func _capture_proving_grounds(abs_out: String, out_shots: Dictionary) -> void:
	var packed: PackedScene = ResourceLoader.load(PROVING_GROUNDS_SCENE) as PackedScene
	if packed == null:
		printerr("[render_before_after_ab] Failed to load %s" % PROVING_GROUNDS_SCENE)
		return
	var pg: RoyalProvingGrounds = packed.instantiate() as RoyalProvingGrounds
	get_root().add_child(pg)
	for _i: int in range(6):
		await physics_frame
		await process_frame

	# Hide HUD during clean A/B beauty captures so frame comparisons are pure 3D pixels
	if pg.hud != null:
		pg.hud.visible = false

	# Apply optional feature overrides when present on RoyalProvingGrounds
	if _clouds_enabled >= 0 and pg.has_method("set_gaussian_clouds_enabled"):
		pg.call("set_gaussian_clouds_enabled", _clouds_enabled > 0)
	if _impostor_mode >= 0 and pg.has_method("set_distant_forest_mode"):
		pg.call("set_distant_forest_mode", _impostor_mode)

	# Create a deterministic free benchmark camera matching Proving Grounds' 43 deg lens + crease pass
	var bench_cam: Camera3D = Camera3D.new()
	bench_cam.name = "ABBenchmarkCamera"
	bench_cam.fov = 43.0
	bench_cam.near = 0.12
	bench_cam.far = 1400.0
	pg.add_child(bench_cam)
	bench_cam.current = true

	var pg_shots: Array[Dictionary] = [
		{
			"id": "pg_01_eyrie_overlook",
			"preset": "meadowbrook_pavilion",
			"pos": Vector3(56.0, 26.8, -42.0),
			"target": Vector3(-24.0, 14.0, -108.0),
		},
		{
			"id": "pg_02_sky_flight_ring",
			"preset": "meadowbrook_pavilion",
			"pos": Vector3(31.0, 24.5, -112.0),
			"target": Vector3(-42.0, 17.5, -106.0),
		},
		{
			"id": "pg_03_aerial_valley_ridges",
			"preset": "meadowbrook_pavilion",
			"pos": Vector3(16.0, 48.0, -118.0),
			"target": Vector3(-130.0, 18.0, 110.0),
		},
		{
			"id": "pg_04_courtyard_meadow",
			"preset": "meadowbrook_pavilion",
			"pos": Vector3(12.0, 5.2, 22.0),
			"target": Vector3(-18.0, 12.0, -120.0),
		},
		{
			"id": "pg_05_sunset_eyrie",
			"preset": "sunset_terrace",
			"pos": Vector3(56.0, 26.8, -42.0),
			"target": Vector3(-24.0, 14.0, -108.0),
		},
	]

	var shot_dir: String = abs_out.path_join(_phase)
	DirAccess.make_dir_recursive_absolute(shot_dir)

	var last_preset: String = ""
	var wm_ab: Node = get_root().get_node_or_null("WindManager")
	for sp: Dictionary in pg_shots:
		if wm_ab != null and wm_ab.has_method("reset_deterministic_clock"):
			wm_ab.call("reset_deterministic_clock")
		var sid: String = String(sp["id"])
		var preset_id: String = String(sp["preset"])
		if preset_id != last_preset:
			pg.apply_lighting_preset(preset_id)
			last_preset = preset_id
		bench_cam.global_position = sp["pos"] as Vector3
		bench_cam.look_at(sp["target"] as Vector3, Vector3.UP)
		await process_frame
		# In-process P-state-locked paired OFF vs ON delta when benchmarking clouds or impostors in 'after' phase!
		var paired_before_ms: float = -1.0
		var paired_before_prims: int = -1
		var paired_before_draws: int = -1
		if _phase == "after" and _workstream == "clouds" and pg.has_method("set_gaussian_clouds_enabled"):
			pg.call("set_gaussian_clouds_enabled", false)
			var mb_pair: Dictionary = await _measure_steady_metrics(30)
			paired_before_ms = float(mb_pair["r_gpu_ms"])
			paired_before_prims = int(mb_pair["prims"])
			paired_before_draws = int(mb_pair["draws"])
			pg.call("set_gaussian_clouds_enabled", true)
		elif _phase == "after" and _workstream == "impostors" and pg.has_method("set_distant_forest_mode"):
			pg.call("set_distant_forest_mode", 0)
			var mb_imp: Dictionary = await _measure_steady_metrics(30)
			paired_before_ms = float(mb_imp["r_gpu_ms"])
			paired_before_prims = int(mb_imp["prims"])
			paired_before_draws = int(mb_imp["draws"])
			pg.call("set_distant_forest_mode", _impostor_mode if _impostor_mode >= 0 else 1)

		var metrics: Dictionary = await _measure_steady_metrics(40)
		if paired_before_ms >= 0.0:
			metrics["paired_before_gpu_ms"] = snappedf(paired_before_ms, 0.01)
			metrics["paired_delta_gpu_ms"] = snappedf(float(metrics["r_gpu_ms"]) - paired_before_ms, 0.01)
			metrics["paired_before_prims"] = paired_before_prims
			metrics["paired_before_draws"] = paired_before_draws
		var img: Image = await _grab_viewport_image()
		if img != null:
			img.save_png(shot_dir.path_join("%s.png" % sid))
		out_shots[sid] = metrics
		var delta_str: String = ""
		if paired_before_ms >= 0.0:
			delta_str = " | paired_OFF=%.2f ms (Δ=%+.2f ms)" % [paired_before_ms, float(metrics["paired_delta_gpu_ms"])]
		print("[AB %s] %s | r_gpu=%.2f ms (p95=%.2f)%s | r_cpu=%.2f ms | draws=%d | prims=%d | vram=%.1f MB" % [
			_phase.to_upper(), sid,
			float(metrics["r_gpu_ms"]), float(metrics["r_gpu_p95_ms"]), delta_str,
			float(metrics["r_cpu_ms"]), int(metrics["draws"]), int(metrics["prims"]), float(metrics["vram_mb"])
		])

	# Smooth 3-second 60 FPS (180 frames) aerial fly-through video around High Eyrie & Valley
	if not _skip_video:
		pg.apply_lighting_preset("meadowbrook_pavilion")
		var frames_dir: String = abs_out.path_join("_tmp_frames_pg_%s" % _phase)
		DirAccess.make_dir_recursive_absolute(frames_dir)
		var total_frames: int = 180
		for fi: int in range(total_frames):
			var t: float = float(fi) / float(total_frames - 1)
			# Sweeping sky path from High Eyrie through the Sky-Ring corridor overlooking the valley ridges
			var p0: Vector3 = Vector3(58.0, 27.5, -46.0)
			var p1: Vector3 = Vector3(24.0, 25.0, -106.0)
			var p2: Vector3 = Vector3(-36.0, 32.0, -116.0)
			var u: float = 1.0 - t
			var cam_pos: Vector3 = p0 * (u * u) + p1 * (2.0 * u * t) + p2 * (t * t)
			var look_p: Vector3 = Vector3(
				lerpf(-20.0, -135.0, t),
				lerpf(17.0, 14.0, t),
				lerpf(-108.0, 40.0, t)
			)
			bench_cam.global_position = cam_pos
			bench_cam.look_at(look_p, Vector3.UP)
			await process_frame
			var fim: Image = await _grab_viewport_image()
			if fim != null:
				if fim.get_width() != 1280 or fim.get_height() != 720:
					fim.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
				fim.save_png(frames_dir.path_join("%04d.png" % fi))
		var mp4_path: String = abs_out.path_join("pg_sky_flythrough_%s.mp4" % _phase)
		_encode_mp4(frames_dir, mp4_path)
		_remove_dir_recursive(frames_dir)

	pg.queue_free()
	await process_frame
	await process_frame


func _capture_configurator(abs_out: String, out_shots: Dictionary) -> void:
	var packed: PackedScene = ResourceLoader.load(CREATOR_SCENE) as PackedScene
	if packed == null:
		printerr("[render_before_after_ab] Failed to load %s" % CREATOR_SCENE)
		return
	var cc: Node = packed.instantiate()
	get_root().add_child(cc)
	for _i: int in range(10):
		await physics_frame
		await process_frame

	# Apply optional backdrop mode override if supported
	var stage_bd: RoyalStageBackdrop = cc.get("_stage_backdrop") as RoyalStageBackdrop
	if _backdrop_mode >= 0 and stage_bd != null and stage_bd.has_method("set_backdrop_mode"):
		stage_bd.call("set_backdrop_mode", _backdrop_mode)

	var cc_shots: Array[Dictionary] = [
		{"id": "cc_01_rose_garden", "preset": "royal_rose_garden", "yaw": 168.0, "dist": 3.45, "focus_y": 0.92},
		{"id": "cc_02_sakura_closeup", "preset": "sakura_komorebi", "yaw": 206.0, "dist": 1.38, "focus_y": 1.38},
		{"id": "cc_03_moonlit_pond", "preset": "moonlit_pond", "yaw": 192.0, "dist": 3.55, "focus_y": 0.90},
		{"id": "cc_04_celestial_eyrie", "preset": "celestial_eyrie", "yaw": 152.0, "dist": 3.45, "focus_y": 0.94},
	]

	var shot_dir: String = abs_out.path_join(_phase)
	DirAccess.make_dir_recursive_absolute(shot_dir)

	for sp: Dictionary in cc_shots:
		var sid: String = String(sp["id"])
		if cc.has_method("apply_atmosphere_preset"):
			cc.call("apply_atmosphere_preset", String(sp["preset"]))
		cc.set("_turntable_yaw_deg", float(sp["yaw"]))
		cc.set("_turntable_yaw_target", float(sp["yaw"]))
		cc.set("_cam_dist", float(sp["dist"]))
		cc.set("_cam_dist_target", float(sp["dist"]))
		cc.set("_focus_y", float(sp["focus_y"]))
		cc.set("_focus_y_target", float(sp["focus_y"]))
		for _f: int in range(6):
			await process_frame
		var metrics: Dictionary = await _measure_steady_metrics(40)
		var img: Image = await _grab_viewport_image()
		if img != null:
			img.save_png(shot_dir.path_join("%s.png" % sid))
		out_shots[sid] = metrics
		print("[AB %s] %s | r_gpu=%.2f ms (p95=%.2f) | r_cpu=%.2f ms | draws=%d | prims=%d | vram=%.1f MB" % [
			_phase.to_upper(), sid,
			float(metrics["r_gpu_ms"]), float(metrics["r_gpu_p95_ms"]),
			float(metrics["r_cpu_ms"]), int(metrics["draws"]), int(metrics["prims"]), float(metrics["vram_mb"])
		])

	# Smooth 3-second 60 FPS (180 frames) Sakura Courtyard turntable orbit + zoom video
	if not _skip_video:
		if cc.has_method("apply_atmosphere_preset"):
			cc.call("apply_atmosphere_preset", "sakura_komorebi")
		var frames_dir: String = abs_out.path_join("_tmp_frames_cc_%s" % _phase)
		DirAccess.make_dir_recursive_absolute(frames_dir)
		var total_frames: int = 180
		for fi: int in range(total_frames):
			var t: float = float(fi) / float(total_frames - 1)
			var yaw_d: float = lerpf(132.0, 228.0, t)
			var zoom_wave: float = sin(t * PI)
			var dist_v: float = lerpf(3.45, 1.48, zoom_wave * zoom_wave)
			var fy_v: float = lerpf(0.92, 1.36, zoom_wave * zoom_wave)
			cc.set("_turntable_yaw_deg", yaw_d)
			cc.set("_turntable_yaw_target", yaw_d)
			cc.set("_cam_dist", dist_v)
			cc.set("_cam_dist_target", dist_v)
			cc.set("_focus_y", fy_v)
			cc.set("_focus_y_target", fy_v)
			await process_frame
			var fim: Image = await _grab_viewport_image()
			if fim != null:
				if fim.get_width() != 1280 or fim.get_height() != 720:
					fim.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
				fim.save_png(frames_dir.path_join("%04d.png" % fi))
		var mp4_path: String = abs_out.path_join("cc_orbit_%s.mp4" % _phase)
		_encode_mp4(frames_dir, mp4_path)
		_remove_dir_recursive(frames_dir)

	cc.queue_free()
	await process_frame
	await process_frame


func _build_comparisons(abs_out: String) -> void:
	var before_dir: String = abs_out.path_join("before")
	var after_dir: String = abs_out.path_join("after")
	var cmp_dir: String = abs_out.path_join("compare")
	DirAccess.make_dir_recursive_absolute(cmp_dir)

	var target_shots: PackedStringArray = PackedStringArray()
	if _workstream == "clouds" or _workstream == "impostors" or _workstream == "all":
		target_shots.append_array(PackedStringArray([
			"pg_01_eyrie_overlook",
			"pg_02_sky_flight_ring",
			"pg_03_aerial_valley_ridges",
			"pg_04_courtyard_meadow",
			"pg_05_sunset_eyrie",
		]))
	if _workstream == "backdrop" or _workstream == "all":
		target_shots.append_array(PackedStringArray([
			"cc_01_rose_garden",
			"cc_02_sakura_closeup",
			"cc_03_moonlit_pond",
			"cc_04_celestial_eyrie",
		]))

	var rows: Array[Image] = []
	var tile_w: int = 960
	var tile_h: int = 540
	var gap: int = 8

	for sid: String in target_shots:
		var bp: String = before_dir.path_join("%s.png" % sid)
		var ap: String = after_dir.path_join("%s.png" % sid)
		if not FileAccess.file_exists(bp) or not FileAccess.file_exists(ap):
			continue
		var ib: Image = Image.load_from_file(bp)
		var ia: Image = Image.load_from_file(ap)
		if ib == null or ia == null:
			continue
		ib.convert(Image.FORMAT_RGBA8)
		ia.convert(Image.FORMAT_RGBA8)
		ib.resize(tile_w, tile_h, Image.INTERPOLATE_LANCZOS)
		ia.resize(tile_w, tile_h, Image.INTERPOLATE_LANCZOS)

		var pair: Image = Image.create(tile_w * 2 + gap, tile_h, false, Image.FORMAT_RGBA8)
		pair.fill(Color(0.11, 0.08, 0.14, 1.0))
		pair.blit_rect(ib, Rect2i(0, 0, tile_w, tile_h), Vector2i(0, 0))
		pair.blit_rect(ia, Rect2i(0, 0, tile_w, tile_h), Vector2i(tile_w + gap, 0))
		# Crisp gold vertical divider bar between Before (Left) and After (Right)
		for y: int in range(tile_h):
			for x: int in range(tile_w + 2, tile_w + gap - 2):
				pair.set_pixel(x, y, Color(0.88, 0.74, 0.42, 1.0))
		pair.save_png(cmp_dir.path_join("compare_%s.png" % sid))
		rows.append(pair)

	if not rows.is_empty():
		var sheet_w: int = rows[0].get_width()
		var sheet_h: int = rows.size() * tile_h + (rows.size() - 1) * gap
		var sheet: Image = Image.create(sheet_w, sheet_h, false, Image.FORMAT_RGBA8)
		sheet.fill(Color(0.08, 0.06, 0.10, 1.0))
		for ri: int in range(rows.size()):
			sheet.blit_rect(rows[ri], Rect2i(0, 0, sheet_w, tile_h), Vector2i(0, ri * (tile_h + gap)))
		var sheet_path: String = cmp_dir.path_join("compare_sheet_%s.png" % _workstream)
		sheet.save_png(sheet_path)
		print("[render_before_after_ab] Saved Before|After sheet: %s" % sheet_path)

	# Side-by-side hstack 60 FPS comparison videos via ffmpeg
	for stem: String in ["pg_sky_flythrough", "cc_orbit"]:
		if stem == "pg_sky_flythrough" and _workstream == "backdrop":
			continue
		if stem == "cc_orbit" and (_workstream == "clouds" or _workstream == "impostors"):
			continue
		var vb: String = abs_out.path_join("%s_before.mp4" % stem)
		var va: String = abs_out.path_join("%s_after.mp4" % stem)
		if FileAccess.file_exists(vb) and FileAccess.file_exists(va):
			var vout: String = cmp_dir.path_join("compare_%s_%s_60fps.mp4" % [stem, _workstream])
			var args_v: PackedStringArray = PackedStringArray([
				"-y", "-i", vb, "-i", va,
				"-filter_complex", "[0:v]scale=960:540[l];[1:v]scale=960:540[r];[l][r]hstack=inputs=2",
				"-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "17", vout,
			])
			var out_log: Array = []
			var code: int = OS.execute("ffmpeg", args_v, out_log, true)
			if code == 0:
				print("[render_before_after_ab] Saved Before|After video: %s" % vout)
			else:
				printerr("[render_before_after_ab] ffmpeg hstack failed (%d)" % code)

	# Markdown telemetry diff report
	var tb_path: String = abs_out.path_join("telemetry_before.json")
	var ta_path: String = abs_out.path_join("telemetry_after.json")
	if FileAccess.file_exists(tb_path) and FileAccess.file_exists(ta_path):
		var jb: Variant = JSON.parse_string(FileAccess.get_file_as_string(tb_path))
		var ja: Variant = JSON.parse_string(FileAccess.get_file_as_string(ta_path))
		if jb is Dictionary and ja is Dictionary:
			var sb: Dictionary = (jb as Dictionary).get("shots", {}) as Dictionary
			var sa: Dictionary = (ja as Dictionary).get("shots", {}) as Dictionary
			var lines: PackedStringArray = PackedStringArray([
				"# Before vs. After Telemetry Report (`%s`)" % _workstream,
				"",
				"| Shot | GPU ms (Before → After) | Δ GPU ms | Draw Calls (B → A) | Primitives (B → A) | VRAM MB (B → A) |",
				"| :--- | :---: | :---: | :---: | :---: | :---: |",
			])
			for sid2: String in target_shots:
				if not sb.has(sid2) or not sa.has(sid2):
					continue
				var mb: Dictionary = sb[sid2] as Dictionary
				var ma: Dictionary = sa[sid2] as Dictionary
				var gb: float = float(mb.get("r_gpu_ms", 0.0))
				var ga: float = float(ma.get("r_gpu_ms", 0.0))
				var dg: float = ga - gb
				lines.append("| `%s` | %.2f → %.2f | %+.2f ms | %d → %d | %d → %d | %.1f → %.1f |" % [
					sid2, gb, ga, dg,
					int(mb.get("draws", 0)), int(ma.get("draws", 0)),
					int(mb.get("prims", 0)), int(ma.get("prims", 0)),
					float(mb.get("vram_mb", 0.0)), float(ma.get("vram_mb", 0.0)),
				])
			var md_path: String = cmp_dir.path_join("telemetry_diff_%s.md" % _workstream)
			var df: FileAccess = FileAccess.open(md_path, FileAccess.WRITE)
			if df != null:
				df.store_string("\n".join(lines) + "\n")
				df.close()
			print("[render_before_after_ab] Saved telemetry diff: %s" % md_path)


func _encode_mp4(frames_dir: String, out_mp4: String) -> void:
	var ff_args: PackedStringArray = PackedStringArray([
		"-y", "-framerate", "60",
		"-i", frames_dir.path_join("%04d.png"),
		"-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "17",
		out_mp4,
	])
	var out_log: Array = []
	var code: int = OS.execute("ffmpeg", ff_args, out_log, true)
	if code == 0:
		print("[render_before_after_ab] Encoded 60 FPS video: %s" % out_mp4)
	else:
		printerr("[render_before_after_ab] ffmpeg failed (%d) for %s" % [code, out_mp4])


func _remove_dir_recursive(path: String) -> void:
	var d: DirAccess = DirAccess.open(path)
	if d == null:
		return
	d.list_dir_begin()
	var fn: String = d.get_next()
	while fn != "":
		if not d.current_is_dir():
			d.remove(fn)
		fn = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(path)
