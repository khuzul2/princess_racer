extends SceneTree
## Drives the player's horse one lap of the Solo Race on six lines through the road and logs
## every place that takes more than 4.5 m/s off it or stops it. Exit code 1 if it ever gets stuck.
## godot --headless --fixed-fps 60 --script res://tools/headless_race_snag_probe.gd

const PG := "res://scenes/tracks/royal_proving_grounds.tscn"

var _stuck := 0

func _init() -> void:
	_run()

func _run() -> void:
	await process_frame
	var sm: Node = root.get_node("SaveManager")
	var dir := OS.get_temp_dir().path_join("snag_probe_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(dir)
	sm.call("set_roster_base_dir", dir)
	sm.call("create_character", "Probe", CharacterRoster.MODE_STANDARD)
	sm.call("finish_character_creation", String(sm.call("get_active_character_id")), "palace", "mount_horse", "mount_pegasus")
	SoloRace.request_next_proving_grounds_as_solo_race()
	var pg: Node = (load(PG) as PackedScene).instantiate()
	root.add_child(pg)
	for i in 300:
		await physics_frame
	var r = pg.active_racer
	r.set_physics_process(false)
	var st = pg.spline_track
	var total: float = st.get_total_length_m()
	print("TOTAL %.1f mount %s top %.1f" % [total, r.mount_id, r.handling_profile.top_speed_mps])
	var modes := [["centre", 0.0, 0.0], ["right_lane", 2.6, 0.0], ["left_lane", -2.6, 0.0], ["right_edge", 3.9, 0.0], ["left_edge", -3.9, 0.0], ["weave", 0.0, 5.6]]
	for m in modes:
		await _drive(pg, r, st, total, m[0], m[1], m[2])
	print("STUCK total %d" % _stuck)
	quit(1 if _stuck > 0 else 0)

func _at(st, total: float, s: float, lat: float) -> Dictionary:
	var d := fposmod(s, total)
	var p: Vector3 = st.curve.sample_baked(d, true)
	var a: Vector3 = st.curve.sample_baked(fposmod(d + 1.0, total), true)
	var t := Vector3(a.x - p.x, 0, a.z - p.z).normalized()
	var right := t.cross(Vector3.UP)
	var q := p + right * lat
	return {"pos": q, "tan": t}

func _place(pg, r, st, total: float, s: float, lat: float) -> void:
	var a := _at(st, total, s, lat)
	var q: Vector3 = a.pos
	var space = r.get_world_3d().direct_space_state
	var ty: float = RoyalProvingGrounds.sample_terrain_height(q.x, q.z)
	var ray := PhysicsRayQueryParameters3D.create(Vector3(q.x, ty + 4.0, q.z), Vector3(q.x, ty - 4.0, q.z))
	ray.exclude = [r.get_rid()]
	var h: Dictionary = space.intersect_ray(ray)
	var y: float = h.position.y if not h.is_empty() else ty
	r.global_position = Vector3(q.x, y + 0.15, q.z)
	r.velocity = Vector3.ZERO
	var t: Vector3 = a.tan
	r.locomotion._heading_yaw = atan2(-t.x, -t.z)
	r.global_rotation.y = r.locomotion._heading_yaw

func _drive(pg, r, st, total: float, label: String, lat: float, weave: float) -> void:
	var s := 2.0
	r.locomotion.reset_state()
	_place(pg, r, st, total, s, lat)
	var hist: Array[float] = []
	var events := 0
	var cool := 0
	var frames := 0
	var slow_frames := 0
	while s < total - 2.0 and frames < 60 * 150 and events < 25:
		await physics_frame
		frames += 1
		var dt := 1.0 / 60.0
		var pr: Dictionary = st.project_world_point(r.global_position)
		var ns: float = float(pr.get("progress_01", 0.0)) * total
		if absf(ns - s) < 30.0:
			s = maxf(s, ns)
		var ahead := 9.0
		var off := lat + weave * sin((s + ahead) / 30.0 * TAU)
		var target: Vector3 = _at(st, total, s + ahead, off).pos
		var to: Vector3 = target - r.global_position
		r.locomotion._heading_yaw = atan2(-to.x, -to.z)
		r.locomotion.physics_step(dt, {"move": Vector2(0, -1)})
		var v: float = r.locomotion.get_forward_speed_mps()
		hist.append(v)
		if hist.size() > 16:
			hist.pop_front()
		cool -= 1
		if v < 4.0 and frames > 120:
			slow_frames += 1
		else:
			slow_frames = 0
		var drop: float = hist.max() - v
		if drop > 4.5 and cool <= 0 and frames > 90:
			events += 1
			cool = 60
			var info := ""
			for i in r.get_slide_collision_count():
				var c = r.get_slide_collision(i)
				var n: Vector3 = c.get_normal()
				if n.y < 0.75:
					var col = c.get_collider()
					var path: String = str(col.get_path()) if col != null else "?"
					path = path.replace("/root/RoyalProvingGrounds/", "")
					info += " [hit %s normal_y=%.2f height_above_feet=%.2f]" % [path, n.y, c.get_position().y - r.global_position.y]
			var p: Vector3 = r.global_position
			print("%s s=%.0f pos=(%.1f,%.2f,%.1f) speed %.1f->%.1f lat=%.1f floor=%s%s" % [label, s, p.x, p.y, p.z, hist.max(), v, float(pr.get("lateral_dist_m", -1)), r.is_on_floor(), info])
		if slow_frames > 60:
			var p2: Vector3 = r.global_position
			_stuck += 1
			print("%s STUCK s=%.0f pos=(%.1f,%.2f,%.1f)" % [label, s, p2.x, p2.y, p2.z])
			s += 5.0
			_place(pg, r, st, total, s, lat)
			slow_frames = 0
			hist.clear()
	print("%s done s=%.0f/%.0f events=%d time=%.1fs" % [label, s, total, events, frames / 60.0])
