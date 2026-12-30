extends SceneTree

const MOUNTS: Array[Dictionary] = [
	{"id": "mount_pony", "top_speed": 17.6, "fast_slide_lim": 0.35},
	{"id": "mount_horse", "top_speed": 19.6, "fast_slide_lim": 0.25},
	{"id": "mount_unicorn", "top_speed": 19.2, "fast_slide_lim": 0.25},
	{"id": "mount_kirin", "top_speed": 20.6, "fast_slide_lim": 0.25},
	{"id": "mount_lion", "top_speed": 21.0, "fast_slide_lim": 0.25},
]

func _initialize() -> void:
	call_deferred("_run")

func _measure_clip(mc: MountCharacter, skel: Skeleton3D, ap: AnimationPlayer, inv_mc: Transform3D, clip: String, fwd_sign: float, ref_speed: float) -> Dictionary:
	if not ap.has_animation(clip):
		return {}
	var anim: Animation = ap.get_animation(clip)
	var dur: float = maxf(0.01, anim.length)
	var n_s: int = 60
	var dt: float = dur / float(n_s)
	var pelv_i: int = skel.find_bone("Pelvis")
	var chest_i: int = skel.find_bone("Chest")
	var neck_i: int = skel.find_bone("Neck_01")
	var head_i: int = skel.find_bone("Head")
	var foot_names: PackedStringArray = PackedStringArray(["FrontFoot_L", "FrontFoot_R", "RearFoot_L", "RearFoot_R"])
	var f_idx: PackedInt32Array = PackedInt32Array()
	for fn in foot_names:
		var bi: int = skel.find_bone(fn)
		if bi >= 0: f_idx.append(bi)
	var pelv_ys: PackedFloat32Array = []
	var trunk_pitches: PackedFloat32Array = []
	var neck_pitches: PackedFloat32Array = []
	var foot_pts: Array = []
	for _j in range(f_idx.size()):
		foot_pts.append(PackedVector3Array())
	for k in range(n_s):
		ap.play(clip, 0.0)
		ap.seek((float(k) / float(n_s)) * dur, true)
		skel.force_update_all_bone_transforms()
		var sk_to_mc: Transform3D = inv_mc * skel.global_transform
		var p_pel: Vector3 = sk_to_mc * skel.get_bone_global_pose(pelv_i).origin
		var p_ch: Vector3 = sk_to_mc * skel.get_bone_global_pose(chest_i).origin
		pelv_ys.append(p_pel.y)
		var tv: Vector3 = p_ch - p_pel
		var t_horiz: float = maxf(0.05, absf(tv.z))
		trunk_pitches.append(rad_to_deg(atan2(tv.y, t_horiz)))
		if neck_i >= 0 and head_i >= 0:
			var p_nk: Vector3 = sk_to_mc * skel.get_bone_global_pose(neck_i).origin
			var p_hd: Vector3 = sk_to_mc * skel.get_bone_global_pose(head_i).origin
			var nv: Vector3 = p_hd - p_nk
			neck_pitches.append(rad_to_deg(atan2(nv.y, maxf(0.05, absf(nv.z)))))
		for j in range(f_idx.size()):
			var fp: Vector3 = sk_to_mc * skel.get_bone_global_pose(f_idx[j]).origin
			var arr_j: PackedVector3Array = foot_pts[j] as PackedVector3Array
			arr_j.append(fp)
			foot_pts[j] = arr_j
	var py_min: float = 999.0; var py_max: float = -999.0
	for v in pelv_ys: py_min = minf(py_min, v); py_max = maxf(py_max, v)
	var tp_min: float = 999.0; var tp_max: float = -999.0
	for v in trunk_pitches: tp_min = minf(tp_min, v); tp_max = maxf(tp_max, v)
	var np_min: float = 999.0; var np_max: float = -999.0
	for v in neck_pitches: np_min = minf(np_min, v); np_max = maxf(np_max, v)

	var total_planted_travel: float = 0.0
	var total_stance_frac: float = 0.0
	var total_v_back: float = 0.0
	var foot_y_max_drift: float = 0.0
	for j in range(f_idx.size()):
		var pts: PackedVector3Array = foot_pts[j] as PackedVector3Array
		var f_ymin: float = 999.0; var f_ymax: float = -999.0
		for p in pts: f_ymin = minf(f_ymin, p.y); f_ymax = maxf(f_ymax, p.y)
		foot_y_max_drift = maxf(foot_y_max_drift, f_ymax - f_ymin)
		var stance_cnt: int = 0
		var v_back_sum: float = 0.0
		var travel_back: float = 0.0
		for k in range(n_s):
			if pts[k].y <= f_ymin + 0.045:
				var p_prev: Vector3 = pts[(k - 1 + n_s) % n_s]
				var p_next: Vector3 = pts[(k + 1) % n_s]
				var v_back: float = -((p_next.z - p_prev.z) * fwd_sign) / (2.0 * dt)
				if v_back > 0.0:
					v_back_sum += v_back
					travel_back += v_back * dt
					stance_cnt += 1
		total_planted_travel += travel_back
		total_stance_frac += float(stance_cnt) / float(n_s)
		total_v_back += (v_back_sum / float(maxi(1, stance_cnt))) if stance_cnt > 0 else 0.0
	var nf: float = float(maxi(1, f_idx.size()))
	var avg_travel: float = total_planted_travel / nf
	var avg_stance_frac: float = total_stance_frac / nf
	var avg_v_back: float = total_v_back / nf
	var natural_stride_m: float = avg_travel / maxf(0.05, avg_stance_frac)
	var natural_speed_1x: float = avg_v_back
	# Current playback scale in mount_character.gd: 1.24x at trot (0.44), 1.32x at top speed
	var cur_scale: float = 1.32 if clip == "anim_move_fast" else 1.15
	var cur_foot_v: float = avg_v_back * cur_scale
	var cur_slide: float = absf(ref_speed - cur_foot_v) / maxf(0.1, ref_speed)
	return {
		"dur": dur,
		"freq_hz": 1.0 / dur,
		"pelvis_cm": (py_max - py_min) * 100.0,
		"trunk_deg": tp_max - tp_min,
		"neck_deg": np_max - np_min,
		"foot_y_mm": foot_y_max_drift * 1000.0,
		"travel_m": avg_travel,
		"stance_frac": avg_stance_frac,
		"v_back_1x": avg_v_back,
		"stride_m": natural_stride_m,
		"cur_foot_v": cur_foot_v,
		"cur_slide_pct": cur_slide * 100.0,
	}

func _run() -> void:
	await process_frame
	for m in MOUNTS:
		var id: String = m["id"]
		var top_spd: float = float(m["top_speed"])
		var trot_spd: float = top_spd * 0.35
		var md: MountData = ResourceLoader.load("res://data/mounts/%s.tres" % id) as MountData
		var mc: MountCharacter = (ResourceLoader.load("res://scenes/entities/mount_character.tscn") as PackedScene).instantiate() as MountCharacter
		get_root().add_child(mc)
		mc.load_mount(md)
		mc.set_frozen_for_turntable(true)
		var skel: Skeleton3D = mc._skeleton
		var ap: AnimationPlayer = mc._anim_player
		var inv_mc: Transform3D = mc.global_transform.affine_inverse()
		var sa: Node3D = mc._rig_root.find_child("SaddleAnchor", true, false) as Node3D
		var back_h: float = (inv_mc * sa.global_position).y if sa != null else 1.45
		var pelv_i: int = skel.find_bone("Pelvis")
		var head_i: int = skel.find_bone("Head")
		var p_pel0: Vector3 = inv_mc * (skel.global_transform * skel.get_bone_global_rest(pelv_i).origin)
		var p_hd0: Vector3 = inv_mc * (skel.global_transform * skel.get_bone_global_rest(head_i).origin)
		var fwd_sign: float = -1.0 if p_hd0.z < p_pel0.z else 1.0
		var scale_h: float = back_h / 1.45
		var d_idle: Dictionary = _measure_clip(mc, skel, ap, inv_mc, "anim_idle", fwd_sign, 0.0)
		var d_slow: Dictionary = _measure_clip(mc, skel, ap, inv_mc, "anim_move_slow", fwd_sign, trot_spd)
		var d_fast: Dictionary = _measure_clip(mc, skel, ap, inv_mc, "anim_move_fast", fwd_sign, top_spd)
		print("=== %s | back_h=%.3fm (scale=%.3f, target_hip=%.1f..%.1fcm) | top=%.1fm/s ===" % [
			id, back_h, scale_h, 15.0 * scale_h, 25.0 * scale_h, top_spd
		])
		print("  IDLE: dur=%.2fs | pelv_y=%.2fmm | foot_y=%.2fmm | trunk=%.1fdeg | neck=%.1fdeg" % [
			d_idle["dur"], d_idle["pelvis_cm"] * 10.0, d_idle["foot_y_mm"], d_idle["trunk_deg"], d_idle["neck_deg"]
		])
		print("  SLOW (trot @%.1fm/s): dur=%.2fs (%.2fHz) | hips=%.1fcm | trunk=%.1fdeg | neck=%.1fdeg | travel=%.2fm | stance=%.0f%% | v_1x=%.2fm/s | stride=%.2fm | cur_slide=%.1f%%" % [
			trot_spd, d_slow["dur"], d_slow["freq_hz"], d_slow["pelvis_cm"], d_slow["trunk_deg"], d_slow["neck_deg"],
			d_slow["travel_m"], d_slow["stance_frac"] * 100.0, d_slow["v_back_1x"], d_slow["stride_m"], d_slow["cur_slide_pct"]
		])
		print("  FAST (gallop @%.1fm/s): dur=%.2fs (%.2fHz) | hips=%.1fcm | trunk=%.1fdeg | neck=%.1fdeg | travel=%.2fm | stance=%.0f%% | v_1x=%.2fm/s | stride=%.2fm | cur_slide=%.1f%%" % [
			top_spd, d_fast["dur"], d_fast["freq_hz"], d_fast["pelvis_cm"], d_fast["trunk_deg"], d_fast["neck_deg"],
			d_fast["travel_m"], d_fast["stance_frac"] * 100.0, d_fast["v_back_1x"], d_fast["stride_m"], d_fast["cur_slide_pct"]
		])
		mc.queue_free()
	quit(0)
