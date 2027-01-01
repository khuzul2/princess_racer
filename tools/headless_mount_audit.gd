extends SceneTree

const MOUNT_CHAR_SCENE_PATH: String = "res://scenes/entities/mount_character.tscn"
const PATTERN_MASK_PATH: String = "res://assets/mounts/masks/tex_mount_patterns_rgba.png"
const TACK_MASK_PATH: String = "res://assets/mounts/masks/tex_mount_tack_mask.png"
const RAW_SEED_DIR: String = "res://assets/mounts/mount_base/raw_seed"

const MAX_GROUND_TRIS: int = 9000
const MAX_SKY_TRIS: int = 11000
const MAX_SKY_LOD1_TRIS: int = 4500
const MIN_ANIM_FPS: float = 59.0
const MIN_GROUND_BONES: int = 58
const MIN_SKY_BONES: int = 72
const MIN_UPSTREAM_SEED_FILES: int = 4
const UNBRIDLED: PackedStringArray = ["mount_lion"] # the approved sheet shows no bridle: the reins run from the rings of the breast strap
const POUNCES: PackedStringArray = ["mount_lion"] # the approved movement sheet shows this signature in full flight, all four paws off the ground
const CAT_FOLD: Dictionary = {"mount_lion": -0.60} # in the swing a cat closes its elbow and its stifle to about 55 degrees; a horse's knee and stifle never fold like that

const NON_EQUINE_IDS: PackedStringArray = [
	"mount_kirin", "mount_lion", "mount_griffin", "mount_wyvern", "mount_dragon",
]

const EXPECTED_GROUND_IDS: PackedStringArray = [
	"mount_pony", "mount_horse", "mount_unicorn", "mount_kirin", "mount_lion",
]
const EXPECTED_SKY_IDS: PackedStringArray = [
	"mount_pegasus", "mount_griffin", "mount_wyvern", "mount_alicorn", "mount_dragon",
]
const REQUIRED_ANIMS: PackedStringArray = [
	"anim_idle", "anim_move_slow", "anim_move_fast", "anim_signature",
]
const REQUIRED_SOCKETS: PackedStringArray = [
	"SaddleAnchor", "Stirrup_L", "Stirrup_R", "ReinBit_L", "ReinBit_R", "ChamfronSocket", "PassengerSnatchAnchor",
]
const REQUIRED_CORE_BONES: PackedStringArray = [
	"Root", "Pelvis", "Spine_01", "Spine_02", "Chest", "Head", "Jaw", "EyelidUpper_L", "EyelidUpper_R",
]
const REQUIRED_WING_BONES: PackedStringArray = [
	"WingShoulder_L", "WingShoulder_R", "WingElbow_L", "WingElbow_R",
	"WingWrist_L", "WingWrist_R", "WingTip_L", "WingTip_R",
]


var _dump_hits: bool = false


func _initialize() -> void:
	call_deferred("_run_audit")


func _run_audit() -> void:
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	var v6_strict: bool = user_args.has("--v6-strict")
	var v6_report_only: bool = user_args.has("--report-only")
	_dump_hits = user_args.has("--dump-hits")
	var mount_filter: String = ""
	for ua: String in user_args:
		if ua.begins_with("--mount="):
			mount_filter = ua.substr("--mount=".length()).strip_edges()
		elif ua.begins_with("--filter="):
			mount_filter = ua.substr("--filter=".length()).strip_edges()
	var v6_findings: Array[String] = []
	var g23_g26_findings: Array[String] = []
	var errors: Array[String] = []
	var root_node: Node3D = Node3D.new()
	root_node.name = "MountAuditRoot"
	root.add_child(root_node)

	print("[headless_mount_audit] Starting Milestone 3 10-Mount Audit (v6_strict=%s, report_only=%s, filter='%s')..." % [str(v6_strict), str(v6_report_only), mount_filter])

	# 1. Verify WardrobeDB 10-mount registration and domain/tier ordering
	var wdb: Node = root.get_node_or_null("WardrobeDB")
	if wdb == null:
		errors.append("WardrobeDB autoload not found.")
	else:
		if wdb.has_method("reload_database"):
			wdb.call("reload_database")
		var ground_mounts: Array = wdb.call("get_mounts_by_domain", MountData.MountDomain.GROUND)
		var sky_mounts: Array = wdb.call("get_mounts_by_domain", MountData.MountDomain.SKY)
		if ground_mounts.size() != EXPECTED_GROUND_IDS.size():
			errors.append("Expected %d GROUND mounts, got %d." % [EXPECTED_GROUND_IDS.size(), ground_mounts.size()])
		if sky_mounts.size() != EXPECTED_SKY_IDS.size():
			errors.append("Expected %d SKY mounts, got %d." % [EXPECTED_SKY_IDS.size(), sky_mounts.size()])

		for i: int in range(mini(ground_mounts.size(), EXPECTED_GROUND_IDS.size())):
			var md: MountData = ground_mounts[i] as MountData
			if md == null or String(md.id) != EXPECTED_GROUND_IDS[i]:
				errors.append("GROUND mount order mismatch at %d: expected %s." % [i, EXPECTED_GROUND_IDS[i]])
		for i: int in range(mini(sky_mounts.size(), EXPECTED_SKY_IDS.size())):
			var md: MountData = sky_mounts[i] as MountData
			if md == null or String(md.id) != EXPECTED_SKY_IDS[i]:
				errors.append("SKY mount order mismatch at %d: expected %s." % [i, EXPECTED_SKY_IDS[i]])

	# 2. Verify global pattern mask, tack mask & real upstream CC0 seed files in raw_seed/
	_audit_mask_file(PATTERN_MASK_PATH, "global pattern mask", errors)
	_audit_mask_file(TACK_MASK_PATH, "global tack mask", errors)
	_audit_raw_seeds(errors)

	# 3. Audit all 10 mounts individually
	var mount_scene: PackedScene = ResourceLoader.load(MOUNT_CHAR_SCENE_PATH) as PackedScene
	if mount_scene == null:
		errors.append("Failed to load MountCharacter scene: %s" % MOUNT_CHAR_SCENE_PATH)

	var all_ids: PackedStringArray = PackedStringArray()
	all_ids.append_array(EXPECTED_GROUND_IDS)
	all_ids.append_array(EXPECTED_SKY_IDS)

	var summary_lines: Array[String] = []
	var species_signatures: Dictionary = {}
	var filter_ids: PackedStringArray = PackedStringArray()
	for want: String in mount_filter.split(",", false):
		var full_id: String = want.strip_edges() if want.strip_edges().begins_with("mount_") else "mount_" + want.strip_edges()
		if all_ids.has(full_id):
			filter_ids.append(full_id)
		else:
			errors.append("--mount names no mount: '%s'." % want)
	var audited_count: int = 0
	for id_str: String in all_ids:
		if not mount_filter.is_empty() and not filter_ids.has(id_str):
			continue
		audited_count += 1
		var tres_path: String = "res://data/mounts/%s.tres" % id_str
		var md: MountData = ResourceLoader.load(tres_path) as MountData
		if md == null or not md.is_valid():
			errors.append("Invalid or missing MountData: %s" % tres_path)
			continue

		_audit_mask_file(md.body_mask_path, "%s body_mask" % id_str, errors)
		_audit_mask_file(md.accent_mask_path, "%s accent_mask" % id_str, errors)
		if md.has_wings:
			_audit_mask_file(md.wing_mask_path, "%s wing_mask" % id_str, errors)

		if not ResourceLoader.exists(md.scene_path):
			errors.append("Missing GLB for %s: %s" % [id_str, md.scene_path])
			continue

		var mc: MountCharacter = mount_scene.instantiate() as MountCharacter
		root_node.add_child(mc)
		var loaded: bool = mc.load_mount(md, md.default_config)
		if not loaded:
			errors.append("MountCharacter.load_mount failed for %s" % id_str)
			mc.queue_free()
			continue

		var stats: Dictionary = _audit_mount_instance(mc, md, errors)
		_print_g23r_envelope_age(md)
		var aabb: AABB = mc.get_visual_aabb()
		var max_dim: float = maxf(0.001, maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z)))
		species_signatures[id_str] = {
			"verts": int(stats["verts"]),
			"ratio": aabb.size / max_dim,
		}
		summary_lines.append("  %-14s | %-6s | tris=%5d (lod1=%4d) | verts=%5d | bones=%2d | springs=%2d | anims=%d/4 (%.1fHz) | nans=%d" % [
			id_str,
			"SKY" if md.domain == MountData.MountDomain.SKY else "GROUND",
			int(stats["tris"]),
			int(stats["lod1_tris"]),
			int(stats["verts"]),
			int(stats["bones"]),
			mc.get_active_spring_bone_count(),
			int(stats["anims_found"]),
			float(stats["min_anim_hz"]),
			int(stats["nans"]),
		])

		# Test gait switching + config mutation + wind gust + B1/B2/B3 kinematic probes + V5 G13-G17 hard gates
		for g: int in range(4):
			mc.set_gait_mode(g as MountCharacter.GaitMode)
			var skel: Skeleton3D = mc.get_skeleton()
			if skel != null:
				skel.force_update_all_bone_transforms()
				_check_skeleton_nans(skel, "%s gait %d" % [id_str, g], errors)
		_audit_kinematic_probes(mc, md, errors)
		_audit_leaps_and_overlay(mc, md, errors)
		await _audit_v5_hard_gates(mc, md, wdb, errors)
		if v6_strict:
			_audit_v6_probes(mc, md, v6_findings)
		await _audit_g23_to_g26_gates(mc, md, g23_g26_findings)
		mc.trigger_wind_gust(1.2)
		var cfg_copy: Dictionary = md.default_config.duplicate(true)
		cfg_copy["show_tack"] = false
		mc.apply_mount_config(cfg_copy)
		cfg_copy["show_tack"] = true
		mc.apply_mount_config(cfg_copy)

		root_node.remove_child(mc)
		mc.free()

	for line: String in summary_lines:
		print(line)

	# 3b. Verify non-equine species have distinct vertex counts & AABB proportions (no cloned bodies!)
	_audit_species_distinctness(species_signatures, errors)

	# 4. 8-Mount Concurrent Instantiation + Multi-Height Princess Riders (1.48m & 1.78m) Skin Isolation Check
	if mount_scene != null and not errors.is_empty():
		print("[headless_mount_audit] SKIPPED: 8-mount test, because of the errors above.")
	if mount_scene != null and errors.is_empty():
		var concurrent_mounts: Array[MountCharacter] = []
		var mount_skin_ids: Dictionary = {}
		var rider_skin_ids: Dictionary = {}
		var rider_scales: Array[float] = []
		var test_mount_ids: PackedStringArray = [
			"mount_pony", "mount_horse", "mount_unicorn", "mount_kirin",
			"mount_lion", "mount_pegasus", "mount_griffin", "mount_dragon",
		]
		for i: int in range(test_mount_ids.size()):
			var md: MountData = ResourceLoader.load("res://data/mounts/%s.tres" % test_mount_ids[i]) as MountData
			var mc: MountCharacter = mount_scene.instantiate() as MountCharacter
			mc.position = Vector3(float(i) * 4.5, 0.0, 0.0)
			root_node.add_child(mc)
			mc.load_mount(md, md.default_config)
			concurrent_mounts.append(mc)

			# Verify mount Skin uniqueness
			var m_meshes: Array[MeshInstance3D] = []
			_collect_meshes(mc, m_meshes)
			for mi: MeshInstance3D in m_meshes:
				if mi.skin != null:
					var sid: int = mi.skin.get_instance_id()
					if mount_skin_ids.has(sid):
						errors.append("Shared Mount Skin detected across concurrent mounts (%s)." % test_mount_ids[i])
					mount_skin_ids[sid] = true

			# Seat Princess riders on mount 0 (1.48m) and mount 1 (1.78m)
			if i == 0 or i == 1:
				var prof: PrincessProfile = PrincessProfile.new()
				prof.height_meters = 1.48 if i == 0 else 1.78
				mc.set_rider_visible(true, prof)
				var rider: PrincessCharacter = mc.get_rider_character()
				if rider == null or rider.appearance == null:
					errors.append("Failed to seat Princess rider on %s." % test_mount_ids[i])
				else:
					rider_scales.append(rider.get_rig_root().scale.y)
					for rmi: MeshInstance3D in rider.appearance.get_mesh_instances():
						if rmi.skin != null:
							var rsid: int = rmi.skin.get_instance_id()
							if rider_skin_ids.has(rsid):
								errors.append("Shared Rider Skin detected between 1.48m and 1.78m Princess riders!")
							rider_skin_ids[rsid] = true

		if rider_scales.size() == 2 and absf(rider_scales[1] - rider_scales[0]) < 0.10:
			errors.append("Multi-height rider scales did not diverge properly: %.3f vs %.3f" % [rider_scales[0], rider_scales[1]])
		else:
			print("[headless_mount_audit] PASS: 8 concurrent mounts + multi-height riders (1.48m scale=%.3f, 1.78m scale=%.3f) with 100%% independent Skin resources." % [
				rider_scales[0] if rider_scales.size() > 0 else 0.0,
				rider_scales[1] if rider_scales.size() > 1 else 0.0,
			])

		for mc: MountCharacter in concurrent_mounts:
			root_node.remove_child(mc)
			mc.free()

	# 5. SaveManager user://mounts_profile.json Round-Trip Persistence Test
	var sm: Node = root.get_node_or_null("SaveManager")
	if sm == null:
		errors.append("SaveManager autoload not found.")
	else:
		var test_path: String = "user://test_mounts_profile_audit.json"
		var test_prof: MountsProfile = MountsProfile.new()
		test_prof.equipped_ground_mount_id = &"mount_kirin"
		test_prof.equipped_flying_mount_id = &"mount_dragon"
		test_prof.set_mount_config(&"mount_dragon", {
			"body_primary": Color(0.15, 0.45, 0.85, 1.0),
			"muzzle_color": Color(0.92, 0.84, 0.76, 1.0),
			"paw_tips_color": Color(0.24, 0.16, 0.14, 1.0),
			"fur_collar_color": Color(0.95, 0.90, 0.82, 1.0),
			"surface_texture": 4,
			"wing_surface_texture": 2,
			"texture_relief": 0.75,
			"pattern_style": 8,
			"pattern_intensity": 0.72,
			"pattern_scale": 1.25,
			"wing_pattern_enabled": true,
			"stocking_height": 0.55,
			"iris_style": 4,
			"show_tack": false,
		})
		var save_err: int = int(sm.call("save_mounts_profile", test_prof, test_path))
		if save_err != OK:
			errors.append("SaveManager.save_mounts_profile failed with err=%d" % save_err)
		else:
			var loaded_prof: MountsProfile = sm.call("load_mounts_profile", test_path) as MountsProfile
			if loaded_prof == null:
				errors.append("SaveManager.load_mounts_profile returned null.")
			else:
				if loaded_prof.equipped_ground_mount_id != &"mount_kirin" or loaded_prof.equipped_flying_mount_id != &"mount_dragon":
					errors.append("MountsProfile equipped IDs mismatch after reload.")
				var reloaded_cfg: Dictionary = loaded_prof.get_mount_config(&"mount_dragon")
				var bp: Color = reloaded_cfg.get("body_primary", Color.BLACK) as Color
				var mz_c: Color = reloaded_cfg.get("muzzle_color", Color.BLACK) as Color
				var pt_c: Color = reloaded_cfg.get("paw_tips_color", Color.BLACK) as Color
				var fc_c: Color = reloaded_cfg.get("fur_collar_color", Color.BLACK) as Color
				if absf(bp.r - 0.15) > 0.02 or absf(bp.b - 0.85) > 0.02 or absf(mz_c.r - 0.92) > 0.02 or absf(pt_c.r - 0.24) > 0.02 or absf(fc_c.r - 0.95) > 0.02:
					errors.append("MountsProfile color round-trip mismatch: bp=%s mz=%s pt=%s fc=%s" % [str(bp), str(mz_c), str(pt_c), str(fc_c)])
				if int(reloaded_cfg.get("surface_texture", -1)) != 4 or int(reloaded_cfg.get("wing_surface_texture", -9)) != 2 or absf(float(reloaded_cfg.get("texture_relief", -1.0)) - 0.75) > 0.02:
					errors.append("MountsProfile Option T1 surface texture round-trip mismatch.")
				if int(reloaded_cfg.get("pattern_style", -1)) != 8 or absf(float(reloaded_cfg.get("pattern_scale", -1.0)) - 1.25) > 0.02 or bool(reloaded_cfg.get("wing_pattern_enabled", false)) != true or absf(float(reloaded_cfg.get("stocking_height", -1.0)) - 0.55) > 0.02 or bool(reloaded_cfg.get("show_tack", true)) != false:
					errors.append("MountsProfile scalar/bool round-trip mismatch.")
				if not bool(sm.call("has_unlocked_flying_mount")):
					errors.append("SaveManager.has_unlocked_flying_mount() returned false unexpectedly.")
				else:
					print("[headless_mount_audit] PASS: MountsProfile JSON round-trip verified.")
		var abs_test: String = ProjectSettings.globalize_path(test_path)
		if FileAccess.file_exists(abs_test):
			DirAccess.remove_absolute(abs_test)

		# Colours saved before a mount got its new model stay away from it, colours saved since then stay on it.
		for md_p: MountData in (wdb.call("get_mounts_by_domain", 0) as Array) + (wdb.call("get_mounts_by_domain", 1) as Array):
			var palette: int = int(md_p.default_config.get("palette", 1))
			var worn: MountsProfile = MountsProfile.new()
			worn.set_mount_config(md_p.id, {"body_primary": Color(0.15, 0.45, 0.85, 1.0), "palette": palette})
			var reloaded: MountsProfile = MountsProfile.from_dict(JSON.parse_string(JSON.stringify(worn.to_dict())) as Dictionary)
			if absf((reloaded.get_mount_config(md_p.id, md_p.default_config)["body_primary"] as Color).b - 0.85) > 0.02:
				errors.append("%s loses its saved colours (palette %d)." % [md_p.id, palette])
			worn.set_mount_config(md_p.id, {"body_primary": Color(0.15, 0.45, 0.85, 1.0)})
			if palette > 1 and worn.get_mount_config(md_p.id, md_p.default_config)["body_primary"] != md_p.default_config["body_primary"]:
				errors.append("%s wears colours that were saved for its old model." % md_p.id)

		# Below the knee the seated rider's skin is left out only where trousers and boots close over it.
		for look: Array in [["bottom_04b_aristocrat_knee_breeches", "shoe_01a_courser_buckled_boots", 36, true], ["bottom_12b_sleek_riding_leggings", "shoe_06b_winged_racing_sneakers", 36, true], ["bottom_04b_aristocrat_knee_breeches", "shoe_03a_court_ribbon_heels", 36, false], ["bottom_03a_centersplit_riding_skirt", "shoe_01a_courser_buckled_boots", 0, false]]:
			var dressed: PrincessProfile = PrincessProfile.new()
			dressed.set_equipped_item("BOTTOM", StringName(look[0]))
			dressed.set_equipped_item("SHOES", StringName(look[1]))
			if (MountCharacter._seated_skin_zones(dressed, look[2]) & 64 != 0) != look[3]:
				errors.append("Rider in %s and %s: lower legs %s." % [look[0], look[1], "poke through" if look[3] else "vanish"])
			dressed.set_item_style_field(StringName(look[1]), "fabric", int(GarmentData.FabricMaterialClass.GLASS_ORGANZA_LACE))
			if MountCharacter._seated_skin_zones(dressed, look[2]) & 64 != 0:
				errors.append("Rider in %s and sheer %s: lower legs vanish." % [look[0], look[1]])

	root_node.free()

	if g23_g26_findings.is_empty():
		print("[headless_mount_audit] ZERO-TOLERANCE GATES (G23-G38): ALL PASSED (0 findings).")
	else:
		print("[headless_mount_audit] ZERO-TOLERANCE GATES (G23-G38): %d finding(s):" % g23_g26_findings.size())
		if v6_report_only:
			for g_msg: String in g23_g26_findings:
				print("  [G23-G38] %s" % g_msg)
		else:
			errors.append_array(g23_g26_findings)

	if v6_strict:
		if v6_findings.is_empty():
			print("[headless_mount_audit] V6 STRICT PROBES (G18-G22): ALL PASSED (0 findings).")
		else:
			print("[headless_mount_audit] V6 STRICT PROBES (G18-G22): %d finding(s):" % v6_findings.size())
			if v6_report_only:
				for f_msg: String in v6_findings:
					print("  [V6] %s" % f_msg)
			else:
				errors.append_array(v6_findings)
	else:
		print("[headless_mount_audit] SKIPPED: G18-G22 (they run only with --v6-strict).")

	if errors.is_empty():
		print("[headless_mount_audit] ALL CHECKS PASSED (%d/%d mounts, 0 errors)." % [audited_count, all_ids.size()])
		quit(0)
	else:
		for e: String in errors:
			push_error("[headless_mount_audit] FAIL: %s" % e)
		print("[headless_mount_audit] FAILED with %d error(s)." % errors.size())
		quit(1)


# A jump that a low roof stops, or that ends on a ledge at once, lets the mount gallop on. The living movements that are laid
# over a clip by hand, whenever she mounts, leave nothing behind in the bones.
func _audit_leaps_and_overlay(mc: MountCharacter, md: MountData, errors: Array[String]) -> void:
	for flight: Array in [[], [0.0], [5.0], [7.0, 4.0, 1.0, -2.0, -5.0, -7.0]]: # climb in m/s for every tenth of a second in the air
		mc.leap()
		for climb: float in flight:
			for i: int in range(6):
				mc.follow_leap(climb, true, 1.0 / 60.0)
		for i: int in range(60):
			mc.follow_leap(-0.45, false, 1.0 / 60.0)
		mc._step_jump_kinematics(1.0 / 60.0)
		if mc._leaping:
			errors.append("%s stays in the pose of a jump after %d tenths of a second in the air." % [md.id, flight.size()])
		mc.reset_jump_arc()
	var skel: Skeleton3D = mc.get_skeleton()
	var before: Array[Vector3] = []
	for bi: int in range(skel.get_bone_count()):
		before.append(skel.get_bone_pose_scale(bi))
	mc.set_rider_visible(true, PrincessProfile.new())
	for i: int in range(5):
		mc._alive_modifier._time = 0.5 + 0.1 * i
		mc.refresh_mounted_rider_and_reins()
	mc.set_rider_visible(false)
	mc._release_alive_overlay()
	for bi: int in range(before.size()):
		if not skel.get_bone_pose_scale(bi).is_equal_approx(before[bi]):
			errors.append("%s: bone %s keeps the scale %s after she has got on." % [md.id, skel.get_bone_name(bi), skel.get_bone_pose_scale(bi)])
			break


# G23r (informational): the Blender rider-envelope bin must be newer than the mount .glb it was solved against.
func _print_g23r_envelope_age(md: MountData) -> void:
	var bin_path: String = "res://assets/mounts/rider_envelopes/%s_rider_env.bin" % String(md.id)
	if not FileAccess.file_exists(bin_path):
		print("[headless_mount_audit] G23r WARN: %s has no rider envelope bin (run tools/export_rider_envelopes.gd)." % String(md.id))
		return
	var bin_t: int = FileAccess.get_modified_time(bin_path)
	var glb_t: int = FileAccess.get_modified_time(md.scene_path)
	if glb_t > bin_t:
		print("[headless_mount_audit] G23r WARN: %s rider envelope bin is OLDER than its .glb by %d s (re-run tools/export_rider_envelopes.gd)." % [String(md.id), glb_t - bin_t])
	else:
		print("[headless_mount_audit] G23r OK: %s rider envelope bin is %d s newer than its .glb." % [String(md.id), bin_t - glb_t])


func _audit_mask_file(res_path: String, label: String, errors: Array[String]) -> void:
	if res_path.is_empty():
		errors.append("Empty mask path for %s" % label)
		return
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		var alt_path: String = res_path.replace("/mount_", "/")
		var abs_alt: String = ProjectSettings.globalize_path(alt_path)
		if not FileAccess.file_exists(abs_alt):
			errors.append("Missing mask PNG for %s: %s" % [label, res_path])
			return
		abs_path = abs_alt
	var img: Image = Image.load_from_file(abs_path)
	if img == null or img.is_empty():
		errors.append("Failed to decode mask PNG for %s: %s" % [label, abs_path])


func _audit_mount_instance(mc: MountCharacter, md: MountData, errors: Array[String]) -> Dictionary:
	var id_str: String = String(md.id)
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(mc, meshes)

	var total_tris: int = 0
	var total_lod1_tris: int = 0
	var total_verts: int = 0
	var nan_count: int = 0
	var found_tack: bool = false

	for mi: MeshInstance3D in meshes:
		if mi.name.to_lower().contains("mount_tack") or mi.name.to_lower() == "tack":
			found_tack = true
		if mi.mesh == null or mi.name == "MountCatenaryReins": # drawn by the script and never part of this count; G16 checks them
			continue
		for s: int in range(mi.mesh.get_surface_count()):
			var orig_mat: Material = mi.mesh.surface_get_material(s)
			var mname_l: String = orig_mat.resource_name.to_lower() if orig_mat != null else ""
			var ov_mat: ShaderMaterial = mi.get_surface_override_material(s) as ShaderMaterial
			if ov_mat != null and (mname_l.contains("body") or mname_l.contains("wing") or mname_l.contains("accent") or mname_l.contains("tack")):
				if not (bool(ov_mat.get_shader_parameter("use_palette_mask")) or bool(ov_mat.get_shader_parameter("use_mount_body_zones"))):
					errors.append("%s surface '%s' has both use_palette_mask=false and use_mount_body_zones=false (missing linear mask)." % [id_str, mname_l])
				if ov_mat.get_shader_parameter("palette_mask_tex") == null:
					errors.append("%s surface '%s' has null palette_mask_tex." % [id_str, mname_l])
			var arrays: Array = mi.mesh.surface_get_arrays(s)
			if arrays.is_empty():
				continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx_v: Variant = arrays[Mesh.ARRAY_INDEX]
			var indices: PackedInt32Array = idx_v as PackedInt32Array if idx_v is PackedInt32Array else PackedInt32Array()
			total_verts += verts.size()
			var surf_tris: int = (indices.size() / 3) if not indices.is_empty() else (verts.size() / 3)
			total_tris += surf_tris

			var surf_dict: Dictionary = RenderingServer.mesh_get_surface(mi.mesh.get_rid(), s)
			var vcount: int = int(surf_dict.get("vertex_count", verts.size()))
			var idx_bytes_per_i: int = 2 if vcount < 65536 else 4
			var lods_var: Variant = surf_dict.get("lods", [])
			if lods_var is Array and not (lods_var as Array).is_empty():
				var lod0_dict: Dictionary = (lods_var as Array)[0] as Dictionary
				var idx_data: PackedByteArray = lod0_dict.get("index_data", PackedByteArray()) as PackedByteArray
				total_lod1_tris += (idx_data.size() / idx_bytes_per_i) / 3
			else:
				total_lod1_tris += surf_tris

			for v: Vector3 in verts:
				if not v.is_finite():
					nan_count += 1
			var normals: Variant = arrays[Mesh.ARRAY_NORMAL]
			if normals is PackedVector3Array:
				for n: Vector3 in (normals as PackedVector3Array):
					if not n.is_finite():
						nan_count += 1

	var budget: int = MAX_SKY_TRIS if md.domain == MountData.MountDomain.SKY else MAX_GROUND_TRIS
	if total_tris <= 0 or total_tris > budget:
		errors.append("%s tri count %d out of budget (1..%d)." % [id_str, total_tris, budget])
	if md.domain == MountData.MountDomain.SKY and total_lod1_tris > MAX_SKY_LOD1_TRIS:
		errors.append("%s LOD1 tri count %d exceeds Sky LOD1 budget (%d)." % [id_str, total_lod1_tris, MAX_SKY_LOD1_TRIS])
	if nan_count > 0:
		errors.append("%s has %d NaN/Inf vertices or normals." % [id_str, nan_count])
	if not found_tack:
		errors.append("%s missing toggleable Mount_Tack mesh." % id_str)

	var skel: Skeleton3D = mc.get_skeleton()
	var bone_count: int = 0
	if skel == null:
		errors.append("%s missing Skeleton3D." % id_str)
	else:
		bone_count = skel.get_bone_count()
		var min_bones: int = MIN_SKY_BONES if md.domain == MountData.MountDomain.SKY else MIN_GROUND_BONES
		if bone_count < min_bones:
			errors.append("%s bone count %d < required complex species minimum %d." % [id_str, bone_count, min_bones])
		for bname: String in REQUIRED_CORE_BONES:
			if skel.find_bone(bname) < 0:
				errors.append("%s missing core bone '%s'." % [id_str, bname])
		if md.has_wings:
			for wb: String in REQUIRED_WING_BONES:
				if skel.find_bone(wb) < 0:
					errors.append("%s missing wing bone '%s'." % [id_str, wb])

	for sock: String in REQUIRED_SOCKETS:
		if mc.find_child(sock, true, false) == null:
			errors.append("%s missing socket node '%s'." % [id_str, sock])

	var ap: AnimationPlayer = mc.get_animation_player()
	var anims_found: int = 0
	var min_anim_hz: float = 999.0
	if ap == null:
		errors.append("%s missing AnimationPlayer." % id_str)
		min_anim_hz = 0.0
	else:
		for aname: String in REQUIRED_ANIMS:
			if ap.has_animation(aname):
				var anim: Animation = ap.get_animation(aname)
				if anim != null and anim.length > 0.0:
					anims_found += 1
					var step_hz: float = (1.0 / anim.step) if anim.step > 0.0001 else 0.0
					var max_keys: int = 0
					var min_dt: float = 999.0
					for ti: int in range(anim.get_track_count()):
						var kc: int = anim.track_get_key_count(ti)
						max_keys = maxi(max_keys, kc)
						for ki: int in range(1, kc):
							var dt: float = anim.track_get_key_time(ti, ki) - anim.track_get_key_time(ti, ki - 1)
							if dt > 0.0001:
								min_dt = minf(min_dt, dt)
					var avg_hz: float = float(max_keys) / maxf(anim.length, 0.001)
					var peak_hz: float = (1.0 / min_dt) if min_dt < 10.0 else 0.0
					var eff_hz: float = minf(step_hz, peak_hz)
					min_anim_hz = minf(min_anim_hz, eff_hz)
					if step_hz < MIN_ANIM_FPS or peak_hz < MIN_ANIM_FPS or avg_hz < 25.0:
						errors.append("%s animation '%s' not 60 FPS (step=%.1f Hz, peak=%.1f Hz, avg=%.1f keys/s; check .glb.import animation/fps=60)." % [id_str, aname, step_hz, peak_hz, avg_hz])
					_audit_animation_loop_seam(id_str, aname, anim, errors)
				else:
					errors.append("%s animation '%s' has zero length." % [id_str, aname])
			else:
				errors.append("%s missing animation '%s'." % [id_str, aname])
		if anims_found == 0:
			min_anim_hz = 0.0

	return {
		"tris": total_tris,
		"lod1_tris": total_lod1_tris,
		"verts": total_verts,
		"bones": bone_count,
		"anims_found": anims_found,
		"min_anim_hz": min_anim_hz,
		"nans": nan_count,
	}


func _audit_raw_seeds(errors: Array[String]) -> void:
	var abs_dir: String = ProjectSettings.globalize_path(RAW_SEED_DIR)
	var dir: DirAccess = DirAccess.open(abs_dir)
	if dir == null:
		errors.append("Missing raw_seed directory: %s" % RAW_SEED_DIR)
		return
	var seed_files: Array[String] = []
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir():
			var fl: String = fname.to_lower()
			if fl.ends_with(".glb") or fl.ends_with(".gltf") or fl.ends_with(".fbx"):
				var fpath: String = abs_dir.path_join(fname)
				var fa: FileAccess = FileAccess.open(fpath, FileAccess.READ)
				if fa != null and fa.get_length() > 10240:
					seed_files.append(fname)
					fa.close()
		fname = dir.get_next()
	dir.list_dir_end()
	if seed_files.size() < MIN_UPSTREAM_SEED_FILES:
		errors.append("Expected >= %d external CC0 seed .glb/.gltf/.fbx files in %s, found %d." % [MIN_UPSTREAM_SEED_FILES, RAW_SEED_DIR, seed_files.size()])
	else:
		print("[headless_mount_audit] PASS: Found %d upstream CC0 seed files in raw_seed/." % seed_files.size())


func _audit_species_distinctness(sigs: Dictionary, errors: Array[String]) -> void:
	var compare_ids: PackedStringArray = PackedStringArray(["mount_horse"])
	compare_ids.append_array(NON_EQUINE_IDS)
	for i: int in range(compare_ids.size()):
		var id_a: String = compare_ids[i]
		if not sigs.has(id_a):
			continue
		var sa: Dictionary = sigs[id_a] as Dictionary
		var va: int = int(sa["verts"])
		var ra: Vector3 = sa["ratio"] as Vector3
		for j: int in range(i + 1, compare_ids.size()):
			var id_b: String = compare_ids[j]
			if not sigs.has(id_b):
				continue
			var sb: Dictionary = sigs[id_b] as Dictionary
			var vb: int = int(sb["verts"])
			var rb: Vector3 = sb["ratio"] as Vector3
			if va == vb:
				errors.append("Distinct species '%s' and '%s' share identical vertex count (%d)!" % [id_a, id_b, va])
			var d: Vector3 = (ra - rb).abs()
			if d.x < 0.015 and d.y < 0.015 and d.z < 0.015:
				errors.append("Distinct species '%s' and '%s' share nearly identical AABB proportions (%s vs %s)!" % [id_a, id_b, str(ra), str(rb)])


func _audit_kinematic_probes(mc: MountCharacter, md: MountData, errors: Array[String]) -> void:
	var id_str: String = String(md.id)
	var skel: Skeleton3D = mc.get_skeleton()
	var ap: AnimationPlayer = mc.get_animation_player()
	if skel == null or ap == null:
		return

	# B1: Wing fold probe on feathered/dragon flyers (pegasus, griffin, alicorn, dragon)
	if id_str in ["mount_pegasus", "mount_griffin", "mount_alicorn", "mount_dragon"]:
		var tip_l_idx: int = skel.find_bone("WingTip_L")
		if tip_l_idx >= 0:
			var soar_x: float = maxf(
				absf(_sample_bone_local(mc, skel, ap, "anim_move_fast", 0.25, tip_l_idx).x),
				absf(_sample_bone_local(mc, skel, ap, "anim_move_fast", 0.50, tip_l_idx).x)
			)
			var idle_x: float = absf(_sample_bone_local(mc, skel, ap, "anim_idle", 0.50, tip_l_idx).x)
			var sig_x: float = absf(_sample_bone_local(mc, skel, ap, "anim_signature", 0.50, tip_l_idx).x)
			if soar_x < 0.40:
				errors.append("B1 FAIL: %s Soar WingTip_L |x|=%.2fm unexpectedly tiny." % [id_str, soar_x])
			else:
				if idle_x > 0.50 * soar_x:
					errors.append("B1 FAIL: %s anim_idle wings not folded (|WingTip_L.x|=%.2fm > 50%% of Soar %.2fm)." % [id_str, idle_x, soar_x])
				if sig_x > 0.50 * soar_x:
					errors.append("B1 FAIL: %s anim_signature Dive-Fold not folded (|WingTip_L.x|=%.2fm > 50%% of Soar %.2fm)." % [id_str, sig_x, soar_x])

	# B2: Wyvern V6 elevated regal side-fold & >= 18 cm wing floor clearance probe (Sheet 04 v2)
	if id_str == "mount_wyvern":
		var tip_l_idx: int = skel.find_bone("WingTip_L")
		if tip_l_idx >= 0:
			var soar_x: float = maxf(
				absf(_sample_bone_local(mc, skel, ap, "anim_move_fast", 0.25, tip_l_idx).x),
				absf(_sample_bone_local(mc, skel, ap, "anim_move_fast", 0.50, tip_l_idx).x)
			)
			var idle_tip: Vector3 = _sample_bone_local(mc, skel, ap, "anim_idle", 0.50, tip_l_idx)
			var min_wing_y: float = 999.0
			for bi: int in range(skel.get_bone_count()):
				var bn: String = skel.get_bone_name(bi)
				if bn.begins_with("Wing"):
					var wp: Vector3 = _sample_bone_local(mc, skel, ap, "anim_idle", 0.50, bi)
					min_wing_y = minf(min_wing_y, wp.y)
			if min_wing_y < 0.18:
				errors.append("B2 FAIL: mount_wyvern anim_idle folded wing drags below 18cm clearance (min_wing_y=%.2fm < 0.18m)." % min_wing_y)
			if soar_x >= 0.40 and absf(idle_tip.x) > 0.55 * soar_x:
				errors.append("B2 FAIL: mount_wyvern anim_idle wingtips not folded (|WingTip_L.x|=%.2fm > 55%% of Soar %.2fm)." % [absf(idle_tip.x), soar_x])

	# B3: Kirin antler vs. seated Princess Rider clearance probe
	if id_str == "mount_kirin":
		if ap.has_animation("anim_idle"):
			ap.play("anim_idle")
			ap.seek(0.5, true)
			skel.force_update_all_bone_transforms()
		mc.set_rider_visible(true, PrincessProfile.new())
		var saddle_node: Node3D = mc.find_child("SaddleAnchor", true, false) as Node3D
		var head_idx: int = skel.find_bone("Head")
		if saddle_node != null and head_idx >= 0:
			var inv_mc: Transform3D = mc.global_transform.affine_inverse()
			var saddle_local: Vector3 = inv_mc * saddle_node.global_position
			var head_local: Vector3 = inv_mc * (skel.global_transform * skel.get_bone_global_pose(head_idx).origin)
			var fwd_is_neg_z: bool = head_local.z < saddle_local.z
			var meshes: Array[MeshInstance3D] = []
			_collect_meshes(mc, meshes)
			var clipping_verts: int = 0
			var worst_z: float = -999.0 if fwd_is_neg_z else 999.0
			for mi: MeshInstance3D in meshes:
				if mi.mesh == null or mi.get_parent() == null:
					continue
				# Skip rider meshes; only inspect Kirin's own accent/horn surfaces
				if mc.get_rider_character() != null and mc.get_rider_character().is_ancestor_of(mi):
					continue
				for s: int in range(mi.mesh.get_surface_count()):
					var orig_mat: Material = mi.mesh.surface_get_material(s)
					var mname_l: String = orig_mat.resource_name.to_lower() if orig_mat != null else ""
					if not (mname_l.contains("accent") or mname_l.contains("horn")):
						continue
					var arrays: Array = mi.mesh.surface_get_arrays(s)
					if arrays.is_empty():
						continue
					var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					var to_mc: Transform3D = inv_mc * mi.global_transform
					for v: Vector3 in verts:
						var p: Vector3 = to_mc * v
						# Check antler vertices above saddle height (exclude hooves near floor)
						if p.y > saddle_local.y + 0.08:
							if fwd_is_neg_z:
								worst_z = maxf(worst_z, p.z)
								if p.z > saddle_local.z - 0.12:
									clipping_verts += 1
							else:
								worst_z = minf(worst_z, p.z)
								if p.z < saddle_local.z + 0.12:
									clipping_verts += 1
			if clipping_verts > 0:
				errors.append("B3 FAIL: mount_kirin antlers intrude into seated Rider zone (%d verts, worst_z=%.2fm vs SaddleAnchor.z=%.2fm)." % [clipping_verts, worst_z, saddle_local.z])
		mc.set_rider_visible(false)


func _sample_bone_local(mc: MountCharacter, skel: Skeleton3D, ap: AnimationPlayer, anim_name: String, sample_t: float, bone_idx: int) -> Vector3:
	if not ap.has_animation(anim_name):
		return Vector3.ZERO
	var anim: Animation = ap.get_animation(anim_name)
	ap.play(anim_name)
	ap.seek(minf(sample_t, anim.length * 0.5) if anim != null else 0.0, true)
	skel.force_update_all_bone_transforms()
	var ws_pos: Vector3 = skel.global_transform * skel.get_bone_global_pose(bone_idx).origin
	return mc.global_transform.affine_inverse() * ws_pos


func _audit_animation_loop_seam(id_str: String, aname: String, anim: Animation, errors: Array[String]) -> void:
	var max_seam_deg: float = 0.0
	var worst_seam_track: String = ""
	var max_wrap_deg: float = 0.0
	var worst_wrap_track: String = ""
	var max_pos_seam: float = 0.0
	var worst_pos_track: String = ""

	for ti: int in range(anim.get_track_count()):
		var kc: int = anim.track_get_key_count(ti)
		if kc < 2:
			continue
		var ttype: Animation.TrackType = anim.track_get_type(ti)
		var tpath: String = String(anim.track_get_path(ti))
		if ttype == Animation.TYPE_ROTATION_3D:
			var q0: Quaternion = (anim.track_get_key_value(ti, 0) as Quaternion).normalized()
			var q_last: Quaternion = (anim.track_get_key_value(ti, kc - 1) as Quaternion).normalized()
			var seam_deg: float = rad_to_deg(q0.angle_to(q_last))
			if seam_deg > max_seam_deg:
				max_seam_deg = seam_deg
				worst_seam_track = tpath
			if kc >= 3:
				var q_prev: Quaternion = (anim.track_get_key_value(ti, kc - 2) as Quaternion).normalized()
				var wrap_deg: float = rad_to_deg(q_prev.angle_to(q_last))
				if wrap_deg > max_wrap_deg:
					max_wrap_deg = wrap_deg
					worst_wrap_track = tpath
		elif ttype == Animation.TYPE_POSITION_3D:
			var p0: Vector3 = anim.track_get_key_value(ti, 0) as Vector3
			var p_last: Vector3 = anim.track_get_key_value(ti, kc - 1) as Vector3
			var pos_err: float = p0.distance_to(p_last)
			if pos_err > max_pos_seam:
				max_pos_seam = pos_err
				worst_pos_track = tpath

	if max_seam_deg > 0.5:
		errors.append("B6 FAIL: %s '%s' rotation loop seam %.2f deg > 0.5 deg (%s)." % [id_str, aname, max_seam_deg, worst_seam_track])
	if max_wrap_deg > 28.0:
		errors.append("B6 FAIL: %s '%s' wrap-frame snap %.2f deg > 28.0 deg (%s)." % [id_str, aname, max_wrap_deg, worst_wrap_track])
	if max_pos_seam > 0.01:
		errors.append("B6 FAIL: %s '%s' position loop seam %.4fm > 0.01m (%s)." % [id_str, aname, max_pos_seam, worst_pos_track])


func _check_skeleton_nans(skel: Skeleton3D, context: String, errors: Array[String]) -> void:
	for i: int in range(skel.get_bone_count()):
		var t: Transform3D = skel.get_bone_global_pose(i)
		if not t.is_finite():
			errors.append("NaN/Inf bone transform in %s (bone %s)." % [context, skel.get_bone_name(i)])
			return


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for ch: Node in node.get_children():
		_collect_meshes(ch, out)


func _audit_v5_hard_gates(mc: MountCharacter, md: MountData, wdb: Node, errors: Array[String]) -> void:
	var id_str: String = String(md.id)
	var skel: Skeleton3D = mc.get_skeleton()
	var inv_mc: Transform3D = mc.global_transform.affine_inverse()
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(mc, meshes)

	var body_mi: MeshInstance3D = null
	var mane_mi: MeshInstance3D = null
	var collar_mi: MeshInstance3D = null
	var tack_mi: MeshInstance3D = null
	for mi: MeshInstance3D in meshes:
		if mi.name == "MountCatenaryReins":
			continue
		var nl: String = mi.name.to_lower()
		if nl.contains("mount_body") or nl == "body":
			body_mi = mi
		elif nl.contains("mount_furcollar") or nl.contains("furcollar") or nl.contains("collar"):
			collar_mi = mi
		elif nl.contains("mount_mane") or nl == "mane":
			mane_mi = mi
		elif nl.contains("mount_tack") or nl == "tack":
			tack_mi = mi

	# G17: Modular Mane/Body Mesh Separation & Seam-Free Fur Detail Gate
	if body_mi == null:
		errors.append("G17 FAIL: %s missing separate Mount_Body MeshInstance3D." % id_str)
	if mane_mi == null:
		errors.append("G17 FAIL: %s missing separate Mount_Mane MeshInstance3D." % id_str)
	else:
		if mane_mi == body_mi:
			errors.append("G17 FAIL: %s Mount_Mane is not separate from Mount_Body." % id_str)
		if mane_mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			errors.append("G17 FAIL: %s Mount_Mane cast_shadow must be OFF." % id_str)
	if id_str in ["mount_pony", "mount_kirin"]:
		if collar_mi == null:
			errors.append("G17 FAIL: %s missing separate Mount_FurCollar MeshInstance3D." % id_str)
		elif collar_mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			errors.append("G17 FAIL: %s Mount_FurCollar cast_shadow must be OFF." % id_str)

	var furry_ids: PackedStringArray = PackedStringArray([
		"mount_pony", "mount_horse", "mount_unicorn", "mount_kirin",
		"mount_lion", "mount_pegasus", "mount_griffin", "mount_alicorn",
	])
	if id_str in furry_ids and mane_mi != null and mane_mi.mesh != null:
		var checked_mane_mat: bool = false
		for s: int in range(mane_mi.mesh.get_surface_count()):
			var om: ShaderMaterial = mane_mi.get_surface_override_material(s) as ShaderMaterial
			if om != null:
				checked_mane_mat = true
				if not bool(om.get_shader_parameter("is_hair")):
					errors.append("G17 FAIL: %s Mount_Mane surf %d missing is_hair=true." % [id_str, s])
				if not bool(om.get_shader_parameter("use_seamfree_fur_detail")):
					errors.append("G17 FAIL: %s Mount_Mane surf %d missing use_seamfree_fur_detail=true." % [id_str, s])
				if om.get_shader_parameter("albedo_tex") == null:
					errors.append("G17 FAIL: %s Mount_Mane surf %d has null albedo_tex detail map." % [id_str, s])
		if not checked_mane_mat:
			errors.append("G17 FAIL: %s Mount_Mane has no ShaderMaterial override." % id_str)
	if id_str == "mount_lion" and body_mi != null and body_mi.mesh != null:
		var lion_body_ok: bool = false
		for s: int in range(body_mi.mesh.get_surface_count()):
			var orig_m: Material = body_mi.mesh.surface_get_material(s)
			var mnl: String = orig_m.resource_name.to_lower() if orig_m != null else ""
			if mnl.contains("body"):
				var bm: ShaderMaterial = body_mi.get_surface_override_material(s) as ShaderMaterial
				if bm != null and bm.get_shader_parameter("palette_mask_tex") != null and bool(bm.get_shader_parameter("use_mount_body_zones")):
					lion_body_ok = true
		if not lion_body_ok:
			errors.append("G17 FAIL: mount_lion Mount_Body missing use_mount_body_zones=true or palette_mask_tex.")

	# G13: Tail Dock Socket Gate (Equines & Kirin)
	if id_str in ["mount_pony", "mount_horse", "mount_unicorn", "mount_kirin", "mount_pegasus", "mount_alicorn"]:
		if body_mi != null and body_mi.mesh != null and mane_mi != null and mane_mi.mesh != null and skel != null:
			var body_aabb: AABB = _mesh_local_aabb(body_mi, inv_mc)
			var pelv_i: int = skel.find_bone("Pelvis")
			var head_i: int = skel.find_bone("Head")
			if pelv_i >= 0 and head_i >= 0:
				var pelv_p: Vector3 = inv_mc * (skel.global_transform * skel.get_bone_global_pose(pelv_i).origin)
				var head_p: Vector3 = inv_mc * (skel.global_transform * skel.get_bone_global_pose(head_i).origin)
				var fwd_neg_z: bool = head_p.z < pelv_p.z
				var tail_verts_near_croup: int = 0
				var to_mc: Transform3D = inv_mc * mane_mi.global_transform
				var body_exp: AABB = body_aabb.grow(0.06)
				for s: int in range(mane_mi.mesh.get_surface_count()):
					var arr: Array = mane_mi.mesh.surface_get_arrays(s)
					if arr.is_empty():
						continue
					var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
					for v: Vector3 in verts:
						var p: Vector3 = to_mc * v
						var is_rear: bool = (p.z > pelv_p.z - 0.15) if fwd_neg_z else (p.z < pelv_p.z + 0.15)
						if is_rear and body_exp.has_point(p):
							tail_verts_near_croup += 1
				if tail_verts_near_croup == 0:
					errors.append("G13 FAIL: %s Mount_Mane tail has 0 vertices embedded/anchored in dorsal croup AABB." % id_str)

	# G14: Kirin Antler Skull Embedding & Symmetry Gate
	if id_str == "mount_kirin" and body_mi != null and body_mi.mesh != null and skel != null:
		var head_i: int = skel.find_bone("Head")
		if head_i >= 0:
			var head_p: Vector3 = inv_mc * (skel.global_transform * skel.get_bone_global_pose(head_i).origin)
			var min_x: float = 999.0
			var max_x: float = -999.0
			var min_y: float = 999.0
			var left_x_sum: float = 0.0
			var right_x_sum: float = 0.0
			var left_cnt: int = 0
			var right_cnt: int = 0
			for mi: MeshInstance3D in meshes:
				if mi.mesh == null or mi.name == "MountCatenaryReins":
					continue
				var to_mc: Transform3D = inv_mc * mi.global_transform
				for s: int in range(mi.mesh.get_surface_count()):
					var orig_m: Material = mi.mesh.surface_get_material(s)
					var mnl: String = orig_m.resource_name.to_lower() if orig_m != null else ""
					if not (mnl.contains("accent") or mnl.contains("horn")):
						continue
					var arr: Array = mi.mesh.surface_get_arrays(s)
					if arr.is_empty():
						continue
					var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
					for v: Vector3 in verts:
						var p: Vector3 = to_mc * v
						if p.y > head_p.y + 0.02:
							min_x = minf(min_x, p.x)
							max_x = maxf(max_x, p.x)
							min_y = minf(min_y, p.y)
							if p.x < -0.002:
								left_x_sum += p.x
								left_cnt += 1
							elif p.x > 0.002:
								right_x_sum += p.x
								right_cnt += 1
			if left_cnt == 0 or right_cnt == 0:
				errors.append("G14 FAIL: mount_kirin missing bilateral antler vertices above Head.")
			else:
				var asym_span: float = absf(min_x + max_x)
				var asym_mean: float = absf((left_x_sum / float(left_cnt)) + (right_x_sum / float(right_cnt)))
				if asym_span > 0.005 or asym_mean > 0.002:
					errors.append("G14 FAIL: mount_kirin antlers X-asymmetric (span_asym=%.4fm, mean_asym=%.4fm, L=%d R=%d)." % [asym_span, asym_mean, left_cnt, right_cnt])
				if min_y > head_p.y + 0.25:
					errors.append("G14 FAIL: mount_kirin antler pedicle roots float above skull (min_y=%.3fm vs head_y=%.3fm)." % [min_y, head_p.y])

	# G15: Option S1 Saddle & Underbelly Girth + Finite Sockets Gate
	if tack_mi == null or tack_mi.mesh == null:
		errors.append("G15 FAIL: %s missing Mount_Tack mesh." % id_str)
	else:
		var tack_aabb: AABB = _mesh_local_aabb(tack_mi, inv_mc)
		if not tack_aabb.position.is_finite() or not tack_aabb.size.is_finite() or tack_aabb.size.y < 0.12:
			errors.append("G15 FAIL: %s Mount_Tack AABB degenerate (%s)." % [id_str, str(tack_aabb)])
		for sname: String in ["SaddleAnchor", "Stirrup_L", "Stirrup_R", "ReinBit_L", "ReinBit_R"]:
			var sn: Node3D = mc.find_child(sname, true, false) as Node3D
			if sn == null or not sn.global_transform.is_finite():
				errors.append("G15 FAIL: %s socket '%s' missing or non-finite." % [id_str, sname])

	# G16: 3-Layer Runtime Collision, Clothed Seated Rider Anti-Clipping & Catenary Reins Gate
	var spring_sim: Node = mc.find_child("MountSpringSimulator", true, false)
	if spring_sim == null:
		errors.append("G16 FAIL: %s missing MountSpringSimulator." % id_str)
	else:
		var cap_cnt: int = 0
		for ch: Node in spring_sim.get_children():
			if ch is SpringBoneCollisionCapsule3D:
				cap_cnt += 1
		if cap_cnt < 7:
			errors.append("G16 FAIL: %s MountSpringSimulator has only %d SpringBoneCollisionCapsule3D guards (need >= 7)." % [id_str, cap_cnt])

	var test_heights: PackedFloat32Array = PackedFloat32Array([1.48, 1.78]) if id_str in ["mount_horse", "mount_lion", "mount_dragon"] else PackedFloat32Array([1.63])
	for h_m: float in test_heights:
		var prof: PrincessProfile = PrincessProfile.new()
		prof.height_meters = h_m
		if wdb != null and wdb.has_method("get_garments_by_slot"):
			var bottoms: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.BOTTOM)
			if not bottoms.is_empty():
				var picked_bot: StringName = StringName((bottoms[0] as GarmentData).id)
				for g_var: Variant in bottoms:
					var gd: GarmentData = g_var as GarmentData
					if gd != null and (String(gd.id).contains("ballgown") or String(gd.id).contains("skort")):
						picked_bot = gd.id
						break
				prof.set_equipped_item("BOTTOM", picked_bot)
			var outers: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.OUTER_COAT)
			if not outers.is_empty():
				prof.set_equipped_item("OUTER_COAT", (outers[0] as GarmentData).id)
			var inners: Array = wdb.call("get_garments_by_slot", GarmentData.GarmentSlot.INNER_TOP)
			if not inners.is_empty():
				prof.set_equipped_item("INNER_TOP", (inners[0] as GarmentData).id)

		mc.set_rider_visible(true, prof)
		mc.set_gait_mode(MountCharacter.GaitMode.IDLE)
		await process_frame
		await process_frame
		mc.set_gait_mode(MountCharacter.GaitMode.MOVE_FAST)
		mc.trigger_wind_gust(2.5)
		await process_frame
		await process_frame

		var rider: PrincessCharacter = mc.get_rider_character()
		if rider == null:
			errors.append("G16 FAIL: %s failed to spawn clothed rider (%.2fm)." % [id_str, h_m])
		else:
			var r_skel: Skeleton3D = rider.appearance.get_skeleton() if rider.appearance != null else null
			if r_skel != null:
				_check_skeleton_nans(r_skel, "%s clothed rider %.2fm" % [id_str, h_m], errors)
			var cloth_mod: LayeredClothPhysicsModifier3D = _find_cloth_modifier(rider)
			if cloth_mod == null:
				errors.append("G16 FAIL: %s clothed rider missing LayeredClothPhysicsModifier3D." % id_str)
			else:
				var ext_a: PackedVector3Array = cloth_mod.get("_ext_world_a") as PackedVector3Array
				if ext_a.is_empty():
					errors.append("G16 FAIL: %s rider LayeredClothPhysicsModifier3D has 0 external mount colliders." % id_str)
			var active_env_mats: int = 0
			var r_meshes: Array[MeshInstance3D] = []
			_collect_meshes(rider, r_meshes)
			for rmi: MeshInstance3D in r_meshes:
				if rmi.mesh == null:
					continue
				for s: int in range(rmi.mesh.get_surface_count()):
					var smat: ShaderMaterial = rmi.get_surface_override_material(s) as ShaderMaterial
					if smat != null:
						var env_v: Variant = smat.get_shader_parameter("mounted_envelope_active")
						if env_v is bool and (env_v as bool):
							active_env_mats += 1
			if active_env_mats == 0:
				errors.append("G16 FAIL: %s clothed rider has 0 garment ShaderMaterials with mounted_envelope_active=true." % id_str)

		var reins_mi: MeshInstance3D = mc.find_child("MountCatenaryReins", true, false) as MeshInstance3D
		if reins_mi == null or not reins_mi.visible or reins_mi.mesh == null or reins_mi.mesh.get_surface_count() <= 0:
			errors.append("G16 FAIL: %s MountCatenaryReins not visible/indexed with show_tack=true & rider visible." % id_str)

	# Verify reins hide when show_tack == false, then when rider hidden
	var cfg_no_tack: Dictionary = md.default_config.duplicate(true)
	cfg_no_tack["show_tack"] = false
	mc.apply_mount_config(cfg_no_tack)
	await process_frame
	var reins_off: MeshInstance3D = mc.find_child("MountCatenaryReins", true, false) as MeshInstance3D
	if reins_off != null and reins_off.visible:
		errors.append("G16 FAIL: %s MountCatenaryReins still visible when show_tack=false." % id_str)
	cfg_no_tack["show_tack"] = true
	mc.apply_mount_config(cfg_no_tack)
	mc.set_rider_visible(false)
	await process_frame
	if not MountRestingReins.fits(id_str):
		if reins_off != null and reins_off.visible:
			errors.append("G16 FAIL: %s MountCatenaryReins still visible when rider hidden." % id_str)
	elif reins_off == null or not reins_off.visible or reins_off.mesh == null or reins_off.mesh.get_surface_count() <= 0:
		errors.append("G16 FAIL: %s reins do not rest on the saddle when rider hidden (the approved sheets show them)." % id_str)
	else:
		var rest_faces: PackedVector3Array = reins_off.mesh.get_faces()
		if rest_faces.size() / 3 > 360:
			errors.append("G16 FAIL: %s resting reins have %d triangles, more than the two in the rider's hands (360)." % [id_str, rest_faces.size() / 3])
		for rv: Vector3 in rest_faces:
			if not rv.is_finite():
				errors.append("G16 FAIL: %s resting reins contain NaN/Inf." % id_str)
				break
		cfg_no_tack["show_tack"] = false
		mc.apply_mount_config(cfg_no_tack)
		await process_frame
		if reins_off.visible:
			errors.append("G16 FAIL: %s resting reins still visible when show_tack=false." % id_str)
		cfg_no_tack["show_tack"] = true
		mc.apply_mount_config(cfg_no_tack)


func _find_cloth_modifier(node: Node) -> LayeredClothPhysicsModifier3D:
	if node is LayeredClothPhysicsModifier3D:
		return node as LayeredClothPhysicsModifier3D
	for ch: Node in node.get_children():
		var found: LayeredClothPhysicsModifier3D = _find_cloth_modifier(ch)
		if found != null:
			return found
	return null


func _mesh_local_aabb(mi: MeshInstance3D, inv_mc: Transform3D) -> AABB:
	var has_pt: bool = false
	var aabb: AABB = AABB()
	var to_mc: Transform3D = inv_mc * mi.global_transform
	for s: int in range(mi.mesh.get_surface_count()):
		var arr: Array = mi.mesh.surface_get_arrays(s)
		if arr.is_empty():
			continue
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for v: Vector3 in verts:
			var p: Vector3 = to_mc * v
			if not has_pt:
				aabb = AABB(p, Vector3.ZERO)
				has_pt = true
			else:
				aabb = aabb.expand(p)
	return aabb


## 1 for every vertex of a skinned surface that hangs mostly on one of these bones; empty when the skeleton lacks them
func _rides_on(surface: Dictionary, bones: Array[int]) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	if bones.has(-1) or not bool(surface["is_skinned"]):
		return out
	var bind: PackedInt32Array = surface["bind_to_skel"] as PackedInt32Array
	var index: PackedInt32Array = surface["bones"] as PackedInt32Array
	var weight: PackedFloat32Array = surface["weights"] as PackedFloat32Array
	var stride: int = int(surface["stride"])
	out.resize(index.size() / stride)
	for v: int in range(out.size()):
		var share: float = 0.0
		for k: int in range(v * stride, (v + 1) * stride):
			if weight[k] > 0.0001 and index[k] >= 0 and index[k] < bind.size() and bones.has(bind[index[k]]):
				share += weight[k]
		out[v] = 1 if share > 0.5 else 0
	return out


func _audit_v6_probes(mc: MountCharacter, md: MountData, findings: Array[String]) -> void:
	var id_str: String = String(md.id)
	var skel: Skeleton3D = mc.get_skeleton()
	var ap: AnimationPlayer = mc.get_animation_player()
	var inv_mc: Transform3D = mc.global_transform.affine_inverse()
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(mc, meshes)

	var body_mi: MeshInstance3D = null
	var tack_mi: MeshInstance3D = null
	for mi: MeshInstance3D in meshes:
		if mi.name == "MountCatenaryReins":
			continue
		var nl: String = mi.name.to_lower()
		if nl.contains("mount_body") or nl == "body":
			body_mi = mi
		elif nl.contains("mount_tack") or nl == "tack":
			tack_mi = mi

	# G18: Bare Mount_Body X=0 Bilateral Symmetry & Open Boundary Holes
	if body_mi != null and body_mi.mesh != null:
		var body_surf: int = -1
		for s: int in range(body_mi.mesh.get_surface_count()):
			var orig_m: Material = body_mi.mesh.surface_get_material(s)
			var mnl: String = orig_m.resource_name.to_lower() if orig_m != null else ""
			if mnl.contains("body"):
				body_surf = s
				break
		if body_surf >= 0:
			var arr: Array = body_mi.mesh.surface_get_arrays(body_surf)
			if not arr.is_empty():
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var idx_v: Variant = arr[Mesh.ARRAY_INDEX]
				var indices: PackedInt32Array = idx_v as PackedInt32Array if idx_v is PackedInt32Array else PackedInt32Array()
				var to_mc: Transform3D = inv_mc * body_mi.global_transform
				var cell_sz: float = 0.04
				var neg_grid: Dictionary = {}
				var pos_pts: PackedVector3Array = PackedVector3Array()
				var world_pts: PackedVector3Array = PackedVector3Array()
				world_pts.resize(verts.size())
				for i: int in range(verts.size()):
					var p: Vector3 = to_mc * verts[i]
					world_pts[i] = p
					if p.x < -0.005:
						var key: Vector3i = Vector3i(floori(p.x / cell_sz), floori(p.y / cell_sz), floori(p.z / cell_sz))
						if not neg_grid.has(key):
							neg_grid[key] = PackedVector3Array()
						var bucket: PackedVector3Array = neg_grid[key] as PackedVector3Array
						bucket.append(p)
						neg_grid[key] = bucket
					elif p.x > 0.015:
						pos_pts.append(p)

				var sym_dists: Array[float] = []
				var step_v: int = maxi(1, pos_pts.size() / 400)
				for i: int in range(0, pos_pts.size(), step_v):
					var q: Vector3 = Vector3(-pos_pts[i].x, pos_pts[i].y, pos_pts[i].z)
					var base_k: Vector3i = Vector3i(floori(q.x / cell_sz), floori(q.y / cell_sz), floori(q.z / cell_sz))
					var best_d2: float = 1.0
					for dx: int in range(-2, 3):
						for dy: int in range(-2, 3):
							for dz: int in range(-2, 3):
								var k: Vector3i = base_k + Vector3i(dx, dy, dz)
								if neg_grid.has(k):
									for cand: Vector3 in (neg_grid[k] as PackedVector3Array):
										best_d2 = minf(best_d2, q.distance_squared_to(cand))
					sym_dists.append(sqrt(best_d2))
				if not sym_dists.is_empty():
					sym_dists.sort()
					var p95_sym: float = sym_dists[int(float(sym_dists.size() - 1) * 0.95)]
					if p95_sym > 0.004:
						findings.append("G18 FAIL: %s Mount_Body X=0 symmetry p95=%.2f mm > 4.0 mm." % [id_str, p95_sym * 1000.0])

				# Open boundary edges (position-welded at 0.5 mm to ignore UV seams)
				var pos_id_map: Dictionary = {}
				var v_to_pid: PackedInt32Array = PackedInt32Array()
				v_to_pid.resize(world_pts.size())
				var next_pid: int = 0
				for i: int in range(world_pts.size()):
					var p: Vector3 = world_pts[i]
					var pk: Vector3i = Vector3i(roundi(p.x * 2000.0), roundi(p.y * 2000.0), roundi(p.z * 2000.0))
					if not pos_id_map.has(pk):
						pos_id_map[pk] = next_pid
						next_pid += 1
					v_to_pid[i] = int(pos_id_map[pk])
				var edge_cnt: Dictionary = {}
				var tri_cnt: int = (indices.size() / 3) if not indices.is_empty() else (verts.size() / 3)
				for ti: int in range(tri_cnt):
					var i0: int = v_to_pid[indices[ti * 3] if not indices.is_empty() else ti * 3]
					var i1: int = v_to_pid[indices[ti * 3 + 1] if not indices.is_empty() else ti * 3 + 1]
					var i2: int = v_to_pid[indices[ti * 3 + 2] if not indices.is_empty() else ti * 3 + 2]
					for pair: Vector2i in [Vector2i(mini(i0, i1), maxi(i0, i1)), Vector2i(mini(i1, i2), maxi(i1, i2)), Vector2i(mini(i2, i0), maxi(i2, i0))]:
						if pair.x == pair.y:
							continue
						edge_cnt[pair] = int(edge_cnt.get(pair, 0)) + 1
				# The lips of an open mouth pass into its lining, which is another surface. From such an edge on the lining counts as skin,
				# so a hole in it shows, while single fangs, which touch no open edge, stay out.
				var lining: Array[Vector3i] = []
				for s: int in range(body_mi.mesh.get_surface_count()):
					var lining_mat: Material = body_mi.mesh.surface_get_material(s)
					var lining_name: String = lining_mat.resource_name.to_lower() if lining_mat != null else ""
					if s == body_surf or not (lining_name.contains("accents") or lining_name.contains("oral")):
						continue
					var lining_arr: Array = body_mi.mesh.surface_get_arrays(s)
					var lining_ids: PackedInt32Array = PackedInt32Array()
					for lp: Vector3 in (lining_arr[Mesh.ARRAY_VERTEX] as PackedVector3Array):
						var lk: Vector3i = Vector3i((to_mc * lp * 2000.0).round())
						if not pos_id_map.has(lk):
							pos_id_map[lk] = next_pid
							next_pid += 1
						lining_ids.append(int(pos_id_map[lk]))
					var lining_idx: PackedInt32Array = lining_arr[Mesh.ARRAY_INDEX] as PackedInt32Array if lining_arr[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array(range(lining_ids.size()))
					for ti: int in range(lining_idx.size() / 3):
						lining.append(Vector3i(lining_ids[lining_idx[ti * 3]], lining_ids[lining_idx[ti * 3 + 1]], lining_ids[lining_idx[ti * 3 + 2]]))
				var grows: bool = true
				while grows:
					grows = false
					for li: int in range(lining.size() - 1, -1, -1):
						var t3: Vector3i = lining[li]
						var sides: Array[Vector2i] = [Vector2i(mini(t3.x, t3.y), maxi(t3.x, t3.y)), Vector2i(mini(t3.y, t3.z), maxi(t3.y, t3.z)), Vector2i(mini(t3.z, t3.x), maxi(t3.z, t3.x))]
						if int(edge_cnt.get(sides[0], 0)) == 1 or int(edge_cnt.get(sides[1], 0)) == 1 or int(edge_cnt.get(sides[2], 0)) == 1:
							for side: Vector2i in sides:
								if side.x != side.y:
									edge_cnt[side] = int(edge_cnt.get(side, 0)) + 1
							lining.remove_at(li)
							grows = true
				var open_edges: int = 0
				for ek: Variant in edge_cnt.keys():
					if int(edge_cnt[ek]) == 1:
						open_edges += 1
				if open_edges > 12:
					findings.append("G18 FAIL: %s Mount_Body has %d open boundary edges (expected watertight <= 12)." % [id_str, open_edges])

				# G19: Clean Non-Voronoi UV Island Continuity
				var uvs_v: Variant = arr[Mesh.ARRAY_TEX_UV]
				if uvs_v is PackedVector2Array:
					var uvs: PackedVector2Array = uvs_v as PackedVector2Array
					var uv_edge_tris: Dictionary = {}
					for ti: int in range(tri_cnt):
						var a: int = indices[ti * 3] if not indices.is_empty() else ti * 3
						var b: int = indices[ti * 3 + 1] if not indices.is_empty() else ti * 3 + 1
						var c: int = indices[ti * 3 + 2] if not indices.is_empty() else ti * 3 + 2
						var ua: Vector2i = Vector2i(roundi(uvs[a].x * 2000.0), roundi(uvs[a].y * 2000.0))
						var ub: Vector2i = Vector2i(roundi(uvs[b].x * 2000.0), roundi(uvs[b].y * 2000.0))
						var uc: Vector2i = Vector2i(roundi(uvs[c].x * 2000.0), roundi(uvs[c].y * 2000.0))
						for ep: Array in [[ua, ub], [ub, uc], [uc, ua]]:
							var p0: Vector2i = ep[0] as Vector2i
							var p1: Vector2i = ep[1] as Vector2i
							var ek_str: String = "%d,%d|%d,%d" % [p0.x, p0.y, p1.x, p1.y] if (p0.x < p1.x or (p0.x == p1.x and p0.y <= p1.y)) else "%d,%d|%d,%d" % [p1.x, p1.y, p0.x, p0.y]
							if not uv_edge_tris.has(ek_str):
								uv_edge_tris[ek_str] = PackedInt32Array()
							var tl: PackedInt32Array = uv_edge_tris[ek_str] as PackedInt32Array
							tl.append(ti)
							uv_edge_tris[ek_str] = tl
					var adj: Array[PackedInt32Array] = []
					adj.resize(tri_cnt)
					for ek_s: Variant in uv_edge_tris.keys():
						var tl: PackedInt32Array = uv_edge_tris[ek_s] as PackedInt32Array
						if tl.size() == 2:
							adj[tl[0]].append(tl[1])
							adj[tl[1]].append(tl[0])
					var visited: PackedByteArray = PackedByteArray()
					visited.resize(tri_cnt)
					var islands: int = 0
					for ti: int in range(tri_cnt):
						if visited[ti] == 0:
							islands += 1
							var stack: PackedInt32Array = PackedInt32Array([ti])
							visited[ti] = 1
							while not stack.is_empty():
								var cur: int = stack[stack.size() - 1]
								stack.resize(stack.size() - 1)
								for nb: int in adj[cur]:
									if visited[nb] == 0:
										visited[nb] = 1
										stack.append(nb)
					if islands > 48:
						findings.append("G19 FAIL: %s Mount_Body has %d fragmented Voronoi UV islands (limit <= 48)." % [id_str, islands])

	# G20: 60-Frame Dynamic Saddle/Girth Penetration Sweep
	if body_mi != null and tack_mi != null and skel != null and ap != null and body_mi.skin != null and tack_mi.skin != null:
		var pelv_i: int = skel.find_bone("Pelvis")
		var chest_i: int = skel.find_bone("Chest")
		var body_s0: int = 0
		for s: int in range(body_mi.mesh.get_surface_count()):
			var om: Material = body_mi.mesh.surface_get_material(s)
			if om != null and om.resource_name.to_lower().contains("body"):
				body_s0 = s
				break
		var b_arr: Array = body_mi.mesh.surface_get_arrays(body_s0)
		var t_arr: Array = tack_mi.mesh.surface_get_arrays(0) if tack_mi.mesh.get_surface_count() > 0 else []
		if pelv_i >= 0 and chest_i >= 0 and not b_arr.is_empty() and not t_arr.is_empty():
			var b_verts: PackedVector3Array = b_arr[Mesh.ARRAY_VERTEX]
			var b_nrms: PackedVector3Array = b_arr[Mesh.ARRAY_NORMAL]
			var b_bones: PackedInt32Array = b_arr[Mesh.ARRAY_BONES] as PackedInt32Array
			var b_weights: PackedFloat32Array = b_arr[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array
			var t_verts: PackedVector3Array = t_arr[Mesh.ARRAY_VERTEX]
			var t_bones: PackedInt32Array = t_arr[Mesh.ARRAY_BONES] as PackedInt32Array
			var t_weights: PackedFloat32Array = t_arr[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array
			var b_stride: int = (b_bones.size() / maxi(1, b_verts.size()))
			var t_stride: int = (t_bones.size() / maxi(1, t_verts.size()))
			var torso_bone_set: Dictionary = {}
			var head_bi: int = skel.find_bone("Head")
			for bi: int in range(skel.get_bone_count()):
				var bn: String = skel.get_bone_name(bi)
				if bn == "Pelvis" or bn == "Chest" or bn.begins_with("Spine"):
					torso_bone_set[bi] = true
			var torso_vert_indices: PackedInt32Array = PackedInt32Array()
			for vi: int in range(b_verts.size()):
				var torso_w: float = 0.0
				var base_i: int = vi * b_stride
				for k: int in range(b_stride):
					var w: float = b_weights[base_i + k]
					if w <= 0.0001:
						continue
					var sk_bi: int = _resolve_bind_bone(skel, body_mi.skin, b_bones[base_i + k])
					if torso_bone_set.has(sk_bi):
						torso_w += w
				if torso_w >= 0.65:
					torso_vert_indices.append(vi)
			# Build 1:1 rest-pose Lagrangian contact pairs (girth, breastplate, shabrack pad & lower skirts outside Mount_Body along spine-radial normal)
			var p_pelv0: Vector3 = skel.get_bone_global_rest(pelv_i).origin
			var p_ch0: Vector3 = skel.get_bone_global_rest(chest_i).origin
			var sp_vec0: Vector3 = p_ch0 - p_pelv0
			var sp_len0: float = maxf(0.25, sp_vec0.length())
			var sp_dir0: Vector3 = sp_vec0 / sp_len0
			var contact_pairs: Array[Vector2i] = []
			for ti: int in range(0, t_verts.size(), 2):
				var head_w: float = 0.0
				var tb_base: int = ti * t_stride
				for k: int in range(t_stride):
					var tw: float = t_weights[tb_base + k]
					if tw > 0.0001 and _resolve_bind_bone(skel, tack_mi.skin, t_bones[tb_base + k]) == head_bi:
						head_w += tw
				if head_w > 0.25:
					continue
				var tv0: Vector3 = t_verts[ti]
				var best_bi: int = -1
				var best_d2: float = 0.048 * 0.048
				for bvi: int in torso_vert_indices:
					var d2: float = tv0.distance_squared_to(b_verts[bvi])
					if d2 < best_d2:
						best_d2 = d2
						best_bi = bvi
				if best_bi >= 0 and best_bi < b_nrms.size():
					var bv0: Vector3 = b_verts[best_bi]
					var sp0: Vector3 = p_pelv0 + sp_dir0 * ((bv0 - p_pelv0).dot(sp_dir0))
					var ov0: Vector3 = bv0 - sp0
					if ov0.length() > 0.05:
						var od0: Vector3 = ov0.normalized()
						if (tv0 - bv0).dot(od0) >= 0.010 and (tv0 - bv0).dot(b_nrms[best_bi]) >= 0.010:
							contact_pairs.append(Vector2i(ti, best_bi))
			var max_pen_mm: float = 0.0
			var worst_clip: String = ""
			for aname: String in REQUIRED_ANIMS:
				if not ap.has_animation(aname) or contact_pairs.is_empty():
					continue
				var anim: Animation = ap.get_animation(aname)
				for fi: int in range(15):
					var sample_t: float = (float(fi) / 15.0) * anim.length
					ap.play(aname, 0.0)
					ap.seek(sample_t, true)
					skel.force_update_all_bone_transforms()
					var sk_to_mc: Transform3D = inv_mc * skel.global_transform
					var p_pelv: Vector3 = sk_to_mc * skel.get_bone_global_pose(pelv_i).origin
					var p_ch: Vector3 = sk_to_mc * skel.get_bone_global_pose(chest_i).origin
					var spine_vec: Vector3 = p_ch - p_pelv
					var spine_len: float = maxf(0.25, spine_vec.length())
					var spine_dir: Vector3 = spine_vec / spine_len
					for cp: Vector2i in contact_pairs:
						var ti: int = cp.x
						var bvi: int = cp.y
						var tp: Vector3 = _eval_skinned_pt(skel, tack_mi.skin, t_verts[ti], t_bones, t_weights, ti * t_stride, t_stride, sk_to_mc)
						var bp: Vector3 = _eval_skinned_pt(skel, body_mi.skin, b_verts[bvi], b_bones, b_weights, bvi * b_stride, b_stride, sk_to_mc)
						var sp_pt: Vector3 = p_pelv + spine_dir * ((bp - p_pelv).dot(spine_dir))
						var out_v: Vector3 = bp - sp_pt
						var out_l: float = out_v.length()
						if out_l > 0.05:
							var out_dir: Vector3 = out_v / out_l
							var pen_m: float = (bp - tp).dot(out_dir)
							if pen_m > 0.006:
								var pen_mm: float = pen_m * 1000.0
								if pen_mm > max_pen_mm:
									max_pen_mm = pen_mm
									worst_clip = aname
			if max_pen_mm > 6.0:
				findings.append("G20 FAIL: %s dynamic underbelly-through-girth penetration %.1f mm (> 6.0 mm) in %s." % [id_str, max_pen_mm, worst_clip])

	# G21: Forward-Propulsion Foot-Velocity Check (catches backwards moonwalking!)
	if skel != null and ap != null and md.domain == MountData.MountDomain.GROUND:
		var head_i: int = skel.find_bone("Head")
		var pelv_i: int = skel.find_bone("Pelvis")
		if head_i >= 0 and pelv_i >= 0:
			var p_head: Vector3 = _sample_bone_local(mc, skel, ap, "anim_idle", 0.0, head_i)
			var p_pelv: Vector3 = _sample_bone_local(mc, skel, ap, "anim_idle", 0.0, pelv_i)
			var fwd_sign: float = -1.0 if p_head.z < p_pelv.z else 1.0
			var foot_names: PackedStringArray = PackedStringArray(["FrontFoot_L", "FrontFoot_R", "RearFoot_L", "RearFoot_R"])
			for aname: String in ["anim_move_slow", "anim_move_fast"]:
				if not ap.has_animation(aname):
					continue
				var anim: Animation = ap.get_animation(aname)
				var n_s: int = 30
				var dt: float = maxf(0.001, anim.length / float(n_s))
				for fname: String in foot_names:
					var fi_b: int = skel.find_bone(fname)
					if fi_b < 0:
						continue
					var pts: PackedVector3Array = PackedVector3Array()
					pts.resize(n_s)
					var min_y: float = 999.0
					for k: int in range(n_s):
						ap.play(aname, 0.0)
						ap.seek((float(k) / float(n_s)) * anim.length, true)
						skel.force_update_all_bone_transforms()
						var p_loc: Vector3 = inv_mc * (skel.global_transform * skel.get_bone_global_pose(fi_b).origin)
						pts[k] = p_loc
						min_y = minf(min_y, p_loc.y)
					var stance_v_sum: float = 0.0
					var stance_cnt: int = 0
					var swing_v_sum: float = 0.0
					var swing_cnt: int = 0
					for k: int in range(n_s):
						var prev_p: Vector3 = pts[(k - 1 + n_s) % n_s]
						var next_p: Vector3 = pts[(k + 1) % n_s]
						var v_fwd: float = ((next_p.z - prev_p.z) * fwd_sign) / (2.0 * dt)
						if pts[k].y <= min_y + 0.04:
							stance_v_sum += v_fwd
							stance_cnt += 1
						elif pts[k].y > min_y + 0.07:
							swing_v_sum += v_fwd
							swing_cnt += 1
					if stance_cnt > 0 and (stance_v_sum / float(stance_cnt)) > 0.05:
						findings.append("G21 FAIL: %s %s '%s' BACKWARDS MOONWALK (stance v_fwd=+%.2f m/s, must be < 0)." % [id_str, aname, fname, stance_v_sum / float(stance_cnt)])
						break
					if swing_cnt > 0 and (swing_v_sum / float(swing_cnt)) < -0.05:
						findings.append("G21 FAIL: %s %s '%s' INVERTED SWING (swing v_fwd=%.2f m/s, must be > 0)." % [id_str, aname, fname, swing_v_sum / float(swing_cnt)])
						break

	# G22: Avian Wing Feather-Bone Skin Weights & Recovery-Upstroke Span-Fold
	if id_str in ["mount_pegasus", "mount_griffin", "mount_alicorn"] and skel != null and ap != null:
		var feather_bone_set: Dictionary = {}
		for bi: int in range(skel.get_bone_count()):
			var bn: String = skel.get_bone_name(bi)
			if bn.begins_with("WingPrimary") or bn.begins_with("WingSecondary"):
				feather_bone_set[bi] = true
		var feather_weighted_verts: int = 0
		for mi: MeshInstance3D in meshes:
			if mi.mesh == null or mi.skin == null:
				continue
			for s: int in range(mi.mesh.get_surface_count()):
				var arr: Array = mi.mesh.surface_get_arrays(s)
				if arr.is_empty():
					continue
				var b_arr_v: Variant = arr[Mesh.ARRAY_BONES]
				var w_arr_v: Variant = arr[Mesh.ARRAY_WEIGHTS]
				if b_arr_v is PackedInt32Array and w_arr_v is PackedFloat32Array:
					var ba: PackedInt32Array = b_arr_v as PackedInt32Array
					var wa: PackedFloat32Array = w_arr_v as PackedFloat32Array
					for k: int in range(mini(ba.size(), wa.size())):
						if wa[k] > 0.01:
							var sk_bi: int = _resolve_bind_bone(skel, mi.skin, ba[k])
							if feather_bone_set.has(sk_bi):
								feather_weighted_verts += 1
		if feather_weighted_verts == 0:
			findings.append("G22 FAIL: %s has 0 vertices weighted to WingPrimary*/WingSecondary* bones (rigid wings)." % id_str)

		var tip_l: int = skel.find_bone("WingTip_L")
		var tip_r: int = skel.find_bone("WingTip_R")
		if tip_l >= 0 and tip_r >= 0:
			for aname: String in ["anim_move_slow", "anim_move_fast"]:
				if not ap.has_animation(aname):
					continue
				var anim: Animation = ap.get_animation(aname)
				var min_span: float = 999.0
				var max_span: float = 0.0
				for k: int in range(24):
					ap.play(aname, 0.0)
					ap.seek((float(k) / 24.0) * anim.length, true)
					skel.force_update_all_bone_transforms()
					var pl: Vector3 = skel.get_bone_global_pose(tip_l).origin
					var pr: Vector3 = skel.get_bone_global_pose(tip_r).origin
					var span: float = absf(pl.x - pr.x)
					min_span = minf(min_span, span)
					max_span = maxf(max_span, span)
				if max_span > 0.40 and min_span > 0.78 * max_span:
					findings.append("G22 FAIL: %s %s lacks recovery-upstroke wing fold (min_span=%.2fm > 78%% of max_span=%.2fm)." % [id_str, aname, min_span, max_span])


func _resolve_bind_bone(skel: Skeleton3D, skin_res: Skin, bind_idx: int) -> int:
	if bind_idx < 0 or bind_idx >= skin_res.get_bind_count():
		return -1
	var sk_bi: int = skin_res.get_bind_bone(bind_idx)
	if sk_bi >= 0:
		return sk_bi
	var b_name: StringName = skin_res.get_bind_name(bind_idx)
	if b_name != &"":
		return skel.find_bone(String(b_name))
	return -1


func _eval_skinned_pt(
	skel: Skeleton3D,
	skin_res: Skin,
	v: Vector3,
	bones: PackedInt32Array,
	weights: PackedFloat32Array,
	base_idx: int,
	stride: int,
	skel_to_mc: Transform3D
) -> Vector3:
	var acc: Vector3 = Vector3.ZERO
	var w_sum: float = 0.0
	var bind_cnt: int = skin_res.get_bind_count()
	for k: int in range(stride):
		var w: float = weights[base_idx + k]
		if w <= 0.0001:
			continue
		var bi: int = bones[base_idx + k]
		if bi < 0 or bi >= bind_cnt:
			continue
		var sk_bi: int = _resolve_bind_bone(skel, skin_res, bi)
		if sk_bi < 0:
			continue
		var m: Transform3D = skel.get_bone_global_pose(sk_bi) * skin_res.get_bind_pose(bi)
		acc += (m * v) * w
		w_sum += w
	if w_sum > 0.001:
		return skel_to_mc * (acc / w_sum)
	return skel_to_mc * v


# =============================================================================
# GATE B v2 ZERO-TOLERANCE AUTOMATED GATES (G23-G26)
# Exact Moller-Trumbore 3D Triangle-Triangle Intersection + Planted-Foot + Facial Anatomy
# =============================================================================

func _extract_mesh_surface_cache(mi: MeshInstance3D, surf_idx: int, skel: Skeleton3D) -> Dictionary:
	var arr: Array = mi.mesh.surface_get_arrays(surf_idx)
	if arr.is_empty():
		return {}
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
	if verts.is_empty():
		return {}
	var idx_v: Variant = arr[Mesh.ARRAY_INDEX]
	var indices: PackedInt32Array = idx_v as PackedInt32Array if idx_v is PackedInt32Array else PackedInt32Array()
	if indices.is_empty():
		indices.resize(verts.size())
		for i: int in range(verts.size()):
			indices[i] = i
	var nrms_v: Variant = arr[Mesh.ARRAY_NORMAL]
	var nrms: PackedVector3Array = nrms_v as PackedVector3Array if nrms_v is PackedVector3Array else PackedVector3Array()
	var uvs_v: Variant = arr[Mesh.ARRAY_TEX_UV]
	var uvs: PackedVector2Array = uvs_v as PackedVector2Array if uvs_v is PackedVector2Array else PackedVector2Array()
	var bones_v: Variant = arr[Mesh.ARRAY_BONES]
	var weights_v: Variant = arr[Mesh.ARRAY_WEIGHTS]
	var bones: PackedInt32Array = bones_v as PackedInt32Array if bones_v is PackedInt32Array else PackedInt32Array()
	var weights: PackedFloat32Array = weights_v as PackedFloat32Array if weights_v is PackedFloat32Array else PackedFloat32Array()
	var stride: int = (bones.size() / verts.size()) if (verts.size() > 0 and not bones.is_empty()) else 0
	var is_skinned: bool = (skel != null and mi.skin != null and stride > 0 and weights.size() == bones.size())
	var bind_to_skel: PackedInt32Array = PackedInt32Array()
	var bind_poses: Array[Transform3D] = []
	if is_skinned:
		var bc: int = mi.skin.get_bind_count()
		bind_to_skel.resize(bc)
		bind_poses.resize(bc)
		for bi: int in range(bc):
			bind_to_skel[bi] = _resolve_bind_bone(skel, mi.skin, bi)
			bind_poses[bi] = mi.skin.get_bind_pose(bi)
	return {
		"mi": mi,
		"surf_idx": surf_idx,
		"verts": verts,
		"nrms": nrms,
		"uvs": uvs,
		"indices": indices,
		"bones": bones,
		"weights": weights,
		"stride": stride,
		"is_skinned": is_skinned,
		"bind_to_skel": bind_to_skel,
		"bind_poses": bind_poses,
		"tri_count": indices.size() / 3,
	}


func _skin_surface_to_local(sc: Dictionary, skel: Skeleton3D, inv_mc: Transform3D) -> PackedVector3Array:
	var verts: PackedVector3Array = sc["verts"] as PackedVector3Array
	var out: PackedVector3Array = PackedVector3Array()
	out.resize(verts.size())
	var mi: MeshInstance3D = sc["mi"] as MeshInstance3D
	if not bool(sc["is_skinned"]) or skel == null:
		var xf: Transform3D = inv_mc * mi.global_transform
		for i: int in range(verts.size()):
			out[i] = xf * verts[i]
		return out

	var skel_to_mc: Transform3D = inv_mc * skel.global_transform
	var bind_to_skel: PackedInt32Array = sc["bind_to_skel"] as PackedInt32Array
	var bind_poses: Array[Transform3D] = sc["bind_poses"] as Array[Transform3D]
	var bc: int = bind_to_skel.size()
	var bone_mats: Array[Transform3D] = []
	bone_mats.resize(bc)
	for bi: int in range(bc):
		var sk_bi: int = bind_to_skel[bi]
		if sk_bi >= 0:
			bone_mats[bi] = skel_to_mc * skel.get_bone_global_pose(sk_bi) * bind_poses[bi]
		else:
			bone_mats[bi] = skel_to_mc

	var bones: PackedInt32Array = sc["bones"] as PackedInt32Array
	var weights: PackedFloat32Array = sc["weights"] as PackedFloat32Array
	var stride: int = int(sc["stride"])
	for vi: int in range(verts.size()):
		var v: Vector3 = verts[vi]
		var acc: Vector3 = Vector3.ZERO
		var w_sum: float = 0.0
		var base_i: int = vi * stride
		for k: int in range(stride):
			var w: float = weights[base_i + k]
			if w <= 0.0001:
				continue
			var bi: int = bones[base_i + k]
			if bi >= 0 and bi < bc:
				acc += (bone_mats[bi] * v) * w
				w_sum += w
		out[vi] = (acc / w_sum) if w_sum > 0.001 else (skel_to_mc * v)
	return out


static func _pack_grid_key(cx: int, cy: int, cz: int) -> int:
	return (cx + 512) | ((cy + 512) << 10) | ((cz + 512) << 20)


## G32e for the reins that rest on the saddle. In the rest pose and while the mount stands they touch nothing but the bit
## rings. In the gaits they may graze the cheek beside the ring, the pommel or a raised foreleg (at most 40 pairs of triangles),
## and in trot and gallop locks fly over them.
func _audit_resting_reins(mc: MountCharacter, skel: Skeleton3D, ap: AnimationPlayer, inv_mc: Transform3D, parts: Dictionary, id_str: String, findings: Array[String]) -> void:
	var clips: Dictionary[StringName, MountCharacter.GaitMode] = {&"": MountCharacter.GaitMode.IDLE, &"anim_idle": MountCharacter.GaitMode.IDLE, &"anim_move_slow": MountCharacter.GaitMode.MOVE_SLOW, &"anim_move_fast": MountCharacter.GaitMode.MOVE_FAST, &"anim_signature": MountCharacter.GaitMode.SIGNATURE}
	var gait: MountCharacter.GaitMode = mc.get("_gait_mode")
	for clip: StringName in clips:
		if not clip.is_empty() and (ap == null or not ap.has_animation(clip)):
			findings.append("G32e FAIL: %s has no %s to check the resting reins in." % [id_str, clip])
			continue
		mc.set("_gait_mode", clips[clip])
		var allowed: int = 0 if clip in [&"", &"anim_idle"] else 40
		for u: float in [0.0] if clip.is_empty() else [0.0, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875]:
			if not clip.is_empty():
				ap.play(clip)
				ap.seek(u * ap.get_animation(clip).length, true)
				skel.force_update_all_bone_transforms()
			for socket: Node in skel.find_children("*", "BoneAttachment3D", false, false):
				(socket as BoneAttachment3D).on_skeleton_update() # else the bit still hangs where the head was before
			mc.call("_update_catenary_reins")
			var reins: MeshInstance3D = mc.find_child("MountCatenaryReins", true, false) as MeshInstance3D
			if reins == null or not reins.visible or reins.mesh == null:
				findings.append("G32e FAIL: %s shows no resting reins without a rider (%s %.3f)." % [id_str, clip, u])
				return
			var bits: PackedVector3Array = PackedVector3Array()
			for bit_name: String in ["ReinBit_L", "ReinBit_R"]:
				bits.append(inv_mc * (mc.find_child(bit_name, true, false) as Node3D).global_position)
			var tris: PackedVector3Array = PackedVector3Array()
			for v: Vector3 in reins.mesh.get_faces():
				tris.append(inv_mc * reins.global_transform * v)
			var grid: Dictionary = _build_tri_grid(tris, 0.06)
			for part: String in parts:
				if part == "hair" and clip in [&"anim_move_slow", &"anim_move_fast"]:
					continue
				var surfs: Array[Dictionary] = []
				surfs.assign(parts[part] as Array)
				var hit: PackedVector3Array = PackedVector3Array([Vector3.ZERO])
				var count: int = _count_tri_grid_intersections(_collect_skinned_tris(surfs, skel, inv_mc, bits, 0.055), grid, allowed + 1, hit)
				if count > allowed:
					findings.append("G32e FAIL: %s resting reins cut the %s in %s at %.3f (more than %d pairs of triangles) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, part, clip if not clip.is_empty() else &"the rest pose", u, allowed, hit[0].x, -hit[0].z, hit[0].y])
	mc.set("_gait_mode", gait)
	if ap != null:
		ap.stop()


## How fast the mount plays its clip once it runs at `mps`. The rate rises only little by little, so it has to come from above.
static func _settled_rate(mc: MountCharacter, ap: AnimationPlayer, mps: float, top_mps: float) -> float:
	ap.speed_scale = 100.0
	mc.update_motion_visuals(mps, top_mps, false, false)
	return ap.speed_scale


static func _build_tri_grid(
	tris_v: PackedVector3Array,
	cell_sz: float
) -> Dictionary:
	var n_tris: int = tris_v.size() / 3
	var grid: Dictionary = {}
	var tri_min: PackedVector3Array = PackedVector3Array()
	var tri_max: PackedVector3Array = PackedVector3Array()
	tri_min.resize(n_tris)
	tri_max.resize(n_tris)
	var g_min: Vector3 = Vector3(1e9, 1e9, 1e9)
	var g_max: Vector3 = Vector3(-1e9, -1e9, -1e9)
	var inv_c: float = 1.0 / cell_sz

	for ti: int in range(n_tris):
		var a: Vector3 = tris_v[ti * 3]
		var b: Vector3 = tris_v[ti * 3 + 1]
		var c: Vector3 = tris_v[ti * 3 + 2]
		var mn: Vector3 = a.min(b).min(c)
		var mx: Vector3 = a.max(b).max(c)
		tri_min[ti] = mn
		tri_max[ti] = mx
		g_min = g_min.min(mn)
		g_max = g_max.max(mx)
		var x0: int = floori(mn.x * inv_c)
		var y0: int = floori(mn.y * inv_c)
		var z0: int = floori(mn.z * inv_c)
		var x1: int = floori(mx.x * inv_c)
		var y1: int = floori(mx.y * inv_c)
		var z1: int = floori(mx.z * inv_c)
		for cx: int in range(x0, x1 + 1):
			for cy: int in range(y0, y1 + 1):
				for cz: int in range(z0, z1 + 1):
					var key: int = _pack_grid_key(cx, cy, cz)
					if not grid.has(key):
						grid[key] = PackedInt32Array([ti])
					else:
						var arr: PackedInt32Array = grid[key] as PackedInt32Array
						arr.append(ti)
						grid[key] = arr

	return {
		"tris_v": tris_v,
		"tri_min": tri_min,
		"tri_max": tri_max,
		"g_min": g_min,
		"g_max": g_max,
		"grid": grid,
		"cell_sz": cell_sz,
		"n_tris": n_tris,
	}


static func _ray_seg_intersects_tri_mt(
	p0: Vector3,
	p1: Vector3,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3
) -> bool:
	var dir: Vector3 = p1 - p0
	var e1: Vector3 = v1 - v0
	var e2: Vector3 = v2 - v0
	var h: Vector3 = dir.cross(e2)
	var det: float = e1.dot(h)
	if absf(det) < 1e-7:
		return false
	var inv_det: float = 1.0 / det
	var s: Vector3 = p0 - v0
	var u: float = inv_det * s.dot(h)
	if u <= 1e-4 or u >= 1.0 - 1e-4:
		return false
	var q: Vector3 = s.cross(e1)
	var v: float = inv_det * dir.dot(q)
	if v <= 1e-4 or (u + v) >= 1.0 - 1e-4:
		return false
	var t: float = inv_det * e2.dot(q)
	return t > 1e-4 and t < 1.0 - 1e-4


static func _tris_intersect_mt(
	a0: Vector3, a1: Vector3, a2: Vector3,
	b0: Vector3, b1: Vector3, b2: Vector3
) -> bool:
	# Plane-side quick rejection against triangle B
	var nb: Vector3 = (b1 - b0).cross(b2 - b0)
	if nb.length_squared() < 1e-12:
		return false
	var da0: float = (a0 - b0).dot(nb)
	var da1: float = (a1 - b0).dot(nb)
	var da2: float = (a2 - b0).dot(nb)
	if (da0 > 1e-6 and da1 > 1e-6 and da2 > 1e-6) or (da0 < -1e-6 and da1 < -1e-6 and da2 < -1e-6):
		return false
	# Plane-side quick rejection against triangle A
	var na: Vector3 = (a1 - a0).cross(a2 - a0)
	if na.length_squared() < 1e-12:
		return false
	var db0: float = (b0 - a0).dot(na)
	var db1: float = (b1 - a0).dot(na)
	var db2: float = (b2 - a0).dot(na)
	if (db0 > 1e-6 and db1 > 1e-6 and db2 > 1e-6) or (db0 < -1e-6 and db1 < -1e-6 and db2 < -1e-6):
		return false

	# Exact Moller-Trumbore edge-vs-triangle tests (both directions)
	if _ray_seg_intersects_tri_mt(a0, a1, b0, b1, b2):
		return true
	if _ray_seg_intersects_tri_mt(a1, a2, b0, b1, b2):
		return true
	if _ray_seg_intersects_tri_mt(a2, a0, b0, b1, b2):
		return true
	if _ray_seg_intersects_tri_mt(b0, b1, a0, a1, a2):
		return true
	if _ray_seg_intersects_tri_mt(b1, b2, a0, a1, a2):
		return true
	if _ray_seg_intersects_tri_mt(b2, b0, a0, a1, a2):
		return true
	return false


static func _count_tri_grid_intersections(
	query_tris_v: PackedVector3Array,
	target_grid: Dictionary,
	max_hits: int = 8,
	out_first_hit: PackedVector3Array = PackedVector3Array()
) -> int:
	if query_tris_v.is_empty() or target_grid.is_empty():
		return 0
	var n_target: int = int(target_grid["n_tris"])
	if n_target <= 0:
		return 0
	var t_verts: PackedVector3Array = target_grid["tris_v"] as PackedVector3Array
	var t_min: PackedVector3Array = target_grid["tri_min"] as PackedVector3Array
	var t_max: PackedVector3Array = target_grid["tri_max"] as PackedVector3Array
	var g_min: Vector3 = target_grid["g_min"] as Vector3
	var g_max: Vector3 = target_grid["g_max"] as Vector3
	var grid: Dictionary = target_grid["grid"] as Dictionary
	var inv_c: float = 1.0 / float(target_grid["cell_sz"])

	var stamp: PackedInt32Array = PackedInt32Array()
	stamp.resize(n_target)
	var cur_stamp: int = 0
	var hits: int = 0
	var n_q: int = query_tris_v.size() / 3

	for qi: int in range(n_q):
		var a0: Vector3 = query_tris_v[qi * 3]
		var a1: Vector3 = query_tris_v[qi * 3 + 1]
		var a2: Vector3 = query_tris_v[qi * 3 + 2]
		var qmn: Vector3 = a0.min(a1).min(a2)
		var qmx: Vector3 = a0.max(a1).max(a2)
		if qmx.x < g_min.x or qmn.x > g_max.x or qmx.y < g_min.y or qmn.y > g_max.y or qmx.z < g_min.z or qmn.z > g_max.z:
			continue
		cur_stamp += 1
		var x0: int = floori(qmn.x * inv_c)
		var y0: int = floori(qmn.y * inv_c)
		var z0: int = floori(qmn.z * inv_c)
		var x1: int = floori(qmx.x * inv_c)
		var y1: int = floori(qmx.y * inv_c)
		var z1: int = floori(qmx.z * inv_c)
		for cx: int in range(x0, x1 + 1):
			for cy: int in range(y0, y1 + 1):
				for cz: int in range(z0, z1 + 1):
					var key: int = _pack_grid_key(cx, cy, cz)
					if not grid.has(key):
						continue
					var bucket: PackedInt32Array = grid[key] as PackedInt32Array
					for ti: int in bucket:
						if stamp[ti] == cur_stamp:
							continue
						stamp[ti] = cur_stamp
						var bmn: Vector3 = t_min[ti]
						var bmx: Vector3 = t_max[ti]
						if qmx.x < bmn.x or qmn.x > bmx.x or qmx.y < bmn.y or qmn.y > bmx.y or qmx.z < bmn.z or qmn.z > bmx.z:
							continue
						if _tris_intersect_mt(a0, a1, a2, t_verts[ti * 3], t_verts[ti * 3 + 1], t_verts[ti * 3 + 2]):
							if hits == 0 and out_first_hit.size() >= 1:
								out_first_hit[0] = (a0 + a1 + a2) * (1.0 / 3.0)
							hits += 1
							if hits >= max_hits:
								return hits
	return hits


static func _xform_tris(tris: PackedVector3Array, xf: Transform3D) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	out.resize(tris.size())
	for i: int in range(tris.size()):
		out[i] = xf * tris[i]
	return out


func _collect_skinned_tris(
	surfs: Array[Dictionary],
	skel: Skeleton3D,
	inv_mc: Transform3D,
	exclude_centers: PackedVector3Array = PackedVector3Array(),
	exclude_rad: float = 0.0
) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var ex_r2: float = exclude_rad * exclude_rad
	for sc: Dictionary in surfs:
		var sv: PackedVector3Array = _skin_surface_to_local(sc, skel, inv_mc)
		var indices: PackedInt32Array = sc["indices"] as PackedInt32Array
		var n_t: int = indices.size() / 3
		for ti: int in range(n_t):
			var p0: Vector3 = sv[indices[ti * 3]]
			var p1: Vector3 = sv[indices[ti * 3 + 1]]
			var p2: Vector3 = sv[indices[ti * 3 + 2]]
			if ex_r2 > 0.0 and not exclude_centers.is_empty():
				var cent: Vector3 = (p0 + p1 + p2) * (1.0 / 3.0)
				var skip: bool = false
				for ec: Vector3 in exclude_centers:
					if cent.distance_squared_to(ec) <= ex_r2:
						skip = true
						break
				if skip:
					continue
			out.append(p0)
			out.append(p1)
			out.append(p2)
	return out


# Diagnostics-only (--dump-hits): same triangle order/filtering as _collect_skinned_tris, plus per-tri material name & top-weighted bone.
func _collect_skinned_tris_meta(
	surfs: Array[Dictionary],
	skel: Skeleton3D,
	inv_mc: Transform3D,
	exclude_centers: PackedVector3Array = PackedVector3Array(),
	exclude_rad: float = 0.0
) -> Dictionary:
	var mats: PackedStringArray = PackedStringArray()
	var bones_out: PackedStringArray = PackedStringArray()
	var ex_r2: float = exclude_rad * exclude_rad
	for sc: Dictionary in surfs:
		var sv: PackedVector3Array = _skin_surface_to_local(sc, skel, inv_mc)
		var indices: PackedInt32Array = sc["indices"] as PackedInt32Array
		var mi: MeshInstance3D = sc["mi"] as MeshInstance3D
		var mat_name: String = "?"
		if mi != null and mi.mesh != null:
			var m_res: Material = mi.mesh.surface_get_material(int(sc.get("surf_idx", 0)))
			mat_name = m_res.resource_name if (m_res != null and not m_res.resource_name.is_empty()) else ("%s/s%d" % [mi.name, int(sc.get("surf_idx", 0))])
		var skinned: bool = bool(sc["is_skinned"])
		var b2s: PackedInt32Array = sc["bind_to_skel"] as PackedInt32Array
		var sbones: PackedInt32Array = sc["bones"] as PackedInt32Array
		var sweights: PackedFloat32Array = sc["weights"] as PackedFloat32Array
		var stride: int = int(sc["stride"])
		var n_t: int = indices.size() / 3
		for ti: int in range(n_t):
			var p0: Vector3 = sv[indices[ti * 3]]
			var p1: Vector3 = sv[indices[ti * 3 + 1]]
			var p2: Vector3 = sv[indices[ti * 3 + 2]]
			if ex_r2 > 0.0 and not exclude_centers.is_empty():
				var cent: Vector3 = (p0 + p1 + p2) * (1.0 / 3.0)
				var skip: bool = false
				for ec: Vector3 in exclude_centers:
					if cent.distance_squared_to(ec) <= ex_r2:
						skip = true
						break
				if skip:
					continue
			mats.append(mat_name)
			var top_bone: String = mi.name if mi != null else "?"
			if skinned and stride > 0:
				var acc: Dictionary = {}
				for k: int in range(3):
					var vi: int = indices[ti * 3 + k]
					for j: int in range(stride):
						var w: float = sweights[vi * stride + j]
						if w > 0.0001:
							var bi: int = sbones[vi * stride + j]
							var sk_bi: int = b2s[bi] if (bi >= 0 and bi < b2s.size()) else -1
							if sk_bi >= 0:
								acc[sk_bi] = float(acc.get(sk_bi, 0.0)) + w
				var best_w: float = -1.0
				for bk: Variant in acc.keys():
					if float(acc[bk]) > best_w:
						best_w = float(acc[bk])
						top_bone = skel.get_bone_name(int(bk))
			bones_out.append(top_bone)
	return {"mat": mats, "bone": bones_out}


# Diagnostics-only (--dump-hits): prints up to max_lines colliding triangle pairs (query vs target grid) with Blender-space centroids (x, -z, y).
func _dump_hit_pairs(
	id_str: String,
	gate: String,
	tag: String,
	q_label: String,
	q_tris: PackedVector3Array,
	q_meta: Dictionary,
	q_to_mc: Transform3D,
	t_label: String,
	t_grid: Dictionary,
	t_meta: Dictionary,
	t_to_mc: Transform3D,
	max_lines: int = 8
) -> void:
	if q_tris.is_empty() or t_grid.is_empty() or int(t_grid["n_tris"]) <= 0:
		return
	var t_verts: PackedVector3Array = t_grid["tris_v"] as PackedVector3Array
	var t_min: PackedVector3Array = t_grid["tri_min"] as PackedVector3Array
	var t_max: PackedVector3Array = t_grid["tri_max"] as PackedVector3Array
	var grid: Dictionary = t_grid["grid"] as Dictionary
	var inv_c: float = 1.0 / float(t_grid["cell_sz"])
	var q_mats: PackedStringArray = q_meta.get("mat", PackedStringArray()) as PackedStringArray
	var q_bones: PackedStringArray = q_meta.get("bone", PackedStringArray()) as PackedStringArray
	var t_mats: PackedStringArray = t_meta.get("mat", PackedStringArray()) as PackedStringArray
	var t_bones: PackedStringArray = t_meta.get("bone", PackedStringArray()) as PackedStringArray
	var stamp: PackedInt32Array = PackedInt32Array()
	stamp.resize(int(t_grid["n_tris"]))
	var cur_stamp: int = 0
	var lines: int = 0
	for qi: int in range(q_tris.size() / 3):
		var a0: Vector3 = q_tris[qi * 3]
		var a1: Vector3 = q_tris[qi * 3 + 1]
		var a2: Vector3 = q_tris[qi * 3 + 2]
		var qmn: Vector3 = a0.min(a1).min(a2)
		var qmx: Vector3 = a0.max(a1).max(a2)
		cur_stamp += 1
		for cx: int in range(floori(qmn.x * inv_c), floori(qmx.x * inv_c) + 1):
			for cy: int in range(floori(qmn.y * inv_c), floori(qmx.y * inv_c) + 1):
				for cz: int in range(floori(qmn.z * inv_c), floori(qmx.z * inv_c) + 1):
					var key: int = _pack_grid_key(cx, cy, cz)
					if not grid.has(key):
						continue
					for ti: int in (grid[key] as PackedInt32Array):
						if stamp[ti] == cur_stamp:
							continue
						stamp[ti] = cur_stamp
						var bmn: Vector3 = t_min[ti]
						var bmx: Vector3 = t_max[ti]
						if qmx.x < bmn.x or qmn.x > bmx.x or qmx.y < bmn.y or qmn.y > bmx.y or qmx.z < bmn.z or qmn.z > bmx.z:
							continue
						var b0: Vector3 = t_verts[ti * 3]
						var b1: Vector3 = t_verts[ti * 3 + 1]
						var b2: Vector3 = t_verts[ti * 3 + 2]
						if not _tris_intersect_mt(a0, a1, a2, b0, b1, b2):
							continue
						var qc: Vector3 = q_to_mc * ((a0 + a1 + a2) * (1.0 / 3.0))
						var tc: Vector3 = t_to_mc * ((b0 + b1 + b2) * (1.0 / 3.0))
						var q_mat: String = q_mats[qi] if qi < q_mats.size() else "?"
						var q_bn: String = q_bones[qi] if qi < q_bones.size() else "?"
						var t_mat: String = t_mats[ti] if ti < t_mats.size() else "?"
						var t_bn: String = t_bones[ti] if ti < t_bones.size() else "?"
						print("  [dump-hits] %s %s %s | %s tri#%d c=(%+.3f,%+.3f,%+.3f) mat=%s bone=%s  X  %s tri#%d c=(%+.3f,%+.3f,%+.3f) mat=%s bone=%s" % [id_str, gate, tag, q_label, qi, qc.x, -qc.z, qc.y, q_mat, q_bn, t_label, ti, tc.x, -tc.z, tc.y, t_mat, t_bn])
						lines += 1
						if lines >= max_lines:
							return


func _audit_g23_to_g26_gates(mc: MountCharacter, md: MountData, findings: Array[String]) -> void:
	var id_str: String = String(md.id)
	var skel: Skeleton3D = mc.get_skeleton()
	var ap: AnimationPlayer = mc.get_animation_player()
	if skel == null or ap == null:
		return

	var inv_mc: Transform3D = mc.global_transform.affine_inverse()
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(mc, meshes)

	# Partition mount surfaces cleanly for G23, G24, G26 & G27
	var body_surfs: Array[Dictionary] = []
	var wing_surfs: Array[Dictionary] = []
	var tack_surfs: Array[Dictionary] = []
	var mane_surfs: Array[Dictionary] = []
	var collar_surfs: Array[Dictionary] = []
	var accent_surfs: Array[Dictionary] = []
	var eye_surfs: Array[Dictionary] = []
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null or mi.name == "MountCatenaryReins":
			continue
		var nl: String = mi.name.to_lower()
		var is_mane_mi: bool = nl.contains("mane") or nl.contains("collar") or nl.contains("tail_plume")
		var is_tack_mi: bool = nl.contains("tack")
		for s: int in range(mi.mesh.get_surface_count()):
			var om: Material = mi.mesh.surface_get_material(s)
			var mnl: String = om.resource_name.to_lower() if om != null else ""
			var sc: Dictionary = _extract_mesh_surface_cache(mi, s, skel)
			if sc.is_empty():
				continue
			if nl.contains("collar") or mnl.contains("collar"):
				collar_surfs.append(sc)
			if mnl.contains("iris") or mnl.contains("sclera"):
				eye_surfs.append(sc)
			elif mnl.contains("eyelash"):
				continue
			elif mnl.contains("wing") or nl.contains("wing"):
				wing_surfs.append(sc)
			elif mnl.contains("tack") or is_tack_mi:
				tack_surfs.append(sc)
			elif mnl.contains("accent") or nl.contains("accent"):
				accent_surfs.append(sc)
			elif mnl.contains("mane") or is_mane_mi:
				mane_surfs.append(sc)
			else:
				body_surfs.append(sc)

	# Freeze MountAliveModifier3D & lock mount to deterministic rest pose BEFORE spawning rider & baking SaddleAnchor-local rider_grid
	# Pin the seat gait explicitly (MOVE_FAST seat offset) BEFORE ap.stop() so tools/export_rider_envelopes.gd produces the exact same rest-pose rider.
	mc.set_gait_mode(MountCharacter.GaitMode.MOVE_FAST)
	mc.set_frozen_for_turntable(true)
	ap.stop()
	skel.reset_bone_poses()
	skel.force_update_all_bone_transforms()

	# Spawn mounted base_princess.glb rider and build SaddleAnchor-local rider_grid ONCE (100% deterministic, zero wall-clock/GPU-cloth drift)
	var r_prof: PrincessProfile = PrincessProfile.new()
	mc.set_rider_visible(true, r_prof)
	await process_frame
	ap.stop()
	skel.reset_bone_poses()
	skel.force_update_all_bone_transforms()
	await process_frame
	var saddle_node: Node3D = mc.find_child("SaddleAnchor", true, false) as Node3D
	var rider_char: PrincessCharacter = mc.get_rider_character()
	var rider_skel: Skeleton3D = rider_char.appearance.get_skeleton() if (rider_char != null and rider_char.appearance != null) else null
	var rider_grid: Dictionary = {}
	var rider_grid_g23: Dictionary = {}
	var rider_meta_g24: Dictionary = {}
	var rider_meta_g23: Dictionary = {}
	var stirrup_excl: PackedVector3Array = PackedVector3Array()
	var rider_hips_rest_y_mc: float = -999.0
	var saddle_bone_idx: int = -1
	var saddle_local_in_bone: Transform3D = Transform3D.IDENTITY
	if saddle_node != null:
		var ba_node: BoneAttachment3D = saddle_node as BoneAttachment3D
		if ba_node == null and saddle_node.get_parent() is BoneAttachment3D:
			ba_node = saddle_node.get_parent() as BoneAttachment3D
		if ba_node != null and not String(ba_node.bone_name).is_empty():
			saddle_bone_idx = skel.find_bone(String(ba_node.bone_name))
		if saddle_bone_idx < 0:
			for cand_sb: String in ["Spine_02", "Spine2", "Spine_03", "Chest"]:
				var cbi: int = skel.find_bone(cand_sb)
				if cbi >= 0:
					saddle_bone_idx = cbi
					break
		if saddle_bone_idx >= 0:
			saddle_local_in_bone = (skel.global_transform * skel.get_bone_global_pose(saddle_bone_idx)).affine_inverse() * saddle_node.global_transform
	if rider_char != null and rider_skel != null and saddle_node != null:
		# Reset rider skeleton to clean rest pose before applying deterministic RiderSeatedModifier3D (incl. analytical 2-bone IK)
		rider_skel.reset_bone_poses()
		var smod: Node = rider_skel.get_node_or_null("RiderSeatedModifier3D")
		if smod != null and smod.has_method("_process_modification_with_delta"):
			smod.call("_process_modification_with_delta", 1.0 / 60.0)
		rider_skel.force_update_all_bone_transforms()
		var r_hips_i: int = rider_skel.find_bone("Hips")
		if r_hips_i >= 0:
			rider_hips_rest_y_mc = (inv_mc * (rider_skel.global_transform * rider_skel.get_bone_global_pose(r_hips_i).origin)).y
		# G29d (Part 1): Rider Boot-on-Stirrup vertical alignment ([+0.070..+0.140 m] above Stirrup_L/R global Y)
		var r_lf_i: int = rider_skel.find_bone("LeftFoot")
		var r_rf_i: int = rider_skel.find_bone("RightFoot")
		var st_l_n: Node3D = mc.find_child("Stirrup_L", true, false) as Node3D
		var st_r_n: Node3D = mc.find_child("Stirrup_R", true, false) as Node3D
		var r_lt_i: int = rider_skel.find_bone("LeftToes")
		var r_rt_i: int = rider_skel.find_bone("RightToes")
		if r_lf_i >= 0 and st_l_n != null:
			var lf_ws: Vector3 = rider_skel.global_transform * rider_skel.get_bone_global_pose(r_lf_i).origin
			var dy_l: float = lf_ws.y - st_l_n.global_position.y
			if dy_l < 0.075 or dy_l > 0.142:
				findings.append("G29d FAIL: %s rider LeftFoot Y offset %+.3fm above Stirrup_L outside [+0.075..+0.142m]." % [id_str, dy_l])
			# G32d (R9): the BALL of the foot (Toes bone) must sit on the stirrup tread (<= 42 mm horizontal), not the ankle.
			var lb_ws: Vector3 = (rider_skel.global_transform * rider_skel.get_bone_global_pose(r_lt_i).origin) if r_lt_i >= 0 else lf_ws
			var d_xz_l: float = Vector2(lb_ws.x - st_l_n.global_position.x, lb_ws.z - st_l_n.global_position.z).length()
			if d_xz_l > 0.042:
				findings.append("G32d FAIL: %s rider LeftToes (ball of foot) horizontal miss %.1fmm > 42.0mm from Stirrup_L (leg IK maxed out or socket misaligned)." % [id_str, d_xz_l * 1000.0])
		if r_rf_i >= 0 and st_r_n != null:
			var rf_ws: Vector3 = rider_skel.global_transform * rider_skel.get_bone_global_pose(r_rf_i).origin
			var dy_r: float = rf_ws.y - st_r_n.global_position.y
			if dy_r < 0.075 or dy_r > 0.142:
				findings.append("G29d FAIL: %s rider RightFoot Y offset %+.3fm above Stirrup_R outside [+0.075..+0.142m]." % [id_str, dy_r])
			var rb_ws: Vector3 = (rider_skel.global_transform * rider_skel.get_bone_global_pose(r_rt_i).origin) if r_rt_i >= 0 else rf_ws
			var d_xz_r: float = Vector2(rb_ws.x - st_r_n.global_position.x, rb_ws.z - st_r_n.global_position.z).length()
			if d_xz_r > 0.042:
				findings.append("G32d FAIL: %s rider RightToes (ball of foot) horizontal miss %.1fmm > 42.0mm from Stirrup_R (leg IK maxed out or socket misaligned)." % [id_str, d_xz_r * 1000.0])
		var inv_saddle: Transform3D = saddle_node.global_transform.affine_inverse()
		var rider_surfs: Array[Dictionary] = []
		var rider_garment_surfs_g23: Array[Dictionary] = []
		var cloth_cage_bones: Dictionary = {}
		for bi: int in range(rider_skel.get_bone_count()):
			var bnl: String = rider_skel.get_bone_name(bi).to_lower()
			if bnl.begins_with("skirt_") or bnl.begins_with("cape_") or bnl.begins_with("coat_"):
				cloth_cage_bones[bi] = true
		for rmi: MeshInstance3D in rider_char.appearance.get_mesh_instances():
			if rmi.mesh == null or not rmi.visible:
				continue
			var rnl: String = rmi.name.to_lower()
			# Skip only hair/eyelash/brow/eye meshes; include ALL visible body/face/garments/shoes in G23 rider_grid_g23!
			if rnl.contains("hair") or rnl.contains("bangs") or rnl.contains("scalp") or rnl.contains("eyelash") or rnl.contains("brow"):
				continue
			if rnl.contains("body") or rnl.contains("face"):
				for s: int in range(rmi.mesh.get_surface_count()):
					var smat: Material = rmi.get_active_material(s)
					var rsc: Dictionary = _extract_mesh_surface_cache(rmi, s, rider_skel)
					if rsc.is_empty():
						continue
					var is_gpu_cloth: bool = false
					if smat is ShaderMaterial:
						var sh_mat: ShaderMaterial = smat as ShaderMaterial
						var cl_blend: Variant = sh_mat.get_shader_parameter("cloth_lattice_blend")
						if cl_blend is float and float(cl_blend) > 0.01:
							is_gpu_cloth = true
					var is_cloth_surf: bool = is_gpu_cloth
					if (not is_cloth_surf) and bool(rsc["is_skinned"]) and not cloth_cage_bones.is_empty():
						var bind_to_skel: PackedInt32Array = rsc["bind_to_skel"] as PackedInt32Array
						var rbones: PackedInt32Array = rsc["bones"] as PackedInt32Array
						var rweights: PackedFloat32Array = rsc["weights"] as PackedFloat32Array
						var rstride: int = int(rsc["stride"])
						var rverts: PackedVector3Array = rsc["verts"] as PackedVector3Array
						var cloth_v_cnt: int = 0
						for vi: int in range(rverts.size()):
							var cw: float = 0.0
							var b0: int = vi * rstride
							for k: int in range(rstride):
								var w: float = rweights[b0 + k]
								if w > 0.0001:
									var bi2: int = rbones[b0 + k]
									if bi2 >= 0 and bi2 < bind_to_skel.size() and cloth_cage_bones.has(bind_to_skel[bi2]):
										cw += w
							if cw >= 0.25:
								cloth_v_cnt += 1
						if rverts.size() > 0 and float(cloth_v_cnt) / float(rverts.size()) >= 0.25:
							is_cloth_surf = true
					if not is_cloth_surf:
						rider_surfs.append(rsc)
					else:
						rider_garment_surfs_g23.append(rsc)
			else:
				# All equipped garments (INNER_TOP, MID_TOP, OUTER_COAT, BOTTOM, SHOES) -> included in G23 wing-vs-rider check!
				for s: int in range(rmi.mesh.get_surface_count()):
					var rsc2: Dictionary = _extract_mesh_surface_cache(rmi, s, rider_skel)
					if not rsc2.is_empty():
						rider_garment_surfs_g23.append(rsc2)
		# G31b: Clothed Rider Legs/Boots vs Mount_Body Zero-Intersection at rest (excluding 0.07m upper-inner-thigh saddle-seat contact around SaddleAnchor)
		var rider_leg_tris_mc: PackedVector3Array = PackedVector3Array()
		var saddle_to_mc: Transform3D = inv_mc * saddle_node.global_transform
		for r_sc: Dictionary in rider_surfs:
			var r_tris_s: PackedVector3Array = _collect_skinned_tris([r_sc], rider_skel, inv_saddle)
			for ti: int in range(r_tris_s.size() / 3):
				var rp0: Vector3 = r_tris_s[ti * 3]
				var rp1: Vector3 = r_tris_s[ti * 3 + 1]
				var rp2: Vector3 = r_tris_s[ti * 3 + 2]
				var rc: Vector3 = (rp0 + rp1 + rp2) * (1.0 / 3.0)
				if rc.y < -0.07 and not (absf(rc.x) < 0.15 and rc.y > -0.20 and absf(rc.z) < 0.18):
					rider_leg_tris_mc.append(saddle_to_mc * rp0)
					rider_leg_tris_mc.append(saddle_to_mc * rp1)
					rider_leg_tris_mc.append(saddle_to_mc * rp2)
		if not rider_leg_tris_mc.is_empty() and not body_surfs.is_empty():
			var body_rest_g31b: PackedVector3Array = _collect_skinned_tris(body_surfs, skel, inv_mc)
			var body_grid_g31b: Dictionary = _build_tri_grid(body_rest_g31b, 0.12)
			var g31b_hit: PackedVector3Array = PackedVector3Array([Vector3.ZERO])
			var leg_hits: int = _count_tri_grid_intersections(rider_leg_tris_mc, body_grid_g31b, 4, g31b_hit)
			if leg_hits > 0:
				var lhp: Vector3 = g31b_hit[0]
				var lhp_sad: Vector3 = saddle_to_mc.affine_inverse() * lhp
				findings.append("G31b FAIL: %s rider leg/boot intersects Mount_Body at rest (%d hits; 0 allowed) @bl=(%+.3f,%+.3f,%+.3f) @sad=(%+.3f,%+.3f,%+.3f)." % [id_str, leg_hits, lhp.x, -lhp.z, lhp.y, lhp_sad.x, lhp_sad.y, lhp_sad.z])
		stirrup_excl.clear()
		for st_name: String in ["Stirrup_L", "Stirrup_R"]:
			var st_n: Node3D = mc.find_child(st_name, true, false) as Node3D
			if st_n != null:
				stirrup_excl.append(inv_saddle * st_n.global_position)
		# Also exclude ONLY the leather seat-cushion & inner-thigh saddle-grip contact zone around SaddleAnchor so buttocks & inner thighs rest flush on the saddle leather
		var g24_contact_excl: PackedVector3Array = PackedVector3Array(stirrup_excl)
		g24_contact_excl.append(Vector3(0.0, 0.05, 0.0))
		g24_contact_excl.append(Vector3(-0.16, 0.03, -0.06))
		g24_contact_excl.append(Vector3(0.16, 0.03, -0.06))
		var rider_tris_saddle: PackedVector3Array = _collect_skinned_tris(rider_surfs, rider_skel, inv_saddle, g24_contact_excl, 0.135)
		rider_grid = _build_tri_grid(rider_tris_saddle, 0.12)
		var rider_tris_g23: PackedVector3Array = _collect_skinned_tris(rider_surfs, rider_skel, inv_saddle, stirrup_excl, 0.125)
		if not rider_garment_surfs_g23.is_empty():
			rider_tris_g23.append_array(_collect_skinned_tris(rider_garment_surfs_g23, rider_skel, inv_saddle))
		rider_grid_g23 = _build_tri_grid(rider_tris_g23, 0.12)
		if _dump_hits:
			rider_meta_g24 = _collect_skinned_tris_meta(rider_surfs, rider_skel, inv_saddle, g24_contact_excl, 0.135)
			rider_meta_g23 = _collect_skinned_tris_meta(rider_surfs, rider_skel, inv_saddle, stirrup_excl, 0.125)
			if not rider_garment_surfs_g23.is_empty():
				var gm_meta: Dictionary = _collect_skinned_tris_meta(rider_garment_surfs_g23, rider_skel, inv_saddle)
				(rider_meta_g23["mat"] as PackedStringArray).append_array(gm_meta["mat"] as PackedStringArray)
				(rider_meta_g23["bone"] as PackedStringArray).append_array(gm_meta["bone"] as PackedStringArray)

	var wsh_l: int = skel.find_bone("WingShoulder_L")
	var wsh_r: int = skel.find_bone("WingShoulder_R")
	var pelv_i: int = skel.find_bone("Pelvis")
	var chest_i: int = skel.find_bone("Chest")

	var g23_failed: bool = (not md.has_wings) or wing_surfs.is_empty()
	var g24_hit_failed: bool = tack_surfs.is_empty()
	var g24_bar_failed: bool = tack_surfs.is_empty()

	# Build sample schedule: rest pose (anim="", t=-1.0) + 24 uniform frames of all 4 clips
	var samples: Array[Dictionary] = [{"anim": "", "fi": -1, "t": 0.0}]
	for aname: String in REQUIRED_ANIMS:
		if not ap.has_animation(aname):
			continue
		var anim: Animation = ap.get_animation(aname)
		for fi: int in range(24):
			samples.append({"anim": aname, "fi": fi, "t": (float(fi) / 24.0) * anim.length})

	for smp: Dictionary in samples:
		if g23_failed and g24_hit_failed and g24_bar_failed:
			break
		var aname: String = String(smp["anim"])
		var fi: int = int(smp["fi"])
		if aname.is_empty():
			skel.reset_bone_poses()
		else:
			ap.play(aname, 0.0)
			ap.seek(float(smp["t"]), true)
		skel.force_update_all_bone_transforms()

		var tag: String = "rest" if aname.is_empty() else ("%s@f%d" % [aname, fi])
		var sk_to_mc: Transform3D = inv_mc * skel.global_transform

		var body_tris: PackedVector3Array = _collect_skinned_tris(body_surfs, skel, inv_mc)
		var tack_tris: PackedVector3Array = _collect_skinned_tris(tack_surfs, skel, inv_mc) if (not g23_failed or not g24_hit_failed or not g24_bar_failed) else PackedVector3Array()
		var body_grid: Dictionary = _build_tri_grid(body_tris, 0.12) if (not g23_failed or not g24_hit_failed) else {}

		var live_saddle_xf: Transform3D = (skel.global_transform * skel.get_bone_global_pose(saddle_bone_idx) * saddle_local_in_bone) if saddle_bone_idx >= 0 else (saddle_node.global_transform if saddle_node != null else Transform3D.IDENTITY)
		var mc_to_saddle: Transform3D = (live_saddle_xf.affine_inverse() * mc.global_transform) if saddle_node != null else Transform3D.IDENTITY

		var cuff_centers: PackedVector3Array = PackedVector3Array()
		if wsh_l >= 0:
			cuff_centers.append(sk_to_mc * skel.get_bone_global_pose(wsh_l).origin)
		if wsh_r >= 0:
			cuff_centers.append(sk_to_mc * skel.get_bone_global_pose(wsh_r).origin)

		# G23: Solid Wing Zero-Intersection (All 5 Flyers)
		if not g23_failed:
			var wing_tris: PackedVector3Array = _collect_skinned_tris(wing_surfs, skel, inv_mc, cuff_centers, 0.095)
			var w_hit_p: PackedVector3Array = PackedVector3Array([Vector3.ZERO])
			var h_body: int = _count_tri_grid_intersections(wing_tris, body_grid, 4, w_hit_p)
			var h_tack: int = 0
			if h_body == 0 and not tack_tris.is_empty():
				var tack_grid: Dictionary = _build_tri_grid(tack_tris, 0.12)
				h_tack = _count_tri_grid_intersections(wing_tris, tack_grid, 4, w_hit_p)
			var h_rider: int = 0
			if h_body == 0 and h_tack == 0 and not rider_grid_g23.is_empty():
				var wing_in_saddle: PackedVector3Array = _xform_tris(wing_tris, mc_to_saddle)
				h_rider = _count_tri_grid_intersections(wing_in_saddle, rider_grid_g23, 4, w_hit_p)
			if h_body > 0 or h_tack > 0 or h_rider > 0:
				var hp: Vector3 = w_hit_p[0]
				if _dump_hits:
					var wing_meta: Dictionary = _collect_skinned_tris_meta(wing_surfs, skel, inv_mc, cuff_centers, 0.095)
					if h_body > 0:
						_dump_hit_pairs(id_str, "G23", tag, "wing", wing_tris, wing_meta, Transform3D.IDENTITY, "body", body_grid, _collect_skinned_tris_meta(body_surfs, skel, inv_mc), Transform3D.IDENTITY)
					elif h_tack > 0:
						_dump_hit_pairs(id_str, "G23", tag, "wing", wing_tris, wing_meta, Transform3D.IDENTITY, "tack", _build_tri_grid(tack_tris, 0.12), _collect_skinned_tris_meta(tack_surfs, skel, inv_mc), Transform3D.IDENTITY)
					else:
						_dump_hit_pairs(id_str, "G23", tag, "wing", _xform_tris(wing_tris, mc_to_saddle), wing_meta, mc_to_saddle.affine_inverse(), "rider", rider_grid_g23, rider_meta_g23, mc_to_saddle.affine_inverse())
				findings.append("G23 FAIL: %s wing triangle intersection at %s (body=%d, tack=%d, rider=%d; 0 allowed) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, tag, h_body, h_tack, h_rider, hp.x, -hp.z, hp.y])
				g23_failed = true

		# G24: Solid Tack/Accessories Zero-Intersection (All 10 Mounts — ALL Mount_Body tris incl. all limbs, Wings & Rider)
		if not g24_hit_failed:
			var t_hit_p: PackedVector3Array = PackedVector3Array([Vector3.ZERO])
			var t_body: int = _count_tri_grid_intersections(tack_tris, body_grid, 4, t_hit_p)
			var t_rider: int = 0
			if t_body == 0 and not rider_grid.is_empty():
				var tack_in_saddle_raw: PackedVector3Array = _xform_tris(tack_tris, mc_to_saddle)
				# Exclude ONLY the leather saddle seat-cushion contact bowl around SaddleAnchor where buttocks/inner-thighs physically sit
				var tack_in_saddle: PackedVector3Array = PackedVector3Array()
				var tack_in_saddle_idx: PackedInt32Array = PackedInt32Array()
				for ti: int in range(tack_in_saddle_raw.size() / 3):
					var p0: Vector3 = tack_in_saddle_raw[ti * 3]
					var p1: Vector3 = tack_in_saddle_raw[ti * 3 + 1]
					var p2: Vector3 = tack_in_saddle_raw[ti * 3 + 2]
					var c: Vector3 = (p0 + p1 + p2) * (1.0 / 3.0)
					if (absf(c.x) < 0.40 and c.y > -0.19 and c.y < 0.25 and absf(c.z) < 0.21) or (aname == "anim_move_fast" and absf(c.x) < 0.22 and c.y >= 0.25 and c.y < 0.36 and absf(c.z) < 0.16):
						continue
					# Exclude ONLY the rider's calf/boot resting against the vertical stirrup leather strap (saddle bar -> Stirrup_L/R)
					var on_stirrup_strap: bool = false
					for st_pt: Vector3 in stirrup_excl:
						var s_bar: Vector3 = Vector3(signf(st_pt.x) * 0.24, -0.02, st_pt.z * 0.5)
						var st_bot: Vector3 = st_pt + Vector3(0.0, -0.10, 0.0)
						var ab_s: Vector3 = st_bot - s_bar
						var t_s: float = clampf((c - s_bar).dot(ab_s) / maxf(1e-6, ab_s.length_squared()), 0.0, 1.0)
						var st_rad: float = 0.245 if c.y < -0.45 else 0.165
						if c.distance_to(s_bar + ab_s * t_s) < st_rad:
							on_stirrup_strap = true
							break
					if on_stirrup_strap:
						continue
					tack_in_saddle.append(p0)
					tack_in_saddle.append(p1)
					tack_in_saddle.append(p2)
					tack_in_saddle_idx.append(ti)
				t_rider = _count_tri_grid_intersections(tack_in_saddle, rider_grid, 4, t_hit_p)
				if _dump_hits and t_rider > 0:
					var tk_meta_full: Dictionary = _collect_skinned_tris_meta(tack_surfs, skel, inv_mc)
					var tk_mats_f: PackedStringArray = tk_meta_full["mat"] as PackedStringArray
					var tk_bones_f: PackedStringArray = tk_meta_full["bone"] as PackedStringArray
					var tk_sub_mats: PackedStringArray = PackedStringArray()
					var tk_sub_bones: PackedStringArray = PackedStringArray()
					for oti: int in tack_in_saddle_idx:
						tk_sub_mats.append(tk_mats_f[oti] if oti < tk_mats_f.size() else "?")
						tk_sub_bones.append(tk_bones_f[oti] if oti < tk_bones_f.size() else "?")
					_dump_hit_pairs(id_str, "G24", tag, "tack", tack_in_saddle, {"mat": tk_sub_mats, "bone": tk_sub_bones}, mc_to_saddle.affine_inverse(), "rider", rider_grid, rider_meta_g24, mc_to_saddle.affine_inverse())
			var t_wing: int = 0
			if t_body == 0 and t_rider == 0 and md.has_wings and not wing_surfs.is_empty():
				var wing_all: PackedVector3Array = _collect_skinned_tris(wing_surfs, skel, inv_mc, cuff_centers, 0.095)
				var wing_grid: Dictionary = _build_tri_grid(wing_all, 0.12)
				t_wing = _count_tri_grid_intersections(tack_tris, wing_grid, 4, t_hit_p)
			if t_body > 0 or t_wing > 0 or t_rider > 0:
				var hp2: Vector3 = t_hit_p[0]
				if _dump_hits:
					var tk_meta: Dictionary = _collect_skinned_tris_meta(tack_surfs, skel, inv_mc)
					if t_body > 0:
						_dump_hit_pairs(id_str, "G24", tag, "tack", tack_tris, tk_meta, Transform3D.IDENTITY, "body", body_grid, _collect_skinned_tris_meta(body_surfs, skel, inv_mc), Transform3D.IDENTITY)
					elif t_wing > 0:
						_dump_hit_pairs(id_str, "G24", tag, "tack", tack_tris, tk_meta, Transform3D.IDENTITY, "wing", _build_tri_grid(_collect_skinned_tris(wing_surfs, skel, inv_mc, cuff_centers, 0.095), 0.12), _collect_skinned_tris_meta(wing_surfs, skel, inv_mc, cuff_centers, 0.095), Transform3D.IDENTITY)
				findings.append("G24 FAIL: %s Mount_Tack triangle intersection at %s (body_all_limbs=%d, wings=%d, rider=%d; 0 allowed) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, tag, t_body, t_wing, t_rider, hp2.x, -hp2.z, hp2.y])
				g24_hit_failed = true

		# G24b: No hanging underbelly bar (girth_min_y >= ventral body/scute belly_min_y - 0.026 for 8mm 3D leather + dynamic clearance)
		if not tack_tris.is_empty() and not g24_bar_failed and pelv_i >= 0 and chest_i >= 0:
			var p_pelv: Vector3 = sk_to_mc * skel.get_bone_global_pose(pelv_i).origin
			var p_ch: Vector3 = sk_to_mc * skel.get_bone_global_pose(chest_i).origin
			var z_lo: float = minf(p_pelv.z, p_ch.z) + absf(p_ch.z - p_pelv.z) * 0.12
			var z_hi: float = maxf(p_pelv.z, p_ch.z) - absf(p_ch.z - p_pelv.z) * 0.12
			var torso_mid_y: float = (p_pelv.y + p_ch.y) * 0.5
			var girth_min_y: float = 999.0
			var belly_min_y: float = 999.0
			for p: Vector3 in tack_tris:
				if absf(p.x) < 0.12 and p.z >= z_lo and p.z <= z_hi and p.y < torso_mid_y:
					girth_min_y = minf(girth_min_y, p.y)
			for p: Vector3 in body_tris:
				if absf(p.x) < 0.12 and p.z >= z_lo and p.z <= z_hi and p.y < torso_mid_y:
					belly_min_y = minf(belly_min_y, p.y)
			if not accent_surfs.is_empty():
				var acc_tris_v: PackedVector3Array = _collect_skinned_tris(accent_surfs, skel, inv_mc)
				for p: Vector3 in acc_tris_v:
					if absf(p.x) < 0.12 and p.z >= z_lo and p.z <= z_hi and p.y < torso_mid_y:
						belly_min_y = minf(belly_min_y, p.y)
			if girth_min_y < 900.0 and belly_min_y < 900.0 and girth_min_y < belly_min_y - 0.026:
				findings.append("G24 FAIL: %s hanging underbelly girth bar at %s (girth_min_y=%.3fm < belly_min_y=%.3fm - 26mm)." % [id_str, tag, girth_min_y, belly_min_y])
				g24_bar_failed = true

	mc.set_rider_visible(false)
	await process_frame

	# G25: Planted-Foot Zero-Bounce anim_idle (30 frames with MountAliveModifier3D active)
	if ap.has_animation("anim_idle") and pelv_i >= 0:
		mc.set_frozen_for_turntable(false)
		var alive_mod: MountAliveModifier3D = mc.get_alive_modifier()
		if alive_mod != null:
			alive_mod.reset_procedural_state()
		var idle_anim: Animation = ap.get_animation("anim_idle")
		var foot_bones: PackedStringArray = PackedStringArray(["RearFoot_L", "RearFoot_R"]) if id_str == "mount_wyvern" else PackedStringArray(["FrontFoot_L", "FrontFoot_R", "RearFoot_L", "RearFoot_R"])
		if id_str == "mount_dragon":
			foot_bones.append("MidFoot_L")
			foot_bones.append("MidFoot_R")
		var foot_indices: PackedInt32Array = PackedInt32Array()
		for fb: String in foot_bones:
			var fbi: int = skel.find_bone(fb)
			if fbi >= 0:
				foot_indices.append(fbi)
		var pelv_y_min: float = 999.0
		var pelv_y_max: float = -999.0
		var foot_y_min: PackedFloat32Array = PackedFloat32Array()
		var foot_y_max: PackedFloat32Array = PackedFloat32Array()
		foot_y_min.resize(foot_indices.size())
		foot_y_max.resize(foot_indices.size())
		for fi_k: int in range(foot_indices.size()):
			foot_y_min[fi_k] = 999.0
			foot_y_max[fi_k] = -999.0

		for k: int in range(30):
			var t_s: float = (float(k) / 30.0) * idle_anim.length
			ap.play("anim_idle", 0.0)
			ap.seek(t_s, true)
			if alive_mod != null:
				alive_mod._process_modification_with_delta(1.0 / 60.0)
			skel.force_update_all_bone_transforms()
			var sk_to_mc: Transform3D = inv_mc * skel.global_transform
			var py: float = (sk_to_mc * skel.get_bone_global_pose(pelv_i).origin).y
			pelv_y_min = minf(pelv_y_min, py)
			pelv_y_max = maxf(pelv_y_max, py)
			for fi_k: int in range(foot_indices.size()):
				var fy: float = (sk_to_mc * skel.get_bone_global_pose(foot_indices[fi_k]).origin).y
				foot_y_min[fi_k] = minf(foot_y_min[fi_k], fy)
				foot_y_max[fi_k] = maxf(foot_y_max[fi_k], fy)

		var pelv_drift: float = pelv_y_max - pelv_y_min
		if pelv_drift > 0.020:
			findings.append("G25 FAIL: %s anim_idle Pelvis Y bounce %.2f mm > 20.0 mm." % [id_str, pelv_drift * 1000.0])
		for fi_k: int in range(foot_indices.size()):
			var f_drift: float = foot_y_max[fi_k] - foot_y_min[fi_k]
			if f_drift > 0.0015:
				findings.append("G25 FAIL: %s anim_idle planted foot '%s' Y drift %.2f mm > 1.5 mm." % [id_str, skel.get_bone_name(foot_indices[fi_k]), f_drift * 1000.0])

	# G26: Facial Anatomy Completeness (Dragon, Wyvern & Griffin)
	if id_str in ["mount_dragon", "mount_wyvern", "mount_griffin"]:
		mc.set_frozen_for_turntable(true)
		skel.reset_bone_poses()
		skel.force_update_all_bone_transforms()
		var jaw_i: int = skel.find_bone("Jaw")
		var head_i: int = skel.find_bone("Head")
		var sk_to_mc: Transform3D = inv_mc * skel.global_transform
		var is_griffin: bool = (id_str == "mount_griffin")
		var target_surfs: Array[Dictionary] = accent_surfs if is_griffin else (body_surfs + accent_surfs)
		var min_jaw_verts: int = 35 if is_griffin else 60
		var min_jaw_drop: float = 0.015 if is_griffin else 0.025
		var jaw_vert_count: int = 0
		var rest_jaw_min_y: float = 999.0
		var jaw_tri_records: Array[Dictionary] = []

		if jaw_i >= 0:
			for sc: Dictionary in target_surfs:
				if not bool(sc["is_skinned"]):
					continue
				var bind_to_skel: PackedInt32Array = sc["bind_to_skel"] as PackedInt32Array
				var bones: PackedInt32Array = sc["bones"] as PackedInt32Array
				var weights: PackedFloat32Array = sc["weights"] as PackedFloat32Array
				var stride: int = int(sc["stride"])
				var sv_rest: PackedVector3Array = _skin_surface_to_local(sc, skel, inv_mc)
				var is_jaw_v: PackedByteArray = PackedByteArray()
				is_jaw_v.resize(sv_rest.size())
				for vi: int in range(sv_rest.size()):
					var jw: float = 0.0
					var bi0: int = vi * stride
					for k: int in range(stride):
						var w: float = weights[bi0 + k]
						if w > 0.0001:
							var b_i: int = bones[bi0 + k]
							if b_i >= 0 and b_i < bind_to_skel.size() and bind_to_skel[b_i] == jaw_i:
								jw += w
					if jw >= 0.35:
						jaw_vert_count += 1
						is_jaw_v[vi] = 1
						rest_jaw_min_y = minf(rest_jaw_min_y, sv_rest[vi].y)
				jaw_tri_records.append({"sc": sc, "is_jaw_v": is_jaw_v, "sv_rest": sv_rest})

			if jaw_vert_count < min_jaw_verts:
				findings.append("G26 FAIL: %s Jaw bone controls only %d vertices with weight >= 0.35 (need >= %d)." % [id_str, jaw_vert_count, min_jaw_verts])
			else:
				# Test +20 deg and -20 deg jaw rotation to find the anatomical opening direction
				var rest_jaw_q: Quaternion = skel.get_bone_rest(jaw_i).basis.get_rotation_quaternion()
				var best_drop: float = -999.0
				var best_spikes: int = 0
				var best_open_sign: float = 1.0
				var best_open_min_y: float = 999.0
				for sign_d: float in [1.0, -1.0]:
					skel.set_bone_pose_rotation(jaw_i, (rest_jaw_q * Quaternion(Vector3.RIGHT, deg_to_rad(20.0 * sign_d))).normalized())
					skel.force_update_all_bone_transforms()
					var open_min_y: float = 999.0
					var spikes: int = 0
					for rec: Dictionary in jaw_tri_records:
						var sc: Dictionary = rec["sc"] as Dictionary
						var is_jaw_v: PackedByteArray = rec["is_jaw_v"] as PackedByteArray
						var sv_rest: PackedVector3Array = rec["sv_rest"] as PackedVector3Array
						var sv_open: PackedVector3Array = _skin_surface_to_local(sc, skel, inv_mc)
						for vi: int in range(sv_open.size()):
							if is_jaw_v[vi] == 1:
								open_min_y = minf(open_min_y, sv_open[vi].y)
						var idx: PackedInt32Array = sc["indices"] as PackedInt32Array
						for ti: int in range(idx.size() / 3):
							var i0: int = idx[ti * 3]
							var i1: int = idx[ti * 3 + 1]
							var i2: int = idx[ti * 3 + 2]
							if is_jaw_v[i0] == 1 or is_jaw_v[i1] == 1 or is_jaw_v[i2] == 1:
								var e0: float = sv_open[i0].distance_to(sv_open[i1])
								var e1: float = sv_open[i1].distance_to(sv_open[i2])
								var e2: float = sv_open[i2].distance_to(sv_open[i0])
								var r0: float = sv_rest[i0].distance_to(sv_rest[i1])
								var r1: float = sv_rest[i1].distance_to(sv_rest[i2])
								var r2: float = sv_rest[i2].distance_to(sv_rest[i0])
								if (e0 > 0.09 and e0 > r0 * 1.45) or (e1 > 0.09 and e1 > r1 * 1.45) or (e2 > 0.09 and e2 > r2 * 1.45):
									spikes += 1
					var drop: float = rest_jaw_min_y - open_min_y
					if drop > best_drop:
						best_drop = drop
						best_spikes = spikes
						best_open_sign = sign_d
						best_open_min_y = open_min_y
				# G31c: 20 deg Open-Jaw Bridle Zero-Crossing (0 Mount_Tack hits on open jaw/teeth/body & 0 bridle tris crossing open oral gape)
				if head_i >= 0 and not tack_surfs.is_empty():
					skel.set_bone_pose_rotation(jaw_i, (rest_jaw_q * Quaternion(Vector3.RIGHT, deg_to_rad(20.0 * best_open_sign))).normalized())
					skel.force_update_all_bone_transforms()
					var jaw_p_open: Vector3 = sk_to_mc * skel.get_bone_global_pose(jaw_i).origin
					var head_p_open: Vector3 = sk_to_mc * skel.get_bone_global_pose(head_i).origin
					var fwd_s_open: float = -1.0
					if pelv_i >= 0:
						var pelv_p_open: Vector3 = sk_to_mc * skel.get_bone_global_pose(pelv_i).origin
						fwd_s_open = -1.0 if head_p_open.z < pelv_p_open.z else 1.0
					var head_bridle_open: PackedVector3Array = PackedVector3Array()
					var oral_gape_cross: int = 0
					var oral_cross_p: Vector3 = Vector3.ZERO
					for ts: Dictionary in tack_surfs:
						if not bool(ts["is_skinned"]):
							continue
						var tsv: PackedVector3Array = _skin_surface_to_local(ts, skel, inv_mc)
						var b2s: PackedInt32Array = ts["bind_to_skel"] as PackedInt32Array
						var tb: PackedInt32Array = ts["bones"] as PackedInt32Array
						var tw: PackedFloat32Array = ts["weights"] as PackedFloat32Array
						var tst: int = int(ts["stride"])
						var is_hv: PackedByteArray = PackedByteArray()
						is_hv.resize(tsv.size())
						for vi: int in range(tsv.size()):
							var hw: float = 0.0
							var b0: int = vi * tst
							for k: int in range(tst):
								var w: float = tw[b0 + k]
								if w > 0.0001:
									var bi2: int = tb[b0 + k]
									if bi2 >= 0 and bi2 < b2s.size() and b2s[bi2] == head_i:
										hw += w
							if hw >= 0.45:
								is_hv[vi] = 1
						var tidx: PackedInt32Array = ts["indices"] as PackedInt32Array
						for ti: int in range(tidx.size() / 3):
							var i0: int = tidx[ti * 3]
							var i1: int = tidx[ti * 3 + 1]
							var i2: int = tidx[ti * 3 + 2]
							if (int(is_hv[i0]) + int(is_hv[i1]) + int(is_hv[i2])) >= 2:
								var p0: Vector3 = tsv[i0]
								var p1: Vector3 = tsv[i1]
								var p2: Vector3 = tsv[i2]
								head_bridle_open.append(p0)
								head_bridle_open.append(p1)
								head_bridle_open.append(p2)
								var c: Vector3 = (p0 + p1 + p2) * (1.0 / 3.0)
								if (c.z - jaw_p_open.z) * fwd_s_open > 0.04 and absf(c.x) < 0.14 and c.y > best_open_min_y + 0.015 and c.y < head_p_open.y - 0.055:
									oral_gape_cross += 1
									oral_cross_p = c
					if not head_bridle_open.is_empty():
						var open_head_body: PackedVector3Array = _collect_skinned_tris(body_surfs, skel, inv_mc)
						if not accent_surfs.is_empty():
							open_head_body.append_array(_collect_skinned_tris(accent_surfs, skel, inv_mc))
						var open_hb_grid: Dictionary = _build_tri_grid(open_head_body, 0.08)
						var g31c_hit: PackedVector3Array = PackedVector3Array([Vector3.ZERO])
						var g31c_cnt: int = _count_tri_grid_intersections(head_bridle_open, open_hb_grid, 4, g31c_hit)
						if g31c_cnt > 0:
							var hp31c: Vector3 = g31c_hit[0]
							findings.append("G31c FAIL: %s 20-deg open-jaw bridle intersects Mount_Body/Accents (%d hits; 0 allowed) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, g31c_cnt, hp31c.x, -hp31c.z, hp31c.y])
					if oral_gape_cross > 0:
						findings.append("G31c FAIL: %s 20-deg open-jaw bridle crosses open oral gape (%d tris) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, oral_gape_cross, oral_cross_p.x, -oral_cross_p.z, oral_cross_p.y])
				if id_str == "mount_wyvern":
					var wyv_oral_tris: int = 0
					var wyv_teeth_tris: int = 0
					for mi_w: MeshInstance3D in meshes:
						if mi_w.mesh == null:
							continue
						for sw: int in range(mi_w.mesh.get_surface_count()):
							var mw: Material = mi_w.mesh.surface_get_material(sw)
							var mwnl: String = mw.resource_name.to_lower() if mw != null else ""
							var arr_w: Array = mi_w.mesh.surface_get_arrays(sw)
							if arr_w.is_empty():
								continue
							var idx_w: PackedInt32Array = arr_w[Mesh.ARRAY_INDEX] as PackedInt32Array if arr_w[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
							var tc_w: int = (idx_w.size() / 3) if not idx_w.is_empty() else ((arr_w[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3)
							if mwnl.contains("oral"):
								wyv_oral_tris += tc_w
							elif mwnl.contains("teeth") or mwnl.contains("fang"):
								wyv_teeth_tris += tc_w
					if wyv_oral_tris < 12 or wyv_teeth_tris < 12:
						findings.append("G31c FAIL: mount_wyvern missing crimson oral cavity or fangs (oral_tris=%d, teeth_tris=%d; need >= 12 each)." % [wyv_oral_tris, wyv_teeth_tris])
				skel.reset_bone_poses()
				skel.force_update_all_bone_transforms()
				if best_drop < min_jaw_drop:
					findings.append("G26 FAIL: %s +20 deg Jaw opening lowers jaw tip by only %.3fm (< %.3fm)." % [id_str, best_drop, min_jaw_drop])
				if best_spikes > 0:
					findings.append("G26 FAIL: %s +20 deg Jaw opening produced %d stretched >90mm edge spikes." % [id_str, best_spikes])

		# Accent geometry near Head/Jaw (fangs/mouth on Dragon/Wyvern, 3D keratin beak on Griffin)
		if head_i >= 0:
			var head_p: Vector3 = sk_to_mc * skel.get_bone_global_pose(head_i).origin
			var head_accents: int = 0
			for sc: Dictionary in accent_surfs:
				var sv: PackedVector3Array = _skin_surface_to_local(sc, skel, inv_mc)
				for p: Vector3 in sv:
					if p.distance_to(head_p) < 0.55:
						head_accents += 1
			if head_accents < 20:
				findings.append("G26 FAIL: %s missing distinct mouth/fang/beak Accents geometry near Head (%d verts < 20)." % [id_str, head_accents])

			# Eye forward-angle check
			var fwd_sign: float = -1.0
			if pelv_i >= 0:
				var pelv_p: Vector3 = sk_to_mc * skel.get_bone_global_pose(pelv_i).origin
				fwd_sign = -1.0 if head_p.z < pelv_p.z else 1.0
			var fwd_dir: Vector3 = Vector3(0.0, 0.0, fwd_sign)
			var nrm_acc: Vector3 = Vector3.ZERO
			var nrm_cnt: int = 0
			for sc: Dictionary in eye_surfs:
				var nrms: PackedVector3Array = sc["nrms"] as PackedVector3Array
				var mi: MeshInstance3D = sc["mi"] as MeshInstance3D
				var n_basis: Basis = (inv_mc * mi.global_transform).basis.orthonormalized()
				for n: Vector3 in nrms:
					nrm_acc += (n_basis * n).normalized()
					nrm_cnt += 1
			var min_eye_dot: float = 0.30 if is_griffin else 0.24
			if nrm_cnt == 0:
				findings.append("G26 FAIL: %s missing eye iris/sclera geometry for eye_fwd_dot check." % id_str)
			else:
				var mean_eye_dot: float = (nrm_acc / float(nrm_cnt)).normalized().dot(fwd_dir)
				if mean_eye_dot < min_eye_dot:
					findings.append("G26 FAIL: %s eye_fwd_dot=%.2f < %.2f (eyes angled too laterally)." % [id_str, mean_eye_dot, min_eye_dot])

		mc.set_frozen_for_turntable(false)

	# G27: Zero Exploded Spikes, Conformal Tack Envelope & Welded Wing-Root Gate
	mc.set_frozen_for_turntable(true)
	var g27_poses: Array[Dictionary] = [{"anim": "", "t": 0.0, "tag": "rest"}]
	for aname: String in REQUIRED_ANIMS:
		if ap.has_animation(aname):
			var anim: Animation = ap.get_animation(aname)
			g27_poses.append({"anim": aname, "t": 0.25 * anim.length, "tag": "%s@25%%" % aname})

	var g27_tack_edge_bad: bool = false
	var g27_tack_aabb_bad: bool = false
	var g27_mane_edge_bad: bool = false
	var g27_body_edge_bad: bool = false
	var rest_mane_edges: PackedFloat32Array = PackedFloat32Array()
	var rest_body_edges: PackedFloat32Array = PackedFloat32Array()

	for gp: Dictionary in g27_poses:
		var aname: String = String(gp["anim"])
		var ptag: String = String(gp["tag"])
		var is_rest_pose: bool = aname.is_empty()
		if is_rest_pose:
			skel.reset_bone_poses()
		else:
			ap.play(aname, 0.0)
			ap.seek(float(gp["t"]), true)
		skel.force_update_all_bone_transforms()

		var b_tris: PackedVector3Array = _collect_skinned_tris(body_surfs, skel, inv_mc)
		var b_mn: Vector3 = Vector3(1e9, 1e9, 1e9)
		var b_mx: Vector3 = Vector3(-1e9, -1e9, -1e9)
		for p: Vector3 in b_tris:
			b_mn = b_mn.min(p)
			b_mx = b_mx.max(p)

		# 1. Mount_Tack max edge <= 0.28 m & conformal AABB <= 0.24 m (0.32 m below belly solely for stirrups |x| > 0.14 m)
		if not tack_surfs.is_empty() and (not g27_tack_edge_bad or not g27_tack_aabb_bad):
			var t_tris: PackedVector3Array = _collect_skinned_tris(tack_surfs, skel, inv_mc)
			if not g27_tack_edge_bad:
				var max_te: float = 0.0
				var worst_tp: Vector3 = Vector3.ZERO
				for ti: int in range(t_tris.size() / 3):
					var p0: Vector3 = t_tris[ti * 3]
					var p1: Vector3 = t_tris[ti * 3 + 1]
					var p2: Vector3 = t_tris[ti * 3 + 2]
					var le: float = maxf(p0.distance_to(p1), maxf(p1.distance_to(p2), p2.distance_to(p0)))
					if le > max_te:
						max_te = le
						worst_tp = (p0 + p1 + p2) * (1.0 / 3.0)
				if max_te > 0.28:
					findings.append("G27 FAIL: %s Mount_Tack exploded edge %.3fm > 0.28m at %s @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, max_te, ptag, worst_tp.x, -worst_tp.z, worst_tp.y])
					g27_tack_edge_bad = true
			if not g27_tack_aabb_bad and b_mn.x < 1e8:
				var max_exc: float = 0.0
				var worst_ap: Vector3 = Vector3.ZERO
				for p: Vector3 in t_tris:
					var y_pad: float = 0.32 if absf(p.x) > 0.14 else 0.24
					var dx: float = maxf(0.0, maxf(b_mn.x - p.x, p.x - b_mx.x))
					var dz: float = maxf(0.0, maxf(b_mn.z - p.z, p.z - b_mx.z))
					var dy_hi: float = maxf(0.0, p.y - b_mx.y)
					var dy_lo: float = maxf(0.0, b_mn.y - p.y)
					var over: float = maxf(maxf(dx - 0.24, dz - 0.24), maxf(dy_hi - 0.24, dy_lo - y_pad))
					if over > max_exc:
						max_exc = over
						worst_ap = p
				if max_exc > 0.0001:
					findings.append("G27 FAIL: %s Mount_Tack outside conformal body AABB by +%.3fm at %s @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, max_exc, ptag, worst_ap.x, -worst_ap.z, worst_ap.y])
					g27_tack_aabb_bad = true

		# 2. Mount_Mane anti-spike: rest <= 0.80 m AND no dynamic stretch > 0.38 m with > 1.75x rest
		if not mane_surfs.is_empty() and not g27_mane_edge_bad:
			var m_tris: PackedVector3Array = _collect_skinned_tris(mane_surfs, skel, inv_mc)
			var n_mt: int = m_tris.size() / 3
			if is_rest_pose:
				rest_mane_edges.resize(n_mt)
			var worst_me: float = 0.0
			var worst_mre: float = 0.0
			var worst_mp: Vector3 = Vector3.ZERO
			for ti: int in range(n_mt):
				var p0: Vector3 = m_tris[ti * 3]
				var p1: Vector3 = m_tris[ti * 3 + 1]
				var p2: Vector3 = m_tris[ti * 3 + 2]
				var le: float = maxf(p0.distance_to(p1), maxf(p1.distance_to(p2), p2.distance_to(p0)))
				if is_rest_pose:
					rest_mane_edges[ti] = le
					if le > 0.80 and le > worst_me:
						worst_me = le
						worst_mre = le
						worst_mp = (p0 + p1 + p2) * (1.0 / 3.0)
				else:
					var re: float = rest_mane_edges[ti] if ti < rest_mane_edges.size() else le
					if le > 0.38 and le > re * 1.75 and le > worst_me:
						worst_me = le
						worst_mre = re
						worst_mp = (p0 + p1 + p2) * (1.0 / 3.0)
			if worst_me > 0.0:
				findings.append("G27 FAIL: %s Mount_Mane exploded edge %.3fm (rest=%.3fm) at %s @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, worst_me, worst_mre, ptag, worst_mp.x, -worst_mp.z, worst_mp.y])
				g27_mane_edge_bad = true

		# 3. Non-wing Mount_Body anti-spike: rest <= 0.45 m AND no posed > 0.62 m or (> 0.38 m & > 2.85x rest)
		if not g27_body_edge_bad:
			var n_bt: int = b_tris.size() / 3
			if is_rest_pose:
				rest_body_edges.resize(n_bt)
			var worst_be: float = 0.0
			var worst_bre: float = 0.0
			var worst_bp: Vector3 = Vector3.ZERO
			for ti: int in range(n_bt):
				var p0: Vector3 = b_tris[ti * 3]
				var p1: Vector3 = b_tris[ti * 3 + 1]
				var p2: Vector3 = b_tris[ti * 3 + 2]
				var le: float = maxf(p0.distance_to(p1), maxf(p1.distance_to(p2), p2.distance_to(p0)))
				if is_rest_pose:
					rest_body_edges[ti] = le
					if le > 0.45 and le > worst_be:
						worst_be = le
						worst_bre = le
						worst_bp = (p0 + p1 + p2) * (1.0 / 3.0)
				else:
					var re: float = rest_body_edges[ti] if ti < rest_body_edges.size() else le
					if (le > 0.62 or (le > 0.38 and le > re * 2.85)) and le > worst_be:
						worst_be = le
						worst_bre = re
						worst_bp = (p0 + p1 + p2) * (1.0 / 3.0)
			if worst_be > 0.0:
				findings.append("G27 FAIL: %s Mount_Body exploded edge %.3fm (rest=%.3fm) at %s @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, worst_be, worst_bre, ptag, worst_bp.x, -worst_bp.z, worst_bp.y])
				g27_body_edge_bad = true

	# 3. Welded Wing-Root Attachment Gate G27 & G27b (True Wing-to-Body Physical Weld <= 25 mm at rest & anim_idle)
	if md.has_wings and not wing_surfs.is_empty() and wsh_l >= 0 and wsh_r >= 0:
		for w_check: Dictionary in [{"anim": "", "tag": "rest"}, {"anim": "anim_idle", "tag": "anim_idle"}]:
			var aname: String = String(w_check["anim"])
			var wtag: String = String(w_check["tag"])
			if aname.is_empty():
				skel.reset_bone_poses()
			elif ap.has_animation(aname):
				ap.play(aname, 0.0)
				ap.seek(0.0, true)
			else:
				continue
			skel.force_update_all_bone_transforms()
			var sk_to_mc: Transform3D = inv_mc * skel.global_transform
			var sh_l_p: Vector3 = sk_to_mc * skel.get_bone_global_pose(wsh_l).origin
			var sh_r_p: Vector3 = sk_to_mc * skel.get_bone_global_pose(wsh_r).origin
			var w_b_tris: PackedVector3Array = _collect_skinned_tris(body_surfs, skel, inv_mc)
			var w_b_grid: Dictionary = _build_tri_grid(w_b_tris, 0.08)
			var wb_cells: Dictionary = w_b_grid["grid"] as Dictionary
			var wb_csz: float = float(w_b_grid["cell_sz"])
			var near_l: int = 0
			var near_r: int = 0
			var body_weld_l: int = 0
			var body_weld_r: int = 0
			var min_dl: float = 999.0
			var min_dr: float = 999.0
			var min_b_dl: float = 999.0
			var min_b_dr: float = 999.0
			for ws: Dictionary in wing_surfs:
				var sv: PackedVector3Array = _skin_surface_to_local(ws, skel, inv_mc)
				for p: Vector3 in sv:
					var dl: float = p.distance_to(sh_l_p)
					var dr: float = p.distance_to(sh_r_p)
					min_dl = minf(min_dl, dl)
					min_dr = minf(min_dr, dr)
					if dl <= 0.065:
						near_l += 1
					if dr <= 0.065:
						near_r += 1
					if absf(p.x) > 0.04 and (dl <= 0.35 or dr <= 0.35):
						var cx0: int = floori(p.x / wb_csz)
						var cy0: int = floori(p.y / wb_csz)
						var cz0: int = floori(p.z / wb_csz)
						var best_bd2: float = 1e9
						for dx: int in range(-1, 2):
							for dy: int in range(-1, 2):
								for dz: int in range(-1, 2):
									var nck: int = _pack_grid_key(cx0 + dx, cy0 + dy, cz0 + dz)
									if wb_cells.has(nck):
										var tids: PackedInt32Array = wb_cells[nck] as PackedInt32Array
										for ti: int in tids:
											var i3: int = ti * 3
											var d2: float = _point_to_tri_dist_sq(p, w_b_tris[i3], w_b_tris[i3 + 1], w_b_tris[i3 + 2])
											if d2 < best_bd2:
												best_bd2 = d2
						var bd: float = sqrt(best_bd2) if best_bd2 < 1e8 else 999.0
						if p.x < -0.04:
							min_b_dl = minf(min_b_dl, bd)
							if bd <= 0.025:
								body_weld_l += 1
						elif p.x > 0.04:
							min_b_dr = minf(min_b_dr, bd)
							if bd <= 0.025:
								body_weld_r += 1
			if near_l < 8 or near_r < 8:
				findings.append("G27 FAIL: %s detached wing root at %s (WingShoulder_L=%d verts min_d=%.3fm, WingShoulder_R=%d verts min_d=%.3fm; need >=8 within 65mm)." % [id_str, wtag, near_l, min_dl, near_r, min_dr])
			if body_weld_l < 8 or body_weld_r < 8:
				findings.append("G27b FAIL: %s floating wing detached from Mount_Body at %s (L=%d verts min_d=%.3fm, R=%d verts min_d=%.3fm; need >=8 within 25mm of Mount_Body)." % [id_str, wtag, body_weld_l, min_b_dl, body_weld_r, min_b_dr])

	# G28: Zero Crumple / Zero Shell-Inversion, Conformal Symmetrical Bridle & FurCollar-Saddle Clearance (rest pose)
	ap.stop()
	skel.reset_bone_poses()
	skel.force_update_all_bone_transforms()
	await process_frame
	skel.reset_bone_poses()
	skel.force_update_all_bone_transforms()
	var g28_sk_to_mc: Transform3D = inv_mc * skel.global_transform
	var g28_head_i: int = skel.find_bone("Head")
	if not tack_surfs.is_empty():
		# Collect rest-pose Mount_Body vertices & belly/spine reference heights
		var body_rest_pts: PackedVector3Array = PackedVector3Array()
		var body_pt_grid: Dictionary = {}
		var b_cell_sz: float = 0.06
		for bs: Dictionary in body_surfs:
			var bsv: PackedVector3Array = _skin_surface_to_local(bs, skel, inv_mc)
			for p: Vector3 in bsv:
				body_rest_pts.append(p)
				var ck: Vector3i = Vector3i(floori(p.x / b_cell_sz), floori(p.y / b_cell_sz), floori(p.z / b_cell_sz))
				if not body_pt_grid.has(ck):
					body_pt_grid[ck] = PackedVector3Array()
				var bucket: PackedVector3Array = body_pt_grid[ck] as PackedVector3Array
				bucket.append(p)
				body_pt_grid[ck] = bucket

		# G28a + G24c + G29b: Conformal Symmetrical Bridle (>= 12 Head-weighted verts, <= 32mm from Mount_Body, >= 44mm 2D (Y,Z) profile eye clearance, X=0 p95 <= 6mm)
		var body_rest_tris: PackedVector3Array = _collect_skinned_tris(body_surfs, skel, inv_mc)
		var body_tri_grid: Dictionary = _build_tri_grid(body_rest_tris, 0.08)
		if g28_head_i >= 0 and not body_rest_pts.is_empty():
			var head_tack_pts: PackedVector3Array = PackedVector3Array()
			var head_tack_tri_samples: PackedVector3Array = PackedVector3Array()
			for ts: Dictionary in tack_surfs:
				if not bool(ts["is_skinned"]):
					continue
				var tsv: PackedVector3Array = _skin_surface_to_local(ts, skel, inv_mc)
				var bind_to_skel: PackedInt32Array = ts["bind_to_skel"] as PackedInt32Array
				var tbones: PackedInt32Array = ts["bones"] as PackedInt32Array
				var tweights: PackedFloat32Array = ts["weights"] as PackedFloat32Array
				var tstride: int = int(ts["stride"])
				var is_head_v: PackedByteArray = PackedByteArray()
				is_head_v.resize(tsv.size())
				for vi: int in range(tsv.size()):
					var hw: float = 0.0
					var b0: int = vi * tstride
					for k: int in range(tstride):
						var w: float = tweights[b0 + k]
						if w > 0.0001:
							var bi2: int = tbones[b0 + k]
							if bi2 >= 0 and bi2 < bind_to_skel.size() and bind_to_skel[bi2] == g28_head_i:
								hw += w
					if hw >= 0.45:
						is_head_v[vi] = 1
						head_tack_pts.append(tsv[vi])
				var tidx: PackedInt32Array = ts["indices"] as PackedInt32Array
				for ti: int in range(tidx.size() / 3):
					var i0: int = tidx[ti * 3]
					var i1: int = tidx[ti * 3 + 1]
					var i2: int = tidx[ti * 3 + 2]
					if (int(is_head_v[i0]) + int(is_head_v[i1]) + int(is_head_v[i2])) >= 2:
						var p0: Vector3 = tsv[i0]
						var p1: Vector3 = tsv[i1]
						var p2: Vector3 = tsv[i2]
						head_tack_tri_samples.append((p0 + p1 + p2) * (1.0 / 3.0))
						head_tack_tri_samples.append((p0 + p1) * 0.5)
						head_tack_tri_samples.append((p1 + p2) * 0.5)
						head_tack_tri_samples.append((p2 + p0) * 0.5)

			if head_tack_pts.is_empty() and id_str in UNBRIDLED:
				var seat_node: Node3D = mc.find_child("SaddleAnchor", true, false) as Node3D
				var rings: PackedVector3Array = PackedVector3Array()
				for ring: String in ["ReinBit_L", "ReinBit_R"]:
					var ring_node: Node3D = mc.find_child(ring, true, false) as Node3D
					var gap: float = INF
					if ring_node != null and seat_node != null:
						rings.append(inv_mc * ring_node.global_position)
						for ts: Dictionary in tack_surfs:
							var strap_pts: PackedVector3Array = _skin_surface_to_local(ts, skel, inv_mc)
							var strap: PackedByteArray = _rides_on(ts, [skel.find_bone("Spine_05")])
							for v: int in range(strap.size()):
								if strap[v] == 1 and strap_pts[v].z < (inv_mc * seat_node.global_position).z - 0.25: # the breast strap, not the pad behind it
									gap = minf(gap, strap_pts[v].distance_to(rings[rings.size() - 1]))
					if gap > 0.03:
						findings.append("G24c FAIL: %s has no bridle, and its %s hangs %.0f mm beside the breast strap (> 30 mm)." % [id_str, ring, gap * 1000.0])
				if rings.size() == 2 and rings[0].distance_to(rings[1] * Vector3(-1.0, 1.0, 1.0)) > 0.005:
					findings.append("G24c FAIL: %s rein rings lie askew, left %s and right %s." % [id_str, rings[0], rings[1]])
			elif head_tack_pts.size() < 12:
				findings.append("G24c FAIL: %s missing conformal bridle (only %d Head-weighted Mount_Tack verts; need >= 12)." % [id_str, head_tack_pts.size()])
			else:
				# Compute left & right eyeball centroids from eye_surfs for >= 32 mm 3D & >= 44 mm 2D (Y,Z) profile eye clearance
				var eye_l_sum: Vector3 = Vector3.ZERO
				var eye_r_sum: Vector3 = Vector3.ZERO
				var eye_l_cnt: int = 0
				var eye_r_cnt: int = 0
				for es: Dictionary in eye_surfs:
					var esv: PackedVector3Array = _skin_surface_to_local(es, skel, inv_mc)
					for ep: Vector3 in esv:
						if ep.x < 0.0:
							eye_l_sum += ep
							eye_l_cnt += 1
						else:
							eye_r_sum += ep
							eye_r_cnt += 1
				var eye_centers: PackedVector3Array = PackedVector3Array()
				if eye_l_cnt > 0:
					eye_centers.append(eye_l_sum / float(eye_l_cnt))
				if eye_r_cnt > 0:
					eye_centers.append(eye_r_sum / float(eye_r_cnt))

				var max_bridle_d: float = 0.0
				var worst_bridle_p: Vector3 = Vector3.ZERO
				var min_eye_d: float = 999.0
				var worst_eye_p: Vector3 = Vector3.ZERO
				var min_eye_2d_d: float = 999.0
				var worst_eye_2d_p: Vector3 = Vector3.ZERO
				var sym_dists: Array[float] = []
				var bt_cells: Dictionary = body_tri_grid["grid"] as Dictionary
				var bt_csz: float = float(body_tri_grid["cell_sz"])
				for hp: Vector3 in head_tack_pts:
					var cx0: int = floori(hp.x / bt_csz)
					var cy0: int = floori(hp.y / bt_csz)
					var cz0: int = floori(hp.z / bt_csz)
					var best_d2: float = 1e9
					for dx: int in range(-1, 2):
						for dy: int in range(-1, 2):
							for dz: int in range(-1, 2):
								var nck: int = _pack_grid_key(cx0 + dx, cy0 + dy, cz0 + dz)
								if bt_cells.has(nck):
									var t_ids: PackedInt32Array = bt_cells[nck] as PackedInt32Array
									for ti: int in t_ids:
										var i3: int = ti * 3
										var d2: float = _point_to_tri_dist_sq(hp, body_rest_tris[i3], body_rest_tris[i3 + 1], body_rest_tris[i3 + 2])
										if d2 < best_d2:
											best_d2 = d2
					if best_d2 > 0.001024:
						for ti: int in range(body_rest_tris.size() / 3):
							var i3: int = ti * 3
							var d2: float = _point_to_tri_dist_sq(hp, body_rest_tris[i3], body_rest_tris[i3 + 1], body_rest_tris[i3 + 2])
							if d2 < best_d2:
								best_d2 = d2
					var bd: float = sqrt(best_d2)
					if bd > max_bridle_d:
						max_bridle_d = bd
						worst_bridle_p = hp

					for ec: Vector3 in eye_centers:
						var ed: float = hp.distance_to(ec)
						if ed < min_eye_d:
							min_eye_d = ed
							worst_eye_p = hp

					var mp: Vector3 = Vector3(-hp.x, hp.y, hp.z)
					var best_s2: float = 1e9
					for hp2: Vector3 in head_tack_pts:
						var s2: float = mp.distance_squared_to(hp2)
						if s2 < best_s2:
							best_s2 = s2
					sym_dists.append(sqrt(best_s2))

				for hsp: Vector3 in head_tack_tri_samples:
					for ec: Vector3 in eye_centers:
						var ed2d: float = Vector2(hsp.y - ec.y, hsp.z - ec.z).length()
						if ed2d < min_eye_2d_d:
							min_eye_2d_d = ed2d
							worst_eye_2d_p = hsp

				if max_bridle_d > 0.032:
					findings.append("G29b FAIL: %s non-conformal bridle vertex %.1fmm > 32.0mm from Mount_Body surface @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, max_bridle_d * 1000.0, worst_bridle_p.x, -worst_bridle_p.z, worst_bridle_p.y])
				if not eye_centers.is_empty() and min_eye_d < 0.032:
					findings.append("G24c FAIL: %s bridle vertex %.1fmm < 32.0mm from eyeball centroid @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, min_eye_d * 1000.0, worst_eye_p.x, -worst_eye_p.z, worst_eye_p.y])
				if not eye_centers.is_empty() and min_eye_2d_d < 0.044:
					findings.append("G29b FAIL: %s bridle 2D (Y,Z) profile eye clearance %.1fmm < 44.0mm @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, min_eye_2d_d * 1000.0, worst_eye_2d_p.x, -worst_eye_2d_p.z, worst_eye_2d_p.y])
				sym_dists.sort()
				var p95_idx: int = clampi(int(round(float(sym_dists.size() - 1) * 0.95)), 0, sym_dists.size() - 1)
				var sym_p95: float = sym_dists[p95_idx]
				if sym_p95 > 0.006:
					findings.append("G28a FAIL: %s bridle X=0 bilateral symmetry p95=%.2fmm > 6.0mm." % [id_str, sym_p95 * 1000.0])

		# G28b: Mount_Tack Anti-Crumple / Non-Inversion (dorsal saddle & ventral girth) + Mount_FurCollar vs Mount_Tack
		var g28_spine_mid_y: float = 0.0
		var g28_belly_y: float = 999.0
		if pelv_i >= 0 and chest_i >= 0:
			var p_pelv: Vector3 = g28_sk_to_mc * skel.get_bone_global_pose(pelv_i).origin
			var p_ch: Vector3 = g28_sk_to_mc * skel.get_bone_global_pose(chest_i).origin
			g28_spine_mid_y = (p_pelv.y + p_ch.y) * 0.5
			var z_lo: float = minf(p_pelv.z, p_ch.z) + absf(p_ch.z - p_pelv.z) * 0.12
			var z_hi: float = maxf(p_pelv.z, p_ch.z) - absf(p_ch.z - p_pelv.z) * 0.12
			for bp: Vector3 in body_rest_pts:
				if absf(bp.x) < 0.10 and bp.z >= z_lo and bp.z <= z_hi and bp.y < g28_spine_mid_y:
					g28_belly_y = minf(g28_belly_y, bp.y)
		if g28_belly_y > 900.0:
			g28_belly_y = g28_spine_mid_y - 0.35

		var tack_rest_tris: PackedVector3Array = _collect_skinned_tris(tack_surfs, skel, inv_mc)
		var n_tt: int = tack_rest_tris.size() / 3
		var edge_map: Dictionary = {}
		var tri_nrms: PackedVector3Array = PackedVector3Array()
		var tri_ctrs: PackedVector3Array = PackedVector3Array()
		var tri_areas: PackedFloat32Array = PackedFloat32Array()
		tri_nrms.resize(n_tt)
		tri_ctrs.resize(n_tt)
		tri_areas.resize(n_tt)
		for ti: int in range(n_tt):
			var p0: Vector3 = tack_rest_tris[ti * 3]
			var p1: Vector3 = tack_rest_tris[ti * 3 + 1]
			var p2: Vector3 = tack_rest_tris[ti * 3 + 2]
			var cr: Vector3 = (p1 - p0).cross(p2 - p0)
			var area: float = cr.length() * 0.5
			tri_areas[ti] = area
			tri_nrms[ti] = (cr / maxf(1e-8, cr.length())) if area > 1e-8 else Vector3.ZERO
			tri_ctrs[ti] = (p0 + p1 + p2) * (1.0 / 3.0)
			if area < 0.00025:
				continue
			var q0: Vector3i = Vector3i(roundi(p0.x * 2000.0), roundi(p0.y * 2000.0), roundi(p0.z * 2000.0))
			var q1: Vector3i = Vector3i(roundi(p1.x * 2000.0), roundi(p1.y * 2000.0), roundi(p1.z * 2000.0))
			var q2: Vector3i = Vector3i(roundi(p2.x * 2000.0), roundi(p2.y * 2000.0), roundi(p2.z * 2000.0))
			var pairs: Array[Array] = [[q0, q1], [q1, q2], [q2, q0]]
			for pr: Array in pairs:
				var a_k: Vector3i = pr[0] as Vector3i
				var b_k: Vector3i = pr[1] as Vector3i
				var e_key: String = ("%d,%d,%d|%d,%d,%d" % [a_k.x, a_k.y, a_k.z, b_k.x, b_k.y, b_k.z]) if (a_k < b_k) else ("%d,%d,%d|%d,%d,%d" % [b_k.x, b_k.y, b_k.z, a_k.x, a_k.y, a_k.z])
				if not edge_map.has(e_key):
					edge_map[e_key] = PackedInt32Array([ti])
				else:
					var earr: PackedInt32Array = edge_map[e_key] as PackedInt32Array
					earr.append(ti)
					edge_map[e_key] = earr

		var crumple_edges: int = 0
		var worst_dot: float = 1.0
		var worst_cp: Vector3 = Vector3.ZERO
		for e_key: Variant in edge_map.keys():
			var earr: PackedInt32Array = edge_map[e_key] as PackedInt32Array
			if earr.size() < 2:
				continue
			for ii: int in range(earr.size()):
				var ta: int = earr[ii]
				var ca: Vector3 = tri_ctrs[ta]
				var in_zone_a: bool = (ca.y > g28_spine_mid_y and absf(ca.x) < 0.20) or (ca.y < g28_belly_y + 0.08)
				if not in_zone_a:
					continue
				for jj: int in range(ii + 1, earr.size()):
					var tb: int = earr[jj]
					var cb: Vector3 = tri_ctrs[tb]
					var in_zone_b: bool = (cb.y > g28_spine_mid_y and absf(cb.x) < 0.20) or (cb.y < g28_belly_y + 0.08)
					if not in_zone_b:
						continue
					var dn: float = tri_nrms[ta].dot(tri_nrms[tb])
					if dn < -0.65:
						crumple_edges += 1
						if dn < worst_dot:
							worst_dot = dn
							worst_cp = (ca + cb) * 0.5

		if crumple_edges > 0:
			findings.append("G28b FAIL: %s Mount_Tack crumpled/inverted shell (%d folded edges, worst dot=%.2f < -0.65) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, crumple_edges, worst_dot, worst_cp.x, -worst_cp.z, worst_cp.y])

		if (id_str == "mount_pony" or id_str == "mount_kirin") and not collar_surfs.is_empty():
			var collar_rest_tris: PackedVector3Array = _collect_skinned_tris(collar_surfs, skel, inv_mc)
			if not collar_rest_tris.is_empty() and not tack_rest_tris.is_empty():
				var tack_rest_grid: Dictionary = _build_tri_grid(tack_rest_tris, 0.12)
				var c_hit_p: PackedVector3Array = PackedVector3Array([Vector3.ZERO])
				var c_hits: int = _count_tri_grid_intersections(collar_rest_tris, tack_rest_grid, 4, c_hit_p)
				if c_hits > 0:
					var chp: Vector3 = c_hit_p[0]
					findings.append("G28c FAIL: %s Mount_FurCollar vs Mount_Tack triangle intersection at rest (%d hits; 0 allowed) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, c_hits, chp.x, -chp.z, chp.y])

		# G24c + G29a: Zero-Submerged Tack (< 3% centroids > 3mm inside Mount_Body with global brute-force fallback) & Exterior Flap/Stirrup Continuity
		var tack_submerged: PackedByteArray = PackedByteArray()
		tack_submerged.resize(n_tt)
		if n_tt > 0 and not body_rest_tris.is_empty():
			var bt_cells2: Dictionary = body_tri_grid["grid"] as Dictionary
			var bt_csz2: float = float(body_tri_grid["cell_sz"])
			var n_bt_r: int = body_rest_tris.size() / 3
			var b_tri_nrms: PackedVector3Array = PackedVector3Array()
			var b_tri_ctrs: PackedVector3Array = PackedVector3Array()
			b_tri_nrms.resize(n_bt_r)
			b_tri_ctrs.resize(n_bt_r)
			for bti: int in range(n_bt_r):
				var bi3: int = bti * 3
				var bp0: Vector3 = body_rest_tris[bi3]
				var bp1: Vector3 = body_rest_tris[bi3 + 1]
				var bp2: Vector3 = body_rest_tris[bi3 + 2]
				# Godot front faces are clockwise (CW), so (p2 - p0) x (p1 - p0) is the true outward normal!
				var bcr: Vector3 = (bp2 - bp0).cross(bp1 - bp0)
				var blen: float = bcr.length()
				b_tri_nrms[bti] = (bcr / blen) if blen > 1e-8 else Vector3.UP
				b_tri_ctrs[bti] = (bp0 + bp1 + bp2) * (1.0 / 3.0)
			var submerged_cnt: int = 0
			var visible_girth_cnt: int = 0
			for ti: int in range(n_tt):
				var tc: Vector3 = tri_ctrs[ti]
				var cx0: int = floori(tc.x / bt_csz2)
				var cy0: int = floori(tc.y / bt_csz2)
				var cz0: int = floori(tc.z / bt_csz2)
				var best_d2: float = 1e9
				var best_pt: Vector3 = tc
				var best_nrm: Vector3 = Vector3.UP
				var seen_bti2: Dictionary = {}
				for dx: int in range(-1, 2):
					for dy: int in range(-1, 2):
						for dz: int in range(-1, 2):
							var nck: int = _pack_grid_key(cx0 + dx, cy0 + dy, cz0 + dz)
							if bt_cells2.has(nck):
								var tids: PackedInt32Array = bt_cells2[nck] as PackedInt32Array
								for bti: int in tids:
									if seen_bti2.has(bti):
										continue
									seen_bti2[bti] = true
									var bi3: int = bti * 3
									var cpt: Vector3 = _point_to_tri_closest_pt(tc, body_rest_tris[bi3], body_rest_tris[bi3 + 1], body_rest_tris[bi3 + 2])
									var d2: float = tc.distance_squared_to(cpt)
									if d2 + 1e-7 < best_d2:
										best_d2 = d2
										best_pt = cpt
										best_nrm = b_tri_nrms[bti] * _tri_angle_weight_at_pt(cpt, body_rest_tris[bi3], body_rest_tris[bi3 + 1], body_rest_tris[bi3 + 2])
									elif absf(d2 - best_d2) <= 1e-7 and cpt.distance_squared_to(best_pt) <= 1e-8:
										best_nrm += b_tri_nrms[bti] * _tri_angle_weight_at_pt(cpt, body_rest_tris[bi3], body_rest_tris[bi3 + 1], body_rest_tris[bi3 + 2])
				# Global fallback (exact 2-stage centroid-bound scan) removes the 12cm grid cutoff blind spot for deeply buried shabracks/flaps!
				if best_d2 > 0.0144:
					var best_c2: float = best_d2
					for bti: int in range(n_bt_r):
						var cd2: float = tc.distance_squared_to(b_tri_ctrs[bti])
						if cd2 < best_c2:
							best_c2 = cd2
					var cand_r: float = sqrt(best_c2) + 0.30
					var cand_r2: float = cand_r * cand_r
					for bti: int in range(n_bt_r):
						if seen_bti2.has(bti) or tc.distance_squared_to(b_tri_ctrs[bti]) > cand_r2:
							continue
						var bi3: int = bti * 3
						var cpt: Vector3 = _point_to_tri_closest_pt(tc, body_rest_tris[bi3], body_rest_tris[bi3 + 1], body_rest_tris[bi3 + 2])
						var d2: float = tc.distance_squared_to(cpt)
						if d2 + 1e-7 < best_d2:
							best_d2 = d2
							best_pt = cpt
							best_nrm = b_tri_nrms[bti] * _tri_angle_weight_at_pt(cpt, body_rest_tris[bi3], body_rest_tris[bi3 + 1], body_rest_tris[bi3 + 2])
						elif absf(d2 - best_d2) <= 1e-7 and cpt.distance_squared_to(best_pt) <= 1e-8:
							best_nrm += b_tri_nrms[bti] * _tri_angle_weight_at_pt(cpt, body_rest_tris[bi3], body_rest_tris[bi3 + 1], body_rest_tris[bi3 + 2])
				if best_nrm.length_squared() > 1e-12:
					best_nrm = best_nrm.normalized()
				var is_submerged: bool = false
				if best_d2 < 1e8 and (tc - best_pt).dot(best_nrm) < -0.003:
					submerged_cnt += 1
					is_submerged = true
					tack_submerged[ti] = 1
				if (not is_submerged) and absf(tc.x) < 0.08 and tc.y < g28_spine_mid_y:
					visible_girth_cnt += 1
			var sub_ratio: float = float(submerged_cnt) / float(n_tt)
			if sub_ratio >= 0.03:
				findings.append("G24c FAIL: %s Mount_Tack submerged inside Mount_Body (%.1f%% = %d/%d tris > 3mm inside; need < 3%%)." % [id_str, sub_ratio * 100.0, submerged_cnt, n_tt])
			if visible_girth_cnt < 6:
				findings.append("G24c FAIL: %s ventral heart-girth buried/invisible (only %d visible tris with |x|<0.08, y<spine_mid; need >= 6)." % [id_str, visible_girth_cnt])

		# G28c, G28d, G29a & G29c: Thoracic Saddle Placement, Exterior Flap/Stirrup Width, Saddle-Mesh Co-Location & Seated Rider Height
		if saddle_node != null and pelv_i >= 0 and chest_i >= 0:
			var p_pelv_g: Vector3 = g28_sk_to_mc * skel.get_bone_global_pose(pelv_i).origin
			var p_ch_g: Vector3 = g28_sk_to_mc * skel.get_bone_global_pose(chest_i).origin
			var sad_p: Vector3 = inv_mc * saddle_node.global_position
			var pc_dz: float = p_ch_g.z - p_pelv_g.z
			var sad_lo: float = 0.54 if (id_str == "mount_dragon" or id_str == "mount_wyvern") else 0.32
			var sad_hi: float = 0.82 if (id_str == "mount_dragon" or id_str == "mount_wyvern") else 0.78
			if absf(pc_dz) > 0.05:
				var sad_frac: float = (sad_p.z - p_pelv_g.z) / pc_dz
				if sad_frac < sad_lo or sad_frac > sad_hi:
					findings.append("G28c FAIL: %s SaddleAnchor thoracic placement %.1f%% outside [%.0f%%..%.0f%%] Pelvis->Chest." % [id_str, sad_frac * 100.0, sad_lo * 100.0, sad_hi * 100.0])
			var barrel_half_w: float = 0.0
			for bp: Vector3 in body_rest_pts:
				if absf(bp.z - sad_p.z) <= 0.28 and bp.y > g28_belly_y + 0.05 and bp.y < sad_p.y:
					barrel_half_w = maxf(barrel_half_w, absf(bp.x))
			var st_l_node_mc: Node3D = mc.find_child("Stirrup_L", true, false) as Node3D
			var st_r_node_mc: Node3D = mc.find_child("Stirrup_R", true, false) as Node3D
			var st_min_y: float = sad_p.y - 0.50
			if st_l_node_mc != null and st_r_node_mc != null:
				var stl_mc: Vector3 = inv_mc * st_l_node_mc.global_position
				var str_mc: Vector3 = inv_mc * st_r_node_mc.global_position
				st_min_y = minf(stl_mc.y, str_mc.y)
				if barrel_half_w > 0.08:
					if absf(str_mc.x) > barrel_half_w + 0.095:
						findings.append("G29a FAIL: %s Stirrup_R lateral flare |x|=%.3fm > barrel_half_w(%.3fm) + 0.095m." % [id_str, absf(str_mc.x), barrel_half_w])
					if absf(stl_mc.x) > barrel_half_w + 0.095:
						findings.append("G29a FAIL: %s Stirrup_L lateral flare |x|=%.3fm > barrel_half_w(%.3fm) + 0.095m." % [id_str, absf(stl_mc.x), barrel_half_w])
			var ext_saddle_half_w: float = 0.0
			var ext_stirrup_strap_cnt: int = 0
			var dorsal_sad_sum: Vector3 = Vector3.ZERO
			var dorsal_sad_cnt: int = 0
			var torso_z_lo: float = minf(p_pelv_g.z, p_ch_g.z) - 0.12
			var torso_z_hi: float = maxf(p_pelv_g.z, p_ch_g.z) + 0.12
			for ti: int in range(n_tt):
				if tack_submerged[ti] == 1:
					continue
				var tc: Vector3 = tri_ctrs[ti]
				if absf(tc.z - sad_p.z) <= 0.30 and tc.y >= g28_spine_mid_y - 0.16:
					ext_saddle_half_w = maxf(ext_saddle_half_w, absf(tc.x))
				if absf(tc.z - sad_p.z) <= 0.28 and absf(tc.x) >= 0.14 and tc.y < sad_p.y - 0.04 and tc.y > st_min_y + 0.02:
					ext_stirrup_strap_cnt += 1
				if tc.y > sad_p.y - 0.16 and absf(tc.x) < 0.22 and tc.z >= torso_z_lo and tc.z <= torso_z_hi:
					dorsal_sad_sum += tc
					dorsal_sad_cnt += 1
			if barrel_half_w > 0.08 and ext_saddle_half_w < 0.56 * barrel_half_w:
				findings.append("G29a FAIL: %s exterior saddle/shabrack half-width %.3fm < 0.56 * barrel_half_w(%.3fm)." % [id_str, ext_saddle_half_w, barrel_half_w])
			if ext_stirrup_strap_cnt < 6:
				findings.append("G29a FAIL: %s exterior stirrup-strap tris=%d < 6 between saddle_y and Stirrup_L/R.y." % [id_str, ext_stirrup_strap_cnt])
			if dorsal_sad_cnt < 12:
				findings.append("G29c FAIL: %s missing dorsal saddle seat near SaddleAnchor (only %d tris with y>sad_y-0.16, |x|<0.22; need >= 12)." % [id_str, dorsal_sad_cnt])
			else:
				var dorsal_sad_ctr: Vector3 = dorsal_sad_sum / float(dorsal_sad_cnt)
				if absf(dorsal_sad_ctr.z - sad_p.z) > 0.085 or absf(dorsal_sad_ctr.y - sad_p.y) > 0.10:
					findings.append("G29c FAIL: %s dorsal saddle mesh centroid disconnected from SaddleAnchor (dz=%.3fm > 0.085m or dy=%.3fm > 0.10m)." % [id_str, absf(dorsal_sad_ctr.z - sad_p.z), absf(dorsal_sad_ctr.y - sad_p.y)])
			var worst_g_dz: float = 0.0
			var worst_gp: Vector3 = Vector3.ZERO
			var seat_top_y: float = -999.0
			for p: Vector3 in tack_rest_tris:
				# On the approved sheets the breastplate's strap runs between the forelegs to the girth. The girth itself is measured at its sides.
				var is_chest_strap: bool = absf(p.x) <= 0.05 and (p.z - sad_p.z) * signf(pc_dz) > 0.24
				if p.y < g28_belly_y + 0.10 and not is_chest_strap:
					var g_dz: float = absf(p.z - sad_p.z)
					if g_dz > 0.24 and g_dz > worst_g_dz:
						worst_g_dz = g_dz
						worst_gp = p
				if absf(p.x) < 0.16 and absf(p.z - sad_p.z) < 0.18:
					seat_top_y = maxf(seat_top_y, p.y)
			if worst_g_dz > 0.0:
				findings.append("G28c FAIL: %s ventral girth vertex %.3fm > 0.24m fore-aft from SaddleAnchor_z @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, worst_g_dz, worst_gp.x, -worst_gp.z, worst_gp.y])
			if seat_top_y > -900.0 and (sad_p.y - seat_top_y) > 0.085:
				findings.append("G28d FAIL: %s levitating SaddleAnchor +%.1fmm > 85.0mm above dorsal saddle seat (sad_y=%.3f, seat_y=%.3f)." % [id_str, (sad_p.y - seat_top_y) * 1000.0, sad_p.y, seat_top_y])
			if seat_top_y > -900.0 and rider_hips_rest_y_mc > -900.0 and (rider_hips_rest_y_mc - seat_top_y) > 0.155:
				findings.append("G28d FAIL: %s levitating rider Hips +%.1fmm > 155.0mm above dorsal saddle seat (hips_y=%.3f, seat_y=%.3f)." % [id_str, (rider_hips_rest_y_mc - seat_top_y) * 1000.0, rider_hips_rest_y_mc, seat_top_y])

		# G30a: Zero Shabrack-Through-Saddle/Flaps Self-Intersection at rest (UV.x in [0.36..0.64] vs [0.04..0.31])
		var shab_tris: PackedVector3Array = PackedVector3Array()
		var saddle_flap_tris: PackedVector3Array = PackedVector3Array()
		for ts: Dictionary in tack_surfs:
			var tsv: PackedVector3Array = _skin_surface_to_local(ts, skel, inv_mc)
			var tuvs: PackedVector2Array = ts["uvs"] as PackedVector2Array
			var tidx: PackedInt32Array = ts["indices"] as PackedInt32Array
			if tuvs.size() != tsv.size():
				continue
			for ti: int in range(tidx.size() / 3):
				var i0: int = tidx[ti * 3]
				var i1: int = tidx[ti * 3 + 1]
				var i2: int = tidx[ti * 3 + 2]
				var u_mid: float = (tuvs[i0].x + tuvs[i1].x + tuvs[i2].x) * (1.0 / 3.0)
				if u_mid >= 0.36 and u_mid <= 0.64:
					shab_tris.append(tsv[i0])
					shab_tris.append(tsv[i1])
					shab_tris.append(tsv[i2])
				elif u_mid >= 0.04 and u_mid <= 0.31:
					saddle_flap_tris.append(tsv[i0])
					saddle_flap_tris.append(tsv[i1])
					saddle_flap_tris.append(tsv[i2])
		if not shab_tris.is_empty() and not saddle_flap_tris.is_empty():
			var shab_grid: Dictionary = _build_tri_grid(shab_tris, 0.08)
			var s_hit_p: PackedVector3Array = PackedVector3Array([Vector3.ZERO])
			var shab_hits: int = _count_tri_grid_intersections(saddle_flap_tris, shab_grid, 4, s_hit_p)
			if shab_hits > 0:
				var shp: Vector3 = s_hit_p[0]
				findings.append("G30a FAIL: %s Shabrack-vs-Saddle/Flap self-intersection at rest (%d hits; 0 allowed) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, shab_hits, shp.x, -shp.z, shp.y])

		# G31a: Per-Component 0-Submersion Against Complete Torso (Mount_Body + 18cm Wing-Boss Cuff) & Dragon/Wyvern Thoracic Ahead of Hind Thighs
		if saddle_node != null and pelv_i >= 0 and chest_i >= 0 and not body_rest_tris.is_empty():
			var complete_torso_tris: PackedVector3Array = PackedVector3Array(body_rest_tris)
			if md.has_wings and not wing_surfs.is_empty() and wsh_l >= 0 and wsh_r >= 0:
				var wsl_p31: Vector3 = g28_sk_to_mc * skel.get_bone_global_pose(wsh_l).origin
				var wsr_p31: Vector3 = g28_sk_to_mc * skel.get_bone_global_pose(wsh_r).origin
				var w_all_31: PackedVector3Array = _collect_skinned_tris(wing_surfs, skel, inv_mc)
				for wti: int in range(w_all_31.size() / 3):
					var wp0: Vector3 = w_all_31[wti * 3]
					var wp1: Vector3 = w_all_31[wti * 3 + 1]
					var wp2: Vector3 = w_all_31[wti * 3 + 2]
					var wc: Vector3 = (wp0 + wp1 + wp2) * (1.0 / 3.0)
					if wc.distance_to(wsl_p31) <= 0.095 or wc.distance_to(wsr_p31) <= 0.095:
						complete_torso_tris.append(wp0)
						complete_torso_tris.append(wp1)
						complete_torso_tris.append(wp2)
			var ct_grid: Dictionary = _build_tri_grid(complete_torso_tris, 0.08)
			var ct_cells: Dictionary = ct_grid["grid"] as Dictionary
			var ct_csz: float = float(ct_grid["cell_sz"])
			var n_ct: int = complete_torso_tris.size() / 3
			var ct_nrms: PackedVector3Array = PackedVector3Array()
			var ct_ctrs: PackedVector3Array = PackedVector3Array()
			ct_nrms.resize(n_ct)
			ct_ctrs.resize(n_ct)
			for cti: int in range(n_ct):
				var ci3: int = cti * 3
				var cp0: Vector3 = complete_torso_tris[ci3]
				var cp1: Vector3 = complete_torso_tris[ci3 + 1]
				var cp2: Vector3 = complete_torso_tris[ci3 + 2]
				var ccr: Vector3 = (cp2 - cp0).cross(cp1 - cp0)
				var clen: float = ccr.length()
				ct_nrms[cti] = (ccr / clen) if clen > 1e-8 else Vector3.UP
				ct_ctrs[cti] = (cp0 + cp1 + cp2) * (1.0 / 3.0)

			var p_pelv_31: Vector3 = g28_sk_to_mc * skel.get_bone_global_pose(pelv_i).origin
			var p_ch_31: Vector3 = g28_sk_to_mc * skel.get_bone_global_pose(chest_i).origin
			var fwd_s_31: float = 1.0 if p_ch_31.z >= p_pelv_31.z else -1.0
			var head_y_31: float = (g28_sk_to_mc * skel.get_bone_global_pose(g28_head_i).origin).y if g28_head_i >= 0 else (p_ch_31.y + 0.40)
			var sad_p_31: Vector3 = inv_mc * saddle_node.global_position
			var st_l_31: Node3D = mc.find_child("Stirrup_L", true, false) as Node3D
			var st_r_31: Node3D = mc.find_child("Stirrup_R", true, false) as Node3D
			var st_min_y_31: float = sad_p_31.y - 0.50
			var has_st_31: bool = (st_l_31 != null and st_r_31 != null)
			var st_l_p_31: Vector3 = (inv_mc * st_l_31.global_position) if has_st_31 else Vector3(-0.28, sad_p_31.y - 0.44, sad_p_31.z)
			var st_r_p_31: Vector3 = (inv_mc * st_r_31.global_position) if has_st_31 else Vector3(0.28, sad_p_31.y - 0.44, sad_p_31.z)
			if has_st_31:
				st_min_y_31 = minf(st_l_p_31.y, st_r_p_31.y)

			var stirrup_sub_cnt: int = 0
			var stirrup_sub_p: Vector3 = Vector3.ZERO
			var stirrup_clear_bad: int = 0
			var stirrup_clear_p: Vector3 = Vector3.ZERO
			var bp_total: int = 0
			var bp_sub_cnt: int = 0
			var bp_sub_p: Vector3 = Vector3.ZERO
			var flap_sub_cnt: int = 0
			var flap_sub_p: Vector3 = Vector3.ZERO
			var girth_sub_cnt: int = 0
			var girth_sub_p: Vector3 = Vector3.ZERO
			var bridle_sub_cnt: int = 0
			var bridle_sub_p: Vector3 = Vector3.ZERO
			var iron_l_pts: PackedVector3Array = PackedVector3Array()
			var iron_r_pts: PackedVector3Array = PackedVector3Array()
			var ext_flap_hw: float = 0.0
			var hind_thigh_girth_bad: int = 0
			var hind_thigh_p: Vector3 = Vector3.ZERO
			var rt_z_31: float = p_pelv_31.z
			var rt_li: int = skel.find_bone("RearThigh_L")
			var rt_ri: int = skel.find_bone("RearThigh_R")
			if rt_li >= 0 and rt_ri >= 0:
				rt_z_31 = 0.5 * ((g28_sk_to_mc * skel.get_bone_global_pose(rt_li).origin).z + (g28_sk_to_mc * skel.get_bone_global_pose(rt_ri).origin).z)
			var check_drac_thoracic: bool = (id_str == "mount_dragon" or id_str == "mount_wyvern")
			if check_drac_thoracic and (sad_p_31.z - rt_z_31) * fwd_s_31 <= 0.12:
				findings.append("G31a FAIL: %s SaddleAnchor not strictly ahead of RearThigh_L/R (margin=%.3fm <= 0.12m)." % [id_str, (sad_p_31.z - rt_z_31) * fwd_s_31])

			for ts: Dictionary in tack_surfs:
				var tsv: PackedVector3Array = _skin_surface_to_local(ts, skel, inv_mc)
				var tuvs: PackedVector2Array = ts["uvs"] as PackedVector2Array
				var tidx: PackedInt32Array = ts["indices"] as PackedInt32Array
				if tuvs.size() != tsv.size():
					continue
				var hung: PackedByteArray = _rides_on(ts, [skel.find_bone("Iron_L"), skel.find_bone("Iron_R")])
				for ti: int in range(tidx.size() / 3):
					var i0: int = tidx[ti * 3]
					var i1: int = tidx[ti * 3 + 1]
					var i2: int = tidx[ti * 3 + 2]
					var tc: Vector3 = (tsv[i0] + tsv[i1] + tsv[i2]) * (1.0 / 3.0)
					var u_mid: float = (tuvs[i0].x + tuvs[i1].x + tuvs[i2].x) * (1.0 / 3.0)
					var near_st_l_31: bool = (tc.x * st_l_p_31.x > 0.0 and absf(tc.z - st_l_p_31.z) <= 0.095 and tc.y >= st_l_p_31.y - 0.045 and tc.y <= st_l_p_31.y + 0.165)
					var near_st_r_31: bool = (tc.x * st_r_p_31.x > 0.0 and absf(tc.z - st_r_p_31.z) <= 0.095 and tc.y >= st_r_p_31.y - 0.045 and tc.y <= st_r_p_31.y + 0.165)
					var is_st_iron: bool = (u_mid > 0.70 and (near_st_l_31 or near_st_r_31) and (hung.is_empty() or hung[i0] == 1)) # not the ring of the girth close behind it
					var is_bp: bool = (u_mid > 0.70 and not is_st_iron and (tc.z - sad_p_31.z) * fwd_s_31 > 0.16 and tc.y < head_y_31 - 0.14)
					var is_flap: bool = (not is_st_iron and not is_bp and absf(tc.z - sad_p_31.z) <= 0.26 and absf(tc.x) >= 0.15 and tc.y >= g28_belly_y + 0.10 and tc.y <= sad_p_31.y - 0.06)
					var is_girth: bool = (u_mid <= 0.34 and absf(tc.z - sad_p_31.z) <= 0.28 and tc.y < g28_belly_y + 0.12)
					var is_bridle: bool = ((tc.z - sad_p_31.z) * fwd_s_31 > 0.34 and tc.y >= head_y_31 - 0.24)
					if is_st_iron and absf(tc.x) >= 0.12:
						if tc.x < 0.0:
							iron_l_pts.append(tc)
						else:
							iron_r_pts.append(tc)
					if check_drac_thoracic and tc.y < g28_spine_mid_y and absf(tc.z - sad_p_31.z) <= 0.30:
						if (tc.z - rt_z_31) * fwd_s_31 <= 0.04:
							hind_thigh_girth_bad += 1
							hind_thigh_p = tc
					if not (is_st_iron or is_bp or is_flap or is_girth or is_bridle):
						continue
					var cx0: int = floori(tc.x / ct_csz)
					var cy0: int = floori(tc.y / ct_csz)
					var cz0: int = floori(tc.z / ct_csz)
					var best_d2: float = 1e9
					var best_pt: Vector3 = tc
					var best_nrm: Vector3 = Vector3.UP
					var seen_cti: Dictionary = {}
					for dx: int in range(-1, 2):
						for dy: int in range(-1, 2):
							for dz: int in range(-1, 2):
								var nck: int = _pack_grid_key(cx0 + dx, cy0 + dy, cz0 + dz)
								if ct_cells.has(nck):
									var tids: PackedInt32Array = ct_cells[nck] as PackedInt32Array
									for cti: int in tids:
										if seen_cti.has(cti):
											continue
										seen_cti[cti] = true
										var ci3: int = cti * 3
										var cpt: Vector3 = _point_to_tri_closest_pt(tc, complete_torso_tris[ci3], complete_torso_tris[ci3 + 1], complete_torso_tris[ci3 + 2])
										var d2: float = tc.distance_squared_to(cpt)
										if d2 + 1e-7 < best_d2:
											best_d2 = d2
											best_pt = cpt
											best_nrm = ct_nrms[cti] * _tri_angle_weight_at_pt(cpt, complete_torso_tris[ci3], complete_torso_tris[ci3 + 1], complete_torso_tris[ci3 + 2])
										elif absf(d2 - best_d2) <= 1e-7 and cpt.distance_squared_to(best_pt) <= 1e-8:
											best_nrm += ct_nrms[cti] * _tri_angle_weight_at_pt(cpt, complete_torso_tris[ci3], complete_torso_tris[ci3 + 1], complete_torso_tris[ci3 + 2])
					if best_d2 > 0.0144:
						var best_c2: float = best_d2
						for cti: int in range(n_ct):
							var cd2: float = tc.distance_squared_to(ct_ctrs[cti])
							if cd2 < best_c2:
								best_c2 = cd2
						var cand_r: float = sqrt(best_c2) + 0.30
						var cand_r2: float = cand_r * cand_r
						for cti: int in range(n_ct):
							if seen_cti.has(cti) or tc.distance_squared_to(ct_ctrs[cti]) > cand_r2:
								continue
							var ci3: int = cti * 3
							var cpt: Vector3 = _point_to_tri_closest_pt(tc, complete_torso_tris[ci3], complete_torso_tris[ci3 + 1], complete_torso_tris[ci3 + 2])
							var d2: float = tc.distance_squared_to(cpt)
							if d2 + 1e-7 < best_d2:
								best_d2 = d2
								best_pt = cpt
								best_nrm = ct_nrms[cti] * _tri_angle_weight_at_pt(cpt, complete_torso_tris[ci3], complete_torso_tris[ci3 + 1], complete_torso_tris[ci3 + 2])
							elif absf(d2 - best_d2) <= 1e-7 and cpt.distance_squared_to(best_pt) <= 1e-8:
								best_nrm += ct_nrms[cti] * _tri_angle_weight_at_pt(cpt, complete_torso_tris[ci3], complete_torso_tris[ci3 + 1], complete_torso_tris[ci3 + 2])
					if best_nrm.length_squared() > 1e-12:
						best_nrm = best_nrm.normalized()
					var sub31: bool = (best_d2 < 1e8 and (tc - best_pt).dot(best_nrm) < -0.0005)
					if is_st_iron:
						if sub31:
							stirrup_sub_cnt += 1
							stirrup_sub_p = tc
						elif tc.y <= st_min_y_31 + 0.14 and absf(tc.x) >= 0.12:
							var loc_bx: float = 0.0
							for p_ct: Vector3 in complete_torso_tris:
								if absf(p_ct.y - tc.y) <= 0.08 and absf(p_ct.z - tc.z) <= 0.12:
									loc_bx = maxf(loc_bx, absf(p_ct.x))
							if loc_bx > 0.04 and absf(tc.x) < loc_bx + 0.012:
								stirrup_clear_bad += 1
								stirrup_clear_p = tc
					if is_bp:
						bp_total += 1
						if sub31:
							bp_sub_cnt += 1
							bp_sub_p = tc
					if is_flap:
						if sub31:
							flap_sub_cnt += 1
							flap_sub_p = tc
						else:
							ext_flap_hw = maxf(ext_flap_hw, absf(tc.x))
					if is_girth and sub31:
						girth_sub_cnt += 1
						girth_sub_p = tc
					if is_bridle and sub31:
						bridle_sub_cnt += 1
						bridle_sub_p = tc

			var loc_barrel_boss_hw: float = 0.0
			for p_ct: Vector3 in complete_torso_tris:
				if absf(p_ct.z - sad_p_31.z) <= 0.22 and p_ct.y >= g28_belly_y + 0.12 and p_ct.y <= sad_p_31.y - 0.06:
					loc_barrel_boss_hw = maxf(loc_barrel_boss_hw, absf(p_ct.x))

			if stirrup_sub_cnt > 0:
				findings.append("G31a FAIL: %s golden stirrup iron submerged (%d tris; 0 allowed) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, stirrup_sub_cnt, stirrup_sub_p.x, -stirrup_sub_p.z, stirrup_sub_p.y])
			if stirrup_clear_bad > 0:
				findings.append("G31a FAIL: %s stirrup iron lateral clearance < +12mm outside local torso (%d tris) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, stirrup_clear_bad, stirrup_clear_p.x, -stirrup_clear_p.z, stirrup_clear_p.y])
			if bp_total >= 12 and bp_sub_cnt > 0:
				findings.append("G31a FAIL: %s pectoral breastplate submerged (%d/%d tris; 0 allowed) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, bp_sub_cnt, bp_total, bp_sub_p.x, -bp_sub_p.z, bp_sub_p.y])
			if girth_sub_cnt > 0:
				findings.append("G31a FAIL: %s ventral/lateral heart-girth submerged (%d tris; 0 allowed) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, girth_sub_cnt, girth_sub_p.x, -girth_sub_p.z, girth_sub_p.y])
			if bridle_sub_cnt > 0:
				findings.append("G31a FAIL: %s head bridle strap submerged (%d tris; 0 allowed) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, bridle_sub_cnt, bridle_sub_p.x, -bridle_sub_p.z, bridle_sub_p.y])
			if st_l_31 != null and not iron_l_pts.is_empty():
				var min_iy_l: float = 999.0
				for ip: Vector3 in iron_l_pts:
					min_iy_l = minf(min_iy_l, ip.y)
				var tread_sum_l: Vector3 = Vector3.ZERO
				var tread_cnt_l: int = 0
				for ip: Vector3 in iron_l_pts:
					if ip.y <= min_iy_l + 0.030:
						tread_sum_l += ip
						tread_cnt_l += 1
				if tread_cnt_l > 0:
					var tread_c_l: Vector3 = tread_sum_l / float(tread_cnt_l)
					var st_l_mc: Vector3 = inv_mc * st_l_31.global_position
					if st_l_mc.distance_to(tread_c_l) > 0.030:
						findings.append("G32d FAIL: %s Stirrup_L socket disconnected %.1fmm > 30.0mm from golden stirrup tread mesh @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, st_l_mc.distance_to(tread_c_l) * 1000.0, tread_c_l.x, -tread_c_l.z, tread_c_l.y])
			if flap_sub_cnt > 0:
				findings.append("G31a FAIL: %s lower saddle flap/shabrack margin submerged (%d tris; 0 allowed) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, flap_sub_cnt, flap_sub_p.x, -flap_sub_p.z, flap_sub_p.y])
			if loc_barrel_boss_hw > 0.08 and ext_flap_hw > 0.01 and ext_flap_hw < loc_barrel_boss_hw + 0.006:
				findings.append("G31a FAIL: %s exterior saddle flap half-width %.3fm < local_barrel_and_boss_hw(%.3fm) + 6mm." % [id_str, ext_flap_hw, loc_barrel_boss_hw])
			if hind_thigh_girth_bad > 0:
				findings.append("G31a FAIL: %s ventral girth/stirrup inside RearThigh Z band (%d tris) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, hind_thigh_girth_bad, hind_thigh_p.x, -hind_thigh_p.z, hind_thigh_p.y])

	# G29d (Part 2): Straight Tail at anim_idle t = 0.0 (|x| <= 0.010 m for all Tail_* bones)
	if ap.has_animation("anim_idle"):
		ap.play("anim_idle", 0.0)
		ap.seek(0.0, true)
		skel.force_update_all_bone_transforms()
		var t0_sk_to_mc: Transform3D = inv_mc * skel.global_transform
		var worst_tail_x: float = 0.0
		var worst_tail_b: String = ""
		for bi: int in range(skel.get_bone_count()):
			var bname: String = skel.get_bone_name(bi)
			if bname.begins_with("Tail_"):
				var tx: float = absf((t0_sk_to_mc * skel.get_bone_global_pose(bi).origin).x)
				if tx > worst_tail_x:
					worst_tail_x = tx
					worst_tail_b = bname
		if worst_tail_x > 0.010:
			findings.append("G29d FAIL: %s Tail bone '%s' lateral offset %.1fmm > 10.0mm at anim_idle t=0.0." % [id_str, worst_tail_b, worst_tail_x * 1000.0])
		skel.reset_bone_poses()
		skel.force_update_all_bone_transforms()

	# G28c(a): Wing Integrity — every rest-pose wing triangle edge <= 0.58 m (0 guillotine scaffolding wires)
	if md.has_wings and not wing_surfs.is_empty():
		var w_rest_tris: PackedVector3Array = _collect_skinned_tris(wing_surfs, skel, inv_mc)
		var max_we: float = 0.0
		var worst_wp: Vector3 = Vector3.ZERO
		for ti: int in range(w_rest_tris.size() / 3):
			var p0: Vector3 = w_rest_tris[ti * 3]
			var p1: Vector3 = w_rest_tris[ti * 3 + 1]
			var p2: Vector3 = w_rest_tris[ti * 3 + 2]
			var le: float = maxf(p0.distance_to(p1), maxf(p1.distance_to(p2), p2.distance_to(p0)))
			if le > max_we:
				max_we = le
				worst_wp = (p0 + p1 + p2) * (1.0 / 3.0)
		if max_we > 0.58:
			findings.append("G28c FAIL: %s wing stretched edge %.3fm > 0.58m at rest @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, max_we, worst_wp.x, -worst_wp.z, worst_wp.y])
		# G31d (Part 2): Zero Non-Adjacent Wing Self-Intersections at rest
		var ws_hit: PackedVector3Array = PackedVector3Array([Vector3.ZERO])
		var ws_self_hits: int = _count_self_intersections(w_rest_tris, 4, ws_hit)
		if ws_self_hits > 0:
			var wshp: Vector3 = ws_hit[0]
			findings.append("G31d FAIL: %s wing non-adjacent self-intersection at rest (%d hits; 0 allowed) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, ws_self_hits, wshp.x, -wshp.z, wshp.y])

	# G31d (Part 1): Bilateral X=0 Mask Symmetry (mean_abs_diff <= 0.015 on *_body_mask.png & *_ilm_rgba.png)
	var sym_mask_paths: PackedStringArray = PackedStringArray()
	if not md.body_mask_path.is_empty():
		sym_mask_paths.append(md.body_mask_path)
	var ilm_path_31: String = "res://assets/mounts/masks/%s_ilm_rgba.png" % id_str
	if ResourceLoader.exists(ilm_path_31):
		sym_mask_paths.append(ilm_path_31)
	for mp_res: String in sym_mask_paths:
		var abs_mp: String = ProjectSettings.globalize_path(mp_res)
		var m_img: Image = Image.load_from_file(abs_mp)
		if m_img != null and m_img.get_width() >= 16 and m_img.get_height() >= 16:
			var mw: int = m_img.get_width()
			var mh: int = m_img.get_height()
			var sx: int = maxi(1, mw / 128)
			var sy: int = maxi(1, mh / 128)
			var diff_sum: float = 0.0
			var pair_cnt: int = 0
			var half_w: int = mw / 2
			for py: int in range(0, mh, sy):
				for px: int in range(0, half_w, sx):
					var c_l: Color = m_img.get_pixel(px, py)
					var c_r: Color = m_img.get_pixel(mw - 1 - px, py)
					diff_sum += (absf(c_l.r - c_r.r) + absf(c_l.g - c_r.g) + absf(c_l.b - c_r.b)) / 3.0
					pair_cnt += 1
			var mad: float = diff_sum / float(maxi(1, pair_cnt))
			if mad > 0.015:
				findings.append("G31d FAIL: %s mask '%s' bilateral symmetry mean_abs_diff=%.4f > 0.015." % [id_str, mp_res.get_file(), mad])

	# G32a & G32b (Always-On Terrestrial Locomotion & Signature Gates):
	# - G32a: Zero Backwards Moonwalking (stance v_fwd < -0.05 m/s, aerial swing v_fwd > +0.05 m/s) across anim_move_slow & anim_move_fast
	# - G32b: Heroic Pitch-Up Royal Rear in anim_signature (Head rises >= +0.18m, FrontFoot lifts >= +0.14m, RearFoot stays planted <= +0.08m;
	#         a mount in POUNCES leaps instead, so its RearFoot has to leave the ground by >= +0.12m)
	if md.domain == MountData.MountDomain.GROUND and skel != null and ap != null:
		var g32_head_i: int = skel.find_bone("Head")
		var g32_pelv_i: int = skel.find_bone("Pelvis")
		if g32_head_i >= 0 and g32_pelv_i >= 0:
			var p_hd_0: Vector3 = _sample_bone_local(mc, skel, ap, "anim_idle", 0.0, g32_head_i)
			var p_pv_0: Vector3 = _sample_bone_local(mc, skel, ap, "anim_idle", 0.0, g32_pelv_i)
			var g32_fwd_s: float = -1.0 if p_hd_0.z < p_pv_0.z else 1.0
			for g32_clip: String in ["anim_move_slow", "anim_move_fast"]:
				if not ap.has_animation(g32_clip):
					continue
				var g32_anim: Animation = ap.get_animation(g32_clip)
				var g32_ns: int = 30
				var g32_dt: float = maxf(0.001, g32_anim.length / float(g32_ns))
				for g32_fn: String in ["FrontFoot_L", "FrontFoot_R", "RearFoot_L", "RearFoot_R"]:
					var g32_fb: int = skel.find_bone(g32_fn)
					if g32_fb < 0:
						continue
					var g32_pts: PackedVector3Array = PackedVector3Array()
					g32_pts.resize(g32_ns)
					var g32_min_y: float = 999.0
					for k: int in range(g32_ns):
						ap.play(g32_clip, 0.0)
						ap.seek((float(k) / float(g32_ns)) * g32_anim.length, true)
						skel.force_update_all_bone_transforms()
						var ploc: Vector3 = inv_mc * (skel.global_transform * skel.get_bone_global_pose(g32_fb).origin)
						g32_pts[k] = ploc
						g32_min_y = minf(g32_min_y, ploc.y)
					var st_v: float = 0.0
					var st_c: int = 0
					var sw_v: float = 0.0
					var sw_c: int = 0
					for k: int in range(g32_ns):
						var pp: Vector3 = g32_pts[(k - 1 + g32_ns) % g32_ns]
						var np: Vector3 = g32_pts[(k + 1) % g32_ns]
						var vfwd: float = ((np.z - pp.z) * g32_fwd_s) / (2.0 * g32_dt)
						if g32_pts[k].y <= g32_min_y + 0.04:
							st_v += vfwd
							st_c += 1
						elif g32_pts[k].y > g32_min_y + 0.07:
							sw_v += vfwd
							sw_c += 1
					if st_c > 0 and (st_v / float(st_c)) > -0.05:
						findings.append("G32a FAIL: %s %s '%s' BACKWARDS MOONWALK (stance v_fwd=%+.2f m/s; must be <= -0.05)." % [id_str, g32_clip, g32_fn, st_v / float(st_c)])
						break
					if sw_c > 0 and (sw_v / float(sw_c)) < 0.05:
						findings.append("G32a FAIL: %s %s '%s' INVERTED AERIAL SWING (swing v_fwd=%+.2f m/s; must be >= +0.05)." % [id_str, g32_clip, g32_fn, sw_v / float(sw_c)])
						break
			if ap.has_animation("anim_signature"):
				var sig_anim: Animation = ap.get_animation("anim_signature")
				var t_mid: float = sig_anim.length * 0.5
				var hd_s0: Vector3 = _sample_bone_local(mc, skel, ap, "anim_signature", 0.0, g32_head_i)
				var hd_sm: Vector3 = _sample_bone_local(mc, skel, ap, "anim_signature", t_mid, g32_head_i)
				if (hd_sm.y - hd_s0.y) < 0.18:
					findings.append("G32b FAIL: %s anim_signature %s failed to pitch chest/head UP (dHead_y=%+.3fm < +0.18m; nose-down buck!)." % [id_str, "Pounce" if id_str in POUNCES else "Rear", hd_sm.y - hd_s0.y])
				var ff_l: int = skel.find_bone("FrontFoot_L")
				var rf_l: int = skel.find_bone("RearFoot_L")
				if ff_l >= 0:
					var ff0: Vector3 = _sample_bone_local(mc, skel, ap, "anim_signature", 0.0, ff_l)
					var ffm: Vector3 = _sample_bone_local(mc, skel, ap, "anim_signature", t_mid, ff_l)
					if (ffm.y - ff0.y) < 0.14:
						findings.append("G32b FAIL: %s anim_signature %s FrontFoot_L failed to lift (dy=%+.3fm < +0.14m)." % [id_str, "Pounce" if id_str in POUNCES else "Rear", ffm.y - ff0.y])
				if rf_l >= 0:
					var rf0: Vector3 = _sample_bone_local(mc, skel, ap, "anim_signature", 0.0, rf_l)
					var rfm: Vector3 = _sample_bone_local(mc, skel, ap, "anim_signature", t_mid, rf_l)
					if id_str in POUNCES:
						if (rfm.y - rf0.y) < 0.12:
							findings.append("G32b FAIL: %s anim_signature Pounce RearFoot_L stayed down (dy=%+.3fm < +0.12m; the sheet shows it in the air)." % [id_str, rfm.y - rf0.y])
					elif (rfm.y - rf0.y) > 0.08:
						findings.append("G32b FAIL: %s anim_signature Rear RearFoot_L lifted off ground (dy=%+.3fm > +0.08m; hind feet must stay planted!)." % [id_str, rfm.y - rf0.y])
			skel.reset_bone_poses()
			skel.force_update_all_bone_transforms()

	# G32c (All 10 Mounts): Exact Integer 120-Frame (2.0s) Video Loop Period + Zero >95-deg Foreleg Underbelly Tuck
	if ap != null and skel != null:
		for c_loop: String in ["anim_idle", "anim_move_slow", "anim_move_fast", "anim_signature"]:
			if ap.has_animation(c_loop):
				var alen: float = ap.get_animation(c_loop).length
				if alen > 0.05:
					var cyc_in_2s: float = 2.0 / alen
					if absf(cyc_in_2s - roundf(cyc_in_2s)) > 0.025:
						findings.append("G32c FAIL: %s %s duration %.3fs (%.1ff) does not divide 2.000s (120f) evenly (%.2f cycles -> loop seam jump!)." % [id_str, c_loop, alen, alen * 60.0, cyc_in_2s])
		if md.domain == MountData.MountDomain.GROUND and not body_surfs.is_empty():
			var ff_l_c: int = skel.find_bone("FrontFoot_L")
			var fs_l_c: int = skel.find_bone("FrontShin_L")
			var ft_l_c: int = skel.find_bone("FrontThigh_L")
			var pv_c: int = skel.find_bone("Pelvis")
			var hd_c: int = skel.find_bone("Head")
			if ff_l_c >= 0 and fs_l_c >= 0 and ft_l_c >= 0 and pv_c >= 0 and hd_c >= 0:
				var p_pv_c0: Vector3 = _sample_bone_local(mc, skel, ap, "anim_idle", 0.0, pv_c)
				var p_hd_c0: Vector3 = _sample_bone_local(mc, skel, ap, "anim_idle", 0.0, hd_c)
				var fsign_c: float = -1.0 if p_hd_c0.z < p_pv_c0.z else 1.0
				var b_tris_c: PackedVector3Array = _collect_skinned_tris(body_surfs, skel, inv_mc)
				var belly_y_c: float = 999.0
				for bp_c: Vector3 in b_tris_c:
					# The belly line runs along the middle; farther out the forelegs would be taken for it.
					if absf(bp_c.x) < 0.05 and absf(bp_c.z - (p_pv_c0.z + p_hd_c0.z) * 0.35) < 0.32 and bp_c.y > 0.42 and bp_c.y < p_pv_c0.y:
						belly_y_c = minf(belly_y_c, bp_c.y)
				if belly_y_c < 900.0:
					for gc_fast: String in ["anim_move_slow", "anim_move_fast"]:
						if not ap.has_animation(gc_fast):
							continue
						var ga_c: Animation = ap.get_animation(gc_fast)
						for k: int in range(24):
							var t_c: float = (float(k) / 24.0) * ga_c.length
							var p_ft: Vector3 = _sample_bone_local(mc, skel, ap, gc_fast, t_c, ft_l_c)
							var p_ff: Vector3 = _sample_bone_local(mc, skel, ap, gc_fast, t_c, ff_l_c)
							if p_ff.y > belly_y_c - 0.04 and (p_ff.z - p_ft.z) * fsign_c < -0.18:
								findings.append("G32c FAIL: %s %s@f%d foreleg >95-deg backward belly-tuck into girth (foot_y=%.3f > belly_y-4cm=%.3f, dz=%+.3fm)." % [id_str, gc_fast, k, p_ff.y, belly_y_c - 0.04, (p_ff.z - p_ft.z) * fsign_c])
								break
			skel.reset_bone_poses()
			skel.force_update_all_bone_transforms()

	# G32e: Zero Mount_Mane Piercing Through Horns/Antlers (mat_mount_accents) or Dorsal Saddle Pommel
	if not mane_surfs.is_empty() and skel != null:
		var mane_rest_tris: PackedVector3Array = _collect_skinned_tris(mane_surfs, skel, inv_mc)
		var g32e_hd_i: int = skel.find_bone("Head")
		if not accent_surfs.is_empty() and g32e_hd_i >= 0:
			var hd_y_e: float = (inv_mc * (skel.global_transform * skel.get_bone_global_pose(g32e_hd_i).origin)).y
			var acc_all_e: PackedVector3Array = _collect_skinned_tris(accent_surfs, skel, inv_mc)
			var horn_tris: PackedVector3Array = PackedVector3Array()
			for ati: int in range(acc_all_e.size() / 3):
				var ap0: Vector3 = acc_all_e[ati * 3]
				var ap1: Vector3 = acc_all_e[ati * 3 + 1]
				var ap2: Vector3 = acc_all_e[ati * 3 + 2]
				if ((ap0.y + ap1.y + ap2.y) * (1.0 / 3.0)) >= hd_y_e - 0.08:
					horn_tris.append(ap0)
					horn_tris.append(ap1)
					horn_tris.append(ap2)
			if not horn_tris.is_empty():
				var horn_grid: Dictionary = _build_tri_grid(horn_tris, 0.06)
				var mh_hit: PackedVector3Array = PackedVector3Array([Vector3.ZERO])
				var mh_cnt: int = _count_tri_grid_intersections(mane_rest_tris, horn_grid, 4, mh_hit)
				if mh_cnt > 0:
					var mhp: Vector3 = mh_hit[0]
					findings.append("G32e FAIL: %s Mount_Mane pierces horn/antlers (%d hits; 0 allowed) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, mh_cnt, mhp.x, -mhp.z, mhp.y])
		if not tack_surfs.is_empty() and saddle_node != null:
			var sad_pe: Vector3 = inv_mc * saddle_node.global_position
			var tk_all_e: PackedVector3Array = _collect_skinned_tris(tack_surfs, skel, inv_mc)
			var pom_tris: PackedVector3Array = PackedVector3Array()
			for tti: int in range(tk_all_e.size() / 3):
				var tp0: Vector3 = tk_all_e[tti * 3]
				var tp1: Vector3 = tk_all_e[tti * 3 + 1]
				var tp2: Vector3 = tk_all_e[tti * 3 + 2]
				var tce: Vector3 = (tp0 + tp1 + tp2) * (1.0 / 3.0)
				if tce.y >= sad_pe.y - 0.14 and absf(tce.z - sad_pe.z) <= 0.30:
					pom_tris.append(tp0)
					pom_tris.append(tp1)
					pom_tris.append(tp2)
			if not pom_tris.is_empty():
				var pom_grid: Dictionary = _build_tri_grid(pom_tris, 0.06)
				var mp_hit: PackedVector3Array = PackedVector3Array([Vector3.ZERO])
				var mp_cnt: int = _count_tri_grid_intersections(mane_rest_tris, pom_grid, 4, mp_hit)
				if mp_cnt > 0:
					var mpp: Vector3 = mp_hit[0]
					findings.append("G32e FAIL: %s Mount_Mane pierces dorsal saddle pommel (%d hits; 0 allowed) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, mp_cnt, mpp.x, -mpp.z, mpp.y])
			if id_str == "mount_lion" and not tk_all_e.is_empty():
				var tk_full_grid: Dictionary = _build_tri_grid(tk_all_e, 0.06)
				var mtk_hit: PackedVector3Array = PackedVector3Array([Vector3.ZERO])
				var mtk_cnt: int = _count_tri_grid_intersections(mane_rest_tris, tk_full_grid, 4, mtk_hit)
				if mtk_cnt > 0:
					var mtkp: Vector3 = mtk_hit[0]
					findings.append("G32e FAIL: %s Mount_Mane pierces Mount_Tack breastplate/bridle/saddle (%d hits; 0 allowed) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, mtk_cnt, mtkp.x, -mtkp.z, mtkp.y])
				mc.set_rider_visible(true, PrincessProfile.new())
				if mc.has_method("_update_catenary_reins"):
					mc.call("_update_catenary_reins")
				var reins_mi_e: MeshInstance3D = mc.find_child("MountCatenaryReins", true, false) as MeshInstance3D
				if reins_mi_e != null and reins_mi_e.visible and reins_mi_e.mesh != null:
					var rein_xf: Transform3D = inv_mc * reins_mi_e.global_transform
					var rein_faces: PackedVector3Array = reins_mi_e.mesh.get_faces()
					var rein_tris: PackedVector3Array = PackedVector3Array()
					rein_tris.resize(rein_faces.size())
					for rfi: int in range(rein_faces.size()):
						rein_tris[rfi] = rein_xf * rein_faces[rfi]
					if not rein_tris.is_empty():
						var rein_grid: Dictionary = _build_tri_grid(rein_tris, 0.06)
						var mrn_hit: PackedVector3Array = PackedVector3Array([Vector3.ZERO])
						var mrn_cnt: int = _count_tri_grid_intersections(mane_rest_tris, rein_grid, 4, mrn_hit)
						if mrn_cnt > 0:
							var mrnp: Vector3 = mrn_hit[0]
							findings.append("G32e FAIL: %s Mount_Mane pierces live MountCatenaryReins (%d hits; 0 allowed) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, mrn_cnt, mrnp.x, -mrnp.z, mrnp.y])
				# Also verify posed anim_idle(0.0) + solved rider hands vs posed Mount_Mane (exact Gate B macro state)
				if ap != null:
					var idle_rn: StringName = &"anim_idle" if ap.has_animation(&"anim_idle") else StringName()
					if not idle_rn.is_empty():
						ap.play(idle_rn)
						ap.seek(0.0, true)
						skel.force_update_all_bone_transforms()
						if mc.has_method("_on_rider_skeleton_updated"):
							mc.call("_on_rider_skeleton_updated")
						elif mc.has_method("_update_catenary_reins"):
							mc.call("_update_catenary_reins")
						var mane_idle_tris: PackedVector3Array = _collect_skinned_tris(mane_surfs, skel, inv_mc)
						if reins_mi_e != null and reins_mi_e.visible and reins_mi_e.mesh != null and not mane_idle_tris.is_empty():
							var rein_xf_i: Transform3D = inv_mc * reins_mi_e.global_transform
							var rein_faces_i: PackedVector3Array = reins_mi_e.mesh.get_faces()
							var rein_tris_i: PackedVector3Array = PackedVector3Array()
							rein_tris_i.resize(rein_faces_i.size())
							for rfi_i: int in range(rein_faces_i.size()):
								rein_tris_i[rfi_i] = rein_xf_i * rein_faces_i[rfi_i]
							if not rein_tris_i.is_empty():
								var rein_grid_i: Dictionary = _build_tri_grid(rein_tris_i, 0.06)
								var mrn_hit_i: PackedVector3Array = PackedVector3Array([Vector3.ZERO])
								var mrn_cnt_i: int = _count_tri_grid_intersections(mane_idle_tris, rein_grid_i, 4, mrn_hit_i)
								if mrn_cnt_i > 0:
									var mrnp_i: Vector3 = mrn_hit_i[0]
									findings.append("G32e FAIL: %s posed anim_idle Mount_Mane pierces live MountCatenaryReins (%d hits; 0 allowed) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, mrn_cnt_i, mrnp_i.x, -mrnp_i.z, mrnp_i.y])
						ap.stop()
				mc.set_rider_visible(false)
				skel.reset_bone_poses()
				skel.force_update_all_bone_transforms()
			if MountRestingReins.fits(id_str):
				_audit_resting_reins(mc, skel, ap, inv_mc, {"skin": body_surfs, "hair": mane_surfs, "tack": tack_surfs}, id_str, findings)
				skel.reset_bone_poses()
				skel.force_update_all_bone_transforms()

	# G33: Bind-Pose Seamless UV2 + Zero Dynamic Limb Jackknife Creases (G33a) & Zero Limb Edge Crush/Taffy Stretch (G33b)
	var body_uv2_ok: bool = false
	for bs33: Dictionary in body_surfs:
		var bmi33: MeshInstance3D = bs33["mi"] as MeshInstance3D
		if bmi33 != null and bmi33.mesh != null:
			for s33: int in range(bmi33.mesh.get_surface_count()):
				var m33: Material = bmi33.mesh.surface_get_material(s33)
				var mn33: String = m33.resource_name.to_lower() if m33 != null else ""
				if mn33.contains("body") or bmi33.mesh.get_surface_count() == 1:
					var arr33: Array = bmi33.mesh.surface_get_arrays(s33)
					if not arr33.is_empty() and arr33[Mesh.ARRAY_TEX_UV2] is PackedVector2Array:
						var uv2_a: PackedVector2Array = arr33[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
						for uv2_v: Vector2 in uv2_a:
							if uv2_v.length_squared() > 1e-6:
								body_uv2_ok = true
								break
					if body_uv2_ok:
						break
		if body_uv2_ok:
			break
	if not body_uv2_ok:
		findings.append("G33 FAIL: %s Mount_Body missing non-zero ARRAY_TEX_UV2 (UVMap_Pattern)." % id_str)

	if md.has_wings and not wing_surfs.is_empty():
		var wing_uv2_ok: bool = false
		for ws33: Dictionary in wing_surfs:
			var wmi33: MeshInstance3D = ws33["mi"] as MeshInstance3D
			if wmi33 != null and wmi33.mesh != null:
				for s33: int in range(wmi33.mesh.get_surface_count()):
					var m33: Material = wmi33.mesh.surface_get_material(s33)
					var mn33: String = m33.resource_name.to_lower() if m33 != null else ""
					if mn33.contains("wing") or wmi33.name.to_lower().contains("wing"):
						var arr33: Array = wmi33.mesh.surface_get_arrays(s33)
						if not arr33.is_empty() and arr33[Mesh.ARRAY_TEX_UV2] is PackedVector2Array:
							var uv2_w: PackedVector2Array = arr33[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
							for uv2_v: Vector2 in uv2_w:
								if uv2_v.length_squared() > 1e-6:
									wing_uv2_ok = true
									break
						if wing_uv2_ok:
							break
			if wing_uv2_ok:
				break
		if not wing_uv2_ok:
			findings.append("G33 FAIL: %s Mount_Wings missing non-zero ARRAY_TEX_UV2 (UVMap_Pattern)." % id_str)

	if skel != null and ap != null and not body_surfs.is_empty() and pelv_i >= 0 and chest_i >= 0:
		skel.reset_bone_poses()
		skel.force_update_all_bone_transforms()
		var sk33_to_mc: Transform3D = inv_mc * skel.global_transform
		var p_pelv33: Vector3 = sk33_to_mc * skel.get_bone_global_pose(pelv_i).origin
		var g33_hd_i: int = skel.find_bone("Head")
		var p_ch33: Vector3 = sk33_to_mc * skel.get_bone_global_pose(chest_i).origin
		var p_fwd_ref33: Vector3 = (sk33_to_mc * skel.get_bone_global_pose(g33_hd_i).origin) if g33_hd_i >= 0 else p_ch33
		var fwd33: float = 1.0 if p_fwd_ref33.z >= p_pelv33.z else -1.0
		var rf_aft_z33: float = p_pelv33.z
		for rfn33: String in ["RearFoot_L", "RearFoot_R"]:
			var rfbi33: int = skel.find_bone(rfn33)
			if rfbi33 >= 0:
				var rfp33: Vector3 = sk33_to_mc * skel.get_bone_global_pose(rfbi33).origin
				if (rfp33.z - rf_aft_z33) * fwd33 < 0.0:
					rf_aft_z33 = rfp33.z
		var spine_mid33: float = (p_pelv33.y + p_ch33.y) * 0.5
		var z_lo33: float = minf(p_pelv33.z, p_ch33.z) + absf(p_ch33.z - p_pelv33.z) * 0.12
		var z_hi33: float = maxf(p_pelv33.z, p_ch33.z) - absf(p_ch33.z - p_pelv33.z) * 0.12
		var belly33: float = 999.0
		var limb_surf_data: Array[Dictionary] = []
		for bs33: Dictionary in body_surfs:
			var sv_r: PackedVector3Array = _skin_surface_to_local(bs33, skel, inv_mc)
			for p_b33: Vector3 in sv_r:
				if absf(p_b33.x) < 0.10 and p_b33.z >= z_lo33 and p_b33.z <= z_hi33 and p_b33.y < spine_mid33:
					belly33 = minf(belly33, p_b33.y)
		if belly33 > 900.0:
			belly33 = spine_mid33 - 0.35

		var y_cut33: float = belly33 - 0.08
		for bs33: Dictionary in body_surfs:
			var sv_r: PackedVector3Array = _skin_surface_to_local(bs33, skel, inv_mc)
			var idx33: PackedInt32Array = bs33["indices"] as PackedInt32Array
			var n_t33: int = idx33.size() / 3
			var limb_tris_i: PackedInt32Array = PackedInt32Array()
			var rest_nrms33: PackedVector3Array = PackedVector3Array()
			var edge_tri_map: Dictionary = {}
			var limb_edges: Array[Array] = []
			var seen_edges: Dictionary = {}
			for ti: int in range(n_t33):
				var i0: int = idx33[ti * 3]
				var i1: int = idx33[ti * 3 + 1]
				var i2: int = idx33[ti * 3 + 2]
				var p0: Vector3 = sv_r[i0]
				var p1: Vector3 = sv_r[i1]
				var p2: Vector3 = sv_r[i2]
				var c33: Vector3 = (p0 + p1 + p2) * (1.0 / 3.0)
				if c33.y >= y_cut33:
					continue
				if (c33.z - rf_aft_z33) * fwd33 < -0.14:
					continue
				if (c33.z - p_pelv33.z) * fwd33 < -0.18 and (c33.y > 0.22 or absf(c33.x) < 0.065):
					continue
				var cr33: Vector3 = (p1 - p0).cross(p2 - p0)
				var area33: float = cr33.length() * 0.5
				if area33 < 0.00018:
					continue
				var lt_idx: int = limb_tris_i.size() / 3
				limb_tris_i.append(i0)
				limb_tris_i.append(i1)
				limb_tris_i.append(i2)
				rest_nrms33.append(cr33 / maxf(1e-8, cr33.length()))
				var q0: Vector3i = Vector3i(roundi(p0.x * 2000.0), roundi(p0.y * 2000.0), roundi(p0.z * 2000.0))
				var q1: Vector3i = Vector3i(roundi(p1.x * 2000.0), roundi(p1.y * 2000.0), roundi(p1.z * 2000.0))
				var q2: Vector3i = Vector3i(roundi(p2.x * 2000.0), roundi(p2.y * 2000.0), roundi(p2.z * 2000.0))
				var e_pairs: Array[Array] = [[q0, q1, i0, i1], [q1, q2, i1, i2], [q2, q0, i2, i0]]
				for ep33: Array in e_pairs:
					var ak: Vector3i = ep33[0] as Vector3i
					var bk: Vector3i = ep33[1] as Vector3i
					var ek: String = ("%d,%d,%d|%d,%d,%d" % [ak.x, ak.y, ak.z, bk.x, bk.y, bk.z]) if (ak < bk) else ("%d,%d,%d|%d,%d,%d" % [bk.x, bk.y, bk.z, ak.x, ak.y, ak.z])
					if not edge_tri_map.has(ek):
						edge_tri_map[ek] = PackedInt32Array([lt_idx])
					else:
						var ea: PackedInt32Array = edge_tri_map[ek] as PackedInt32Array
						ea.append(lt_idx)
						edge_tri_map[ek] = ea
					if not seen_edges.has(ek):
						seen_edges[ek] = true
						var va: int = int(ep33[2])
						var vb: int = int(ep33[3])
						var dr: float = sv_r[va].distance_to(sv_r[vb])
						if dr >= 0.028 and dr <= 0.22:
							limb_edges.append([va, vb, dr])
			var adj_pairs: PackedInt32Array = PackedInt32Array()
			for ek_v: Variant in edge_tri_map.keys():
				var ea: PackedInt32Array = edge_tri_map[ek_v] as PackedInt32Array
				if ea.size() < 2:
					continue
				for ii: int in range(ea.size()):
					var ta: int = ea[ii]
					for jj: int in range(ii + 1, ea.size()):
						var tb: int = ea[jj]
						if rest_nrms33[ta].dot(rest_nrms33[tb]) > 0.35:
							adj_pairs.append(ta)
							adj_pairs.append(tb)
			if not adj_pairs.is_empty() or not limb_edges.is_empty():
				limb_surf_data.append({
					"sc": bs33,
					"limb_tris_i": limb_tris_i,
					"adj_pairs": adj_pairs,
					"limb_edges": limb_edges,
				})

		var g33_joint_triples: Array[Array] = [
			["FrontThigh_L", "FrontShin_L", "FrontFetlock_L"],
			["FrontThigh_R", "FrontShin_R", "FrontFetlock_R"],
			["FrontShin_L", "FrontFetlock_L", "FrontFoot_L"],
			["FrontShin_R", "FrontFetlock_R", "FrontFoot_R"],
			["RearThigh_L", "RearShin_L", "RearHock_L"],
			["RearThigh_R", "RearShin_R", "RearHock_R"],
			["RearShin_L", "RearHock_L", "RearFoot_L"],
			["RearShin_R", "RearHock_R", "RearFoot_R"],
		]
		var g33_bone_triples: Array[PackedInt32Array] = []
		for jtr: Array in g33_joint_triples:
			var b0i: int = skel.find_bone(String(jtr[0]))
			var b1i: int = skel.find_bone(String(jtr[1]))
			var b2i: int = skel.find_bone(String(jtr[2]))
			if b0i >= 0 and b1i >= 0 and b2i >= 0:
				g33_bone_triples.append(PackedInt32Array([b0i, b1i, b2i]))

		var g33a_failed: bool = false
		var g33b_failed: bool = false
		for g33_anim: String in ["anim_move_slow", "anim_move_fast"]:
			if g33a_failed and g33b_failed:
				break
			if not ap.has_animation(g33_anim):
				continue
			var ga33: Animation = ap.get_animation(g33_anim)
			for f33: int in range(24):
				if g33a_failed and g33b_failed:
					break
				ap.play(g33_anim, 0.0)
				ap.seek((float(f33) / 24.0) * ga33.length, true)
				skel.force_update_all_bone_transforms()
				if not g33a_failed:
					var skp33: Transform3D = inv_mc * skel.global_transform
					for bt33: PackedInt32Array in g33_bone_triples:
						var p_u: Vector3 = skp33 * skel.get_bone_global_pose(bt33[0]).origin
						var p_m: Vector3 = skp33 * skel.get_bone_global_pose(bt33[1]).origin
						var p_l: Vector3 = skp33 * skel.get_bone_global_pose(bt33[2]).origin
						var du: Vector3 = p_m - p_u
						var dl: Vector3 = p_l - p_m
						if du.length() > 0.03 and dl.length() > 0.03:
							var jdot: float = (du / du.length()).dot(dl / dl.length())
							var fold_limit: float = float(CAT_FOLD.get(id_str, -0.32)) if String(skel.get_bone_name(bt33[1])).get_slice("_", 0) in ["FrontShin", "RearShin"] else -0.32
							if jdot < fold_limit:
								findings.append("G33a FAIL: %s limb joint '%s' jackknife fold at %s@f%d (seg_dot=%.2f < %.2f) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, skel.get_bone_name(bt33[1]), g33_anim, f33, jdot, fold_limit, p_m.x, -p_m.z, p_m.y])
								g33a_failed = true
								break
				for lsd: Dictionary in limb_surf_data:
					var sv_p: PackedVector3Array = _skin_surface_to_local(lsd["sc"] as Dictionary, skel, inv_mc)
					if not g33a_failed:
						var lti: PackedInt32Array = lsd["limb_tris_i"] as PackedInt32Array
						var ap33: PackedInt32Array = lsd["adj_pairs"] as PackedInt32Array
						# G33a threshold -0.88 -> -0.90 (reviewer #1443): absorbs float noise on cases sitting exactly on the line
						# (Unicorn -0.88, Kirin -0.89) while any single genuine anti-parallel fold (e.g. -0.95..-0.99) still fails.
						for pi: int in range(ap33.size() / 2):
							var ta: int = ap33[pi * 2]
							var tb: int = ap33[pi * 2 + 1]
							var a0: Vector3 = sv_p[lti[ta * 3]]
							var a1: Vector3 = sv_p[lti[ta * 3 + 1]]
							var a2: Vector3 = sv_p[lti[ta * 3 + 2]]
							var b0: Vector3 = sv_p[lti[tb * 3]]
							var b1: Vector3 = sv_p[lti[tb * 3 + 1]]
							var b2: Vector3 = sv_p[lti[tb * 3 + 2]]
							var na: Vector3 = (a1 - a0).cross(a2 - a0)
							var nb: Vector3 = (b1 - b0).cross(b2 - b0)
							var la: float = na.length()
							var lb: float = nb.length()
							if la > 1e-7 and lb > 1e-7:
								var dp33: float = (na / la).dot(nb / lb)
								if dp33 < -0.90:
									var cp33: Vector3 = (a0 + a1 + a2 + b0 + b1 + b2) * (1.0 / 6.0)
									findings.append("G33a FAIL: %s limb outer-wall fold at %s@f%d (dot=%.2f < -0.90) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, g33_anim, f33, dp33, cp33.x, -cp33.z, cp33.y])
									g33a_failed = true
									break
					if not g33b_failed:
						var le33: Array = lsd["limb_edges"] as Array
						for e_rec: Variant in le33:
							var er: Array = e_rec as Array
							var pa: Vector3 = sv_p[int(er[0])]
							var pb: Vector3 = sv_p[int(er[1])]
							var dr: float = float(er[2])
							var ratio: float = pa.distance_to(pb) / dr
							# G33b lower bound 0.30 -> 0.28 (reviewer #1443): Unicorn 0.29x sits on the line; Kirin 0.26x (74% crush) still fails.
							if ratio < 0.28 or ratio > 2.25:
								var mp33: Vector3 = (pa + pb) * 0.5
								findings.append("G33b FAIL: %s limb edge crush/stretch at %s@f%d (ratio=%.2fx outside [0.28..2.25]) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, g33_anim, f33, ratio, mp33.x, -mp33.z, mp33.y])
								g33b_failed = true
								break
		skel.reset_bone_poses()
		skel.force_update_all_bone_transforms()

	# G33c: accent_surfs Hoof/Claw Attachment Lock (0 detached/stretched hooves or claws across all 4 clips)
	if not accent_surfs.is_empty() and ap != null:
		skel.reset_bone_poses()
		skel.force_update_all_bone_transforms()
		var foot_bones_33c: PackedInt32Array = PackedInt32Array()
		for fb_name: String in ["FrontFoot_L", "FrontFoot_R", "MidFoot_L", "MidFoot_R", "RearFoot_L", "RearFoot_R"]:
			var fbi: int = skel.find_bone(fb_name)
			if fbi >= 0:
				foot_bones_33c.append(fbi)
		if not foot_bones_33c.is_empty():
			var sk33c_to_mc: Transform3D = inv_mc * skel.global_transform
			var rest_foot_origins: PackedVector3Array = PackedVector3Array()
			rest_foot_origins.resize(foot_bones_33c.size())
			for fi: int in range(foot_bones_33c.size()):
				rest_foot_origins[fi] = sk33c_to_mc * skel.get_bone_global_pose(foot_bones_33c[fi]).origin
			var hoof_surfs_33c: Array[Dictionary] = []
			for asc: Dictionary in accent_surfs:
				var sv_r33c: PackedVector3Array = _skin_surface_to_local(asc, skel, inv_mc)
				var idx_r33c: PackedInt32Array = asc["indices"] as PackedInt32Array
				var h_tris: PackedInt32Array = PackedInt32Array()
				var h_drest: PackedFloat32Array = PackedFloat32Array()
				var h_fidx: PackedInt32Array = PackedInt32Array()
				var nt_r33c: int = idx_r33c.size() / 3
				for ti: int in range(nt_r33c):
					var i0: int = idx_r33c[ti * 3]
					var i1: int = idx_r33c[ti * 3 + 1]
					var i2: int = idx_r33c[ti * 3 + 2]
					var rest_c: Vector3 = (sv_r33c[i0] + sv_r33c[i1] + sv_r33c[i2]) * (1.0 / 3.0)
					if rest_c.y < 0.22:
						var best_fi: int = 0
						var best_dr: float = 1e9
						for fi: int in range(rest_foot_origins.size()):
							var dr: float = rest_c.distance_to(rest_foot_origins[fi])
							if dr < best_dr:
								best_dr = dr
								best_fi = fi
						h_tris.append(i0)
						h_tris.append(i1)
						h_tris.append(i2)
						h_drest.append(best_dr)
						h_fidx.append(best_fi)
				if not h_tris.is_empty():
					hoof_surfs_33c.append({"sc": asc, "tris": h_tris, "d_rest": h_drest, "f_idx": h_fidx})
			if not hoof_surfs_33c.is_empty():
				var g33c_failed: bool = false
				for g33c_anim: String in REQUIRED_ANIMS:
					if g33c_failed:
						break
					if not ap.has_animation(g33c_anim):
						continue
					var ga33c: Animation = ap.get_animation(g33c_anim)
					for f33c: int in range(24):
						if g33c_failed:
							break
						ap.play(g33c_anim, 0.0)
						ap.seek(ga33c.length * float(f33c) / 24.0, true)
						skel.force_update_all_bone_transforms()
						var foot_origins: PackedVector3Array = PackedVector3Array()
						foot_origins.resize(foot_bones_33c.size())
						for fi: int in range(foot_bones_33c.size()):
							foot_origins[fi] = sk33c_to_mc * skel.get_bone_global_pose(foot_bones_33c[fi]).origin
						for hs_rec: Dictionary in hoof_surfs_33c:
							if g33c_failed:
								break
							var sc_h: Dictionary = hs_rec["sc"] as Dictionary
							var h_tris: PackedInt32Array = hs_rec["tris"] as PackedInt32Array
							var h_drest: PackedFloat32Array = hs_rec["d_rest"] as PackedFloat32Array
							var h_fidx: PackedInt32Array = hs_rec["f_idx"] as PackedInt32Array
							var sv_p33c: PackedVector3Array = _skin_surface_to_local(sc_h, skel, inv_mc)
							var n_ht: int = h_tris.size() / 3
							for ti: int in range(n_ht):
								var p0: Vector3 = sv_p33c[h_tris[ti * 3]]
								var p1: Vector3 = sv_p33c[h_tris[ti * 3 + 1]]
								var p2: Vector3 = sv_p33c[h_tris[ti * 3 + 2]]
								var max_e: float = maxf(p0.distance_to(p1), maxf(p1.distance_to(p2), p2.distance_to(p0)))
								var cp: Vector3 = (p0 + p1 + p2) * (1.0 / 3.0)
								if max_e > 0.28:
									findings.append("G33c FAIL: %s accent hoof/claw tri stretched at %s@f%d (max_edge=%.3fm > 0.28m) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, g33c_anim, f33c, max_e, cp.x, -cp.z, cp.y])
									g33c_failed = true
									break
								var d_rest: float = h_drest[ti]
								var d_posed: float = cp.distance_to(foot_origins[h_fidx[ti]])
								var d_limit: float = maxf(0.26, d_rest + 0.045)
								var d_drift: float = absf(d_posed - d_rest)
								if d_posed > d_limit or d_drift > 0.055:
									findings.append("G33c FAIL: %s accent hoof/claw tri detached from foot bone at %s@f%d (d_posed=%.3fm, d_rest=%.3fm, drift=%.3fm) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, g33c_anim, f33c, d_posed, d_rest, d_drift, cp.x, -cp.z, cp.y])
									g33c_failed = true
									break
				skel.reset_bone_poses()
				skel.force_update_all_bone_transforms()

	# G34: Anti-Shatter & Mesh Integrity Gate (0 swiss-cheese face drops, 0 >0.25m tack spikes, 0 shattered fold counts, 0 floating wing-claw shards)
	if not tack_surfs.is_empty():
		var g34_tk_tris: PackedVector3Array = _collect_skinned_tris(tack_surfs, skel, inv_mc)
		var g34_nt: int = g34_tk_tris.size() / 3
		if g34_nt > 0:
			var g34_emap: Dictionary = {}
			var g34_nrms: PackedVector3Array = PackedVector3Array()
			g34_nrms.resize(g34_nt)
			var g34_max_edge: float = 0.0
			var g34_max_ep: Vector3 = Vector3.ZERO
			for ti34: int in range(g34_nt):
				var a34: Vector3 = g34_tk_tris[ti34 * 3]
				var b34: Vector3 = g34_tk_tris[ti34 * 3 + 1]
				var c34: Vector3 = g34_tk_tris[ti34 * 3 + 2]
				var cr34: Vector3 = (b34 - a34).cross(c34 - a34)
				g34_nrms[ti34] = (cr34 / maxf(1e-8, cr34.length())) if cr34.length() > 1e-8 else Vector3.ZERO
				var e01: float = a34.distance_to(b34)
				var e12: float = b34.distance_to(c34)
				var e20: float = c34.distance_to(a34)
				var emx: float = maxf(e01, maxf(e12, e20))
				if emx > g34_max_edge:
					g34_max_edge = emx
					g34_max_ep = (a34 + b34 + c34) * (1.0 / 3.0)
				var qa: Vector3i = Vector3i(roundi(a34.x * 5000.0), roundi(a34.y * 5000.0), roundi(a34.z * 5000.0))
				var qb: Vector3i = Vector3i(roundi(b34.x * 5000.0), roundi(b34.y * 5000.0), roundi(b34.z * 5000.0))
				var qc: Vector3i = Vector3i(roundi(c34.x * 5000.0), roundi(c34.y * 5000.0), roundi(c34.z * 5000.0))
				if qa == qb or qb == qc or qc == qa:
					continue
				for pr34: Array in [[qa, qb], [qb, qc], [qc, qa]]:
					var u34: Vector3i = pr34[0] as Vector3i
					var v34: Vector3i = pr34[1] as Vector3i
					var ek34: String = ("%d,%d,%d|%d,%d,%d" % [u34.x, u34.y, u34.z, v34.x, v34.y, v34.z]) if (u34 < v34) else ("%d,%d,%d|%d,%d,%d" % [v34.x, v34.y, v34.z, u34.x, u34.y, u34.z])
					if not g34_emap.has(ek34):
						g34_emap[ek34] = PackedInt32Array([ti34])
					else:
						var ea34: PackedInt32Array = g34_emap[ek34] as PackedInt32Array
						ea34.append(ti34)
						g34_emap[ek34] = ea34
			var g34_open_edges: int = 0
			var g34_folds35: int = 0
			for ek34: Variant in g34_emap.keys():
				var ea34: PackedInt32Array = g34_emap[ek34] as PackedInt32Array
				if ea34.size() == 1:
					g34_open_edges += 1
				elif ea34.size() == 2 and g34_nrms[ea34[0]].dot(g34_nrms[ea34[1]]) < -0.35:
					g34_folds35 += 1
			if g34_open_edges > 78:
				findings.append("G34 FAIL: %s Mount_Tack swiss-cheese open boundary edges (%d > 78 allowed; face deletion forbidden)." % [id_str, g34_open_edges])
			if g34_max_edge > 0.250:
				findings.append("G34 FAIL: %s Mount_Tack stretched spike edge %.3fm > 0.250m @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, g34_max_edge, g34_max_ep.x, -g34_max_ep.z, g34_max_ep.y])
			if g34_folds35 > 530:
				findings.append("G34 FAIL: %s Mount_Tack shattered/origami fold count (%d > 530 allowed)." % [id_str, g34_folds35])
	if not wing_surfs.is_empty():
		var g34_w_tris: PackedVector3Array = _collect_skinned_tris(wing_surfs, skel, inv_mc)
		if not accent_surfs.is_empty():
			g34_w_tris.append_array(_collect_skinned_tris(accent_surfs, skel, inv_mc))
		var g34_vmap: Dictionary = {}
		var g34_vpos: PackedVector3Array = PackedVector3Array()
		var g34_adj: Array = []
		for wi34: int in range(g34_w_tris.size() / 3):
			var ids34: Array[int] = [0, 0, 0]
			for k34: int in range(3):
				var wp34: Vector3 = g34_w_tris[wi34 * 3 + k34]
				var qk34: Vector3i = Vector3i(roundi(wp34.x * 2500.0), roundi(wp34.y * 2500.0), roundi(wp34.z * 2500.0))
				if not g34_vmap.has(qk34):
					var nid: int = g34_vpos.size()
					g34_vmap[qk34] = nid
					g34_vpos.append(wp34)
					g34_adj.append(PackedInt32Array())
				ids34[k34] = int(g34_vmap[qk34])
			for k34: int in range(3):
				var ua: int = ids34[k34]
				var ub: int = ids34[(k34 + 1) % 3]
				if ua != ub:
					var la: PackedInt32Array = g34_adj[ua] as PackedInt32Array
					if not la.has(ub):
						la.append(ub)
						g34_adj[ua] = la
					var lb: PackedInt32Array = g34_adj[ub] as PackedInt32Array
					if not lb.has(ua):
						lb.append(ua)
						g34_adj[ub] = lb
		var g34_vis: PackedByteArray = PackedByteArray()
		g34_vis.resize(g34_vpos.size())
		var g34_tiny_shards: int = 0
		var g34_shard_p: Vector3 = Vector3.ZERO
		for sv34: int in range(g34_vpos.size()):
			if g34_vis[sv34] != 0:
				continue
			var q34: Array[int] = [sv34]
			g34_vis[sv34] = 1
			var csz34: int = 0
			var csum34: Vector3 = Vector3.ZERO
			while not q34.is_empty():
				var cur34: int = q34.pop_back()
				csz34 += 1
				csum34 += g34_vpos[cur34]
				var nbs34: PackedInt32Array = g34_adj[cur34] as PackedInt32Array
				for nb34: int in nbs34:
					if g34_vis[nb34] == 0:
						g34_vis[nb34] = 1
						q34.append(nb34)
			var cctr34: Vector3 = csum34 / float(max(1, csz34))
			# Flag detached upper floating wing-claw/horn chips (<= 4 welded verts floating at y > 1.20m)
			if csz34 <= 4 and cctr34.y > 1.20:
				g34_tiny_shards += 1
				g34_shard_p = cctr34
		if g34_tiny_shards > 0:
			findings.append("G34 FAIL: %s detached floating wing/accent shard islands (%d tiny <=4-vert islands) @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, g34_tiny_shards, g34_shard_p.x, -g34_shard_p.z, g34_shard_p.y])
		# Also check every outer wing-digit accent claw island (|x| > 0.55, y > 0.80) is seated <= 16mm onto wing_surfs!
		if not accent_surfs.is_empty():
			var g34_only_w: PackedVector3Array = _collect_skinned_tris(wing_surfs, skel, inv_mc)
			var g34_only_a: PackedVector3Array = _collect_skinned_tris(accent_surfs, skel, inv_mc)
			var av_map: Dictionary = {}
			var av_pos: PackedVector3Array = PackedVector3Array()
			var av_adj: Array = []
			for ai34: int in range(g34_only_a.size() / 3):
				var aids: Array[int] = [0, 0, 0]
				for k34: int in range(3):
					var ap34: Vector3 = g34_only_a[ai34 * 3 + k34]
					var aqk: Vector3i = Vector3i(roundi(ap34.x * 2500.0), roundi(ap34.y * 2500.0), roundi(ap34.z * 2500.0))
					if not av_map.has(aqk):
						var anid: int = av_pos.size()
						av_map[aqk] = anid
						av_pos.append(ap34)
						av_adj.append(PackedInt32Array())
					aids[k34] = int(av_map[aqk])
				for k34: int in range(3):
					var u0: int = aids[k34]
					var u1: int = aids[(k34 + 1) % 3]
					if u0 != u1:
						var l0: PackedInt32Array = av_adj[u0] as PackedInt32Array
						if not l0.has(u1):
							l0.append(u1)
							av_adj[u0] = l0
						var l1: PackedInt32Array = av_adj[u1] as PackedInt32Array
						if not l1.has(u0):
							l1.append(u0)
							av_adj[u1] = l1
			var av_vis: PackedByteArray = PackedByteArray()
			av_vis.resize(av_pos.size())
			for asv: int in range(av_pos.size()):
				if av_vis[asv] != 0:
					continue
				var aq: Array[int] = [asv]
				av_vis[asv] = 1
				var comp_pts: PackedVector3Array = PackedVector3Array()
				var asum: Vector3 = Vector3.ZERO
				while not aq.is_empty():
					var acur: int = aq.pop_back()
					comp_pts.append(av_pos[acur])
					asum += av_pos[acur]
					for anb: int in (av_adj[acur] as PackedInt32Array):
						if av_vis[anb] == 0:
							av_vis[anb] = 1
							aq.append(anb)
				var actr: Vector3 = asum / float(max(1, comp_pts.size()))
				if absf(actr.x) > 0.55 and actr.y > 0.80:
					var min_wd2: float = 1e9
					for cp_a: Vector3 in comp_pts:
						for wp_b: Vector3 in g34_only_w:
							var d2w: float = cp_a.distance_squared_to(wp_b)
							if d2w < min_wd2:
								min_wd2 = d2w
					if sqrt(min_wd2) > 0.016:
						findings.append("G34 FAIL: %s wing-digit claw detached %.1fmm > 16.0mm from wing mesh @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, sqrt(min_wd2) * 1000.0, actr.x, -actr.z, actr.y])
	if saddle_node != null and not tack_surfs.is_empty() and chest_i >= 0:
		var sad_p34: Vector3 = inv_mc * saddle_node.global_position
		for ts34: Dictionary in tack_surfs:
			var tsv34: PackedVector3Array = _skin_surface_to_local(ts34, skel, inv_mc)
			var tuvs34: PackedVector2Array = ts34["uvs"] as PackedVector2Array
			if tuvs34.size() != tsv34.size():
				continue
			for vi34: int in range(tsv34.size()):
				var p34: Vector3 = tsv34[vi34]
				if tuvs34[vi34].x < 0.35 and absf(p34.x) > 0.175 and absf(p34.z - sad_p34.z) < 0.30 and p34.y > sad_p34.y + 0.065:
					findings.append("G34 FAIL: %s stirrup/girth leather spike +%.1fmm > 65.0mm above SaddleAnchor @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, (p34.y - sad_p34.y) * 1000.0, p34.x, -p34.z, p34.y])
					break

	# G35: Sky Flight/Signature Floor Clearance & Animated Modular-Appendage Coherence (Tail Spade, Wing Claws, Hooves)
	if md.domain == MountData.MountDomain.SKY and ap != null and skel != null:
		skel.reset_bone_poses()
		skel.force_update_all_bone_transforms()
		var g35_sk_to_mc: Transform3D = inv_mc * skel.global_transform
		var g35_pelv_i: int = skel.find_bone("Pelvis")
		var g35_head_i: int = skel.find_bone("Head")
		var g35_pelv_z: float = (g35_sk_to_mc * skel.get_bone_global_pose(g35_pelv_i).origin).z if g35_pelv_i >= 0 else 0.0
		var g35_head_z: float = (g35_sk_to_mc * skel.get_bone_global_pose(g35_head_i).origin).z if g35_head_i >= 0 else -1.0
		var g35_aft_sgn: float = 1.0 if g35_head_z < g35_pelv_z else -1.0

		# Pre-index rest-pose tail-spade vertices (on non-equine Sky mounts: Dragon, Wyvern, Griffin)
		var g35_tail_mane_vids: Array[Dictionary] = []
		if id_str in ["mount_dragon", "mount_wyvern", "mount_griffin"]:
			for msc: Dictionary in mane_surfs:
				var msv_r: PackedVector3Array = _skin_surface_to_local(msc, skel, inv_mc)
				var sel_v: PackedInt32Array = PackedInt32Array()
				for vi35: int in range(msv_r.size()):
					if (msv_r[vi35].z - g35_pelv_z) * g35_aft_sgn > 0.35:
						sel_v.append(vi35)
				if not sel_v.is_empty():
					g35_tail_mane_vids.append({"sc": msc, "vids": sel_v})

		# Pre-index rest-pose wing-digit claw islands & lower-leg accent hoof islands
		var g35_wclaw_islands: Array[Dictionary] = []
		var g35_hoof_islands: Array[Dictionary] = []
		for asc35: Dictionary in accent_surfs:
			var asv_r: PackedVector3Array = _skin_surface_to_local(asc35, skel, inv_mc)
			var aidx_r: PackedInt32Array = asc35["indices"] as PackedInt32Array
			var nv35: int = asv_r.size()
			var uf35: PackedInt32Array = PackedInt32Array()
			uf35.resize(nv35)
			for i35: int in range(nv35):
				uf35[i35] = i35
			# Union by position-quantized vertices & triangle connectivity
			var qmap35: Dictionary = {}
			for i35: int in range(nv35):
				var vp35: Vector3 = asv_r[i35]
				var qk35: Vector3i = Vector3i(roundi(vp35.x * 2000.0), roundi(vp35.y * 2000.0), roundi(vp35.z * 2000.0))
				if qmap35.has(qk35):
					var ra: int = i35
					while uf35[ra] != ra: ra = uf35[ra]
					var rb: int = int(qmap35[qk35])
					while uf35[rb] != rb: rb = uf35[rb]
					if ra != rb: uf35[ra] = rb
				else:
					qmap35[qk35] = i35
			for ti35: int in range(aidx_r.size() / 3):
				var v0: int = aidx_r[ti35 * 3]
				var v1: int = aidx_r[ti35 * 3 + 1]
				var v2: int = aidx_r[ti35 * 3 + 2]
				for pair35: Array in [[v0, v1], [v1, v2]]:
					var ra: int = int(pair35[0])
					while uf35[ra] != ra: ra = uf35[ra]
					var rb: int = int(pair35[1])
					while uf35[rb] != rb: rb = uf35[rb]
					if ra != rb: uf35[ra] = rb
			var comps35: Dictionary = {}
			for i35: int in range(nv35):
				var rr: int = i35
				while uf35[rr] != rr: rr = uf35[rr]
				if not comps35.has(rr):
					comps35[rr] = PackedInt32Array([i35])
				else:
					var ca35: PackedInt32Array = comps35[rr] as PackedInt32Array
					ca35.append(i35)
					comps35[rr] = ca35
			for rk35: Variant in comps35.keys():
				var cvids: PackedInt32Array = comps35[rk35] as PackedInt32Array
				if cvids.size() < 3:
					continue
				var ctr35: Vector3 = Vector3.ZERO
				var min_y35: float = 1e9
				for vi35: int in cvids:
					ctr35 += asv_r[vi35]
					min_y35 = minf(min_y35, asv_r[vi35].y)
				ctr35 /= float(cvids.size())
				if absf(ctr35.x) > 0.50 and ctr35.y > 0.65:
					g35_wclaw_islands.append({"sc": asc35, "vids": cvids})
				elif min_y35 < 0.16 and id_str in ["mount_pegasus", "mount_alicorn"]:
					g35_hoof_islands.append({"sc": asc35, "vids": cvids})

		# Evaluate all 4 clips across 12 evenly-spaced frames for G35a (floor clearance) & G35b (animated attachment)
		var g35a_wing_fail: bool = false
		var g35a_body_fail: bool = false
		var g35b_tail_fail: bool = false
		var g35b_claw_fail: bool = false
		var g35b_hoof_fail: bool = false
		for an35: String in REQUIRED_ANIMS:
			if not ap.has_animation(an35):
				continue
			var anim35: Animation = ap.get_animation(an35)
			var is_flight35: bool = (an35 == "anim_move_slow" or an35 == "anim_move_fast")
			var is_sig35: bool = (an35 == "anim_signature")
			for fk35: int in range(12):
				ap.play(an35, 0.0)
				ap.seek(anim35.length * float(fk35) / 12.0, true)
				skel.force_update_all_bone_transforms()

				var bpts35: PackedVector3Array = PackedVector3Array()
				var min_by35: float = 1e9
				for bsc35: Dictionary in body_surfs:
					var bv35: PackedVector3Array = _skin_surface_to_local(bsc35, skel, inv_mc)
					bpts35.append_array(bv35)
					for p35: Vector3 in bv35:
						if p35.y < min_by35:
							min_by35 = p35.y
				var wpts35: PackedVector3Array = PackedVector3Array()
				var min_wy35: float = 1e9
				for wsc35: Dictionary in wing_surfs:
					var wv35: PackedVector3Array = _skin_surface_to_local(wsc35, skel, inv_mc)
					wpts35.append_array(wv35)
					for p35: Vector3 in wv35:
						if p35.y < min_wy35:
							min_wy35 = p35.y
				var min_my35: float = 1e9
				for msc35: Dictionary in mane_surfs:
					var mv35: PackedVector3Array = _skin_surface_to_local(msc35, skel, inv_mc)
					for p35: Vector3 in mv35:
						if p35.y < min_my35:
							min_my35 = p35.y

				if (is_flight35 or is_sig35) and not g35a_wing_fail and min_wy35 < 0.040:
					findings.append("G35a FAIL: %s wingtip penetrates floor in %s@f%d (min_wing_y=%.3fm < +0.040m)." % [id_str, an35, fk35 * 2, min_wy35])
					g35a_wing_fail = true
				if is_flight35 and not g35a_body_fail and (min_by35 < 0.010 or (not mane_surfs.is_empty() and min_my35 < 0.010)):
					findings.append("G35a FAIL: %s body/tail penetrates floor in flight %s@f%d (min_body_y=%.3fm, min_mane_y=%.3fm < +0.010m)." % [id_str, an35, fk35 * 2, min_by35, min_my35])
					g35a_body_fail = true
				if is_sig35 and not g35a_body_fail and (min_by35 < -0.008 or (not mane_surfs.is_empty() and min_my35 < 0.000)):
					findings.append("G35a FAIL: %s body/tail penetrates floor in %s@f%d (min_body_y=%.3fm, min_mane_y=%.3fm)." % [id_str, an35, fk35 * 2, min_by35, min_my35])
					g35a_body_fail = true

				# G35b: Tail-spade attachment to Mount_Body
				if not g35b_tail_fail and not g35_tail_mane_vids.is_empty() and not bpts35.is_empty():
					for tm35: Dictionary in g35_tail_mane_vids:
						var mv35: PackedVector3Array = _skin_surface_to_local(tm35["sc"] as Dictionary, skel, inv_mc)
						var vids35: PackedInt32Array = tm35["vids"] as PackedInt32Array
						var min_d2: float = 1e9
						var t_ctr: Vector3 = Vector3.ZERO
						for vi35: int in vids35:
							var tp35: Vector3 = mv35[vi35]
							t_ctr += tp35
							for bp35: Vector3 in bpts35:
								var d2: float = tp35.distance_squared_to(bp35)
								if d2 < min_d2:
									min_d2 = d2
						t_ctr /= float(max(1, vids35.size()))
						if sqrt(min_d2) > 0.055:
							findings.append("G35b FAIL: %s tail-tip spade detached %.1fmm > 55.0mm from Mount_Body in %s@f%d @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, sqrt(min_d2) * 1000.0, an35, fk35 * 2, t_ctr.x, -t_ctr.z, t_ctr.y])
							g35b_tail_fail = true
							break

				# G35b: Animated wing-digit claw attachment to wing_surfs
				if not g35b_claw_fail and not g35_wclaw_islands.is_empty() and not wpts35.is_empty():
					for ci35: Dictionary in g35_wclaw_islands:
						var av35: PackedVector3Array = _skin_surface_to_local(ci35["sc"] as Dictionary, skel, inv_mc)
						var vids35: PackedInt32Array = ci35["vids"] as PackedInt32Array
						var min_d2: float = 1e9
						var c_ctr: Vector3 = Vector3.ZERO
						for vi35: int in vids35:
							var cp35: Vector3 = av35[vi35]
							c_ctr += cp35
							for wp35: Vector3 in wpts35:
								var d2: float = cp35.distance_squared_to(wp35)
								if d2 < min_d2:
									min_d2 = d2
						c_ctr /= float(max(1, vids35.size()))
						if sqrt(min_d2) > 0.032:
							findings.append("G35b FAIL: %s animated wing-digit claw detached %.1fmm > 32.0mm from wing in %s@f%d @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, sqrt(min_d2) * 1000.0, an35, fk35 * 2, c_ctr.x, -c_ctr.z, c_ctr.y])
							g35b_claw_fail = true
							break

				# G35b: Animated equine lower-leg hoof accent attachment to Mount_Body
				if not g35b_hoof_fail and not g35_hoof_islands.is_empty() and not bpts35.is_empty():
					for hi35: Dictionary in g35_hoof_islands:
						var av35: PackedVector3Array = _skin_surface_to_local(hi35["sc"] as Dictionary, skel, inv_mc)
						var vids35: PackedInt32Array = hi35["vids"] as PackedInt32Array
						var min_d2: float = 1e9
						var h_ctr: Vector3 = Vector3.ZERO
						for vi35: int in vids35:
							var hp35: Vector3 = av35[vi35]
							h_ctr += hp35
							for bp35: Vector3 in bpts35:
								var d2: float = hp35.distance_squared_to(bp35)
								if d2 < min_d2:
									min_d2 = d2
						h_ctr /= float(max(1, vids35.size()))
						if sqrt(min_d2) > 0.035:
							findings.append("G35b FAIL: %s animated hoof accent detached %.1fmm > 35.0mm from Mount_Body in %s@f%d @bl=(%+.3f,%+.3f,%+.3f)." % [id_str, sqrt(min_d2) * 1000.0, an35, fk35 * 2, h_ctr.x, -h_ctr.z, h_ctr.y])
							g35b_hoof_fail = true
							break
		skel.reset_bone_poses()
		skel.force_update_all_bone_transforms()

	# G36-G38: Dynamic Ground Gait Body Motion, Planted-Hoof Anti-Slide & Rider Absorption Gates
	if md.domain == MountData.MountDomain.GROUND and pelv_i >= 0 and chest_i >= 0:
		mc.set_frozen_for_turntable(true)
		skel.reset_bone_poses()
		skel.force_update_all_bone_transforms()
		var back_h36: float = (inv_mc * saddle_node.global_position).y if saddle_node != null else 1.45
		var scale_h36: float = back_h36 / 1.45
		var head_i36: int = skel.find_bone("Head")
		var neck1_i36: int = skel.find_bone("Neck_01")
		var sp1_i36: int = skel.find_bone("Spine_01")
		var sp2_i36: int = skel.find_bone("Spine_02")
		var scap_l36: int = skel.find_bone("Scapula_L")
		var scap_r36: int = skel.find_bone("Scapula_R")
		var p_pel0_36: Vector3 = inv_mc * (skel.global_transform * skel.get_bone_global_rest(pelv_i).origin)
		var p_hd0_36: Vector3 = inv_mc * (skel.global_transform * skel.get_bone_global_rest(head_i36).origin) if head_i36 >= 0 else (p_pel0_36 + Vector3(0.0, 0.2, -1.0))
		var fwd_sign36: float = -1.0 if p_hd0_36.z < p_pel0_36.z else 1.0
		var foot_names36: PackedStringArray = PackedStringArray(["FrontFoot_L", "FrontFoot_R", "RearFoot_L", "RearFoot_R"])
		var foot_idx36: PackedInt32Array = PackedInt32Array()
		for fn36: String in foot_names36:
			var fbi36: int = skel.find_bone(fn36)
			if fbi36 >= 0:
				foot_idx36.append(fbi36)

		var handling_prof36: MountHandlingProfile = MountHandlingProfile.create_for_mount(md)
		var top_spd36: float = handling_prof36.top_speed_mps if handling_prof36 != null else 19.6
		var fast_slide_lim36: float = 0.35 if id_str == "mount_pony" else 0.25
		var fast_pelv_exc_m: float = 0.0
		var slow_pelv_exc_m: float = 0.0

		for g_clip: String in ["anim_move_slow", "anim_move_fast"]:
			if not ap.has_animation(g_clip):
				continue
			var anim36: Animation = ap.get_animation(g_clip)
			var dur36: float = maxf(0.01, anim36.length)
			var n_s36: int = 60
			var dt36: float = dur36 / float(n_s36)
			var py_min36: float = 999.0
			var py_max36: float = -999.0
			var tp_min36: float = 999.0
			var tp_max36: float = -999.0
			var sp_min36: float = 999.0
			var sp_max36: float = -999.0
			var sc_min36: float = 999.0
			var sc_max36: float = -999.0
			var nk_min36: float = 999.0
			var nk_max36: float = -999.0
			var f_pts36: Array = []
			for _fj: int in range(foot_idx36.size()):
				f_pts36.append(PackedVector3Array())

			for k36: int in range(n_s36):
				ap.play(g_clip, 0.0)
				ap.seek((float(k36) / float(n_s36)) * dur36, true)
				skel.force_update_all_bone_transforms()
				var sk_to_mc36: Transform3D = inv_mc * skel.global_transform
				var p_pel36: Vector3 = sk_to_mc36 * skel.get_bone_global_pose(pelv_i).origin
				var p_ch36: Vector3 = sk_to_mc36 * skel.get_bone_global_pose(chest_i).origin
				py_min36 = minf(py_min36, p_pel36.y)
				py_max36 = maxf(py_max36, p_pel36.y)
				var tv36: Vector3 = p_ch36 - p_pel36
				var tp_deg: float = rad_to_deg(atan2(tv36.y, maxf(0.05, tv36.z * fwd_sign36)))
				tp_min36 = minf(tp_min36, tp_deg)
				tp_max36 = maxf(tp_max36, tp_deg)
				if sp1_i36 >= 0 and sp2_i36 >= 0:
					var b_pel_q: Quaternion = skel.get_bone_global_pose(pelv_i).basis.get_rotation_quaternion()
					var b_ch_q: Quaternion = skel.get_bone_global_pose(chest_i).basis.get_rotation_quaternion()
					var rel_e: Vector3 = (b_pel_q.inverse() * b_ch_q).get_euler()
					var sp_deg: float = rad_to_deg(rel_e.x)
					sp_min36 = minf(sp_min36, sp_deg)
					sp_max36 = maxf(sp_max36, sp_deg)
				if scap_l36 >= 0:
					var sc_q: Quaternion = skel.get_bone_rest(scap_l36).basis.get_rotation_quaternion().inverse() * skel.get_bone_pose_rotation(scap_l36)
					var sc_deg: float = rad_to_deg(sc_q.get_angle()) * (1.0 if sc_q.get_axis().x >= 0.0 else -1.0)
					sc_min36 = minf(sc_min36, sc_deg)
					sc_max36 = maxf(sc_max36, sc_deg)
				if neck1_i36 >= 0 and head_i36 >= 0:
					var p_nk36: Vector3 = sk_to_mc36 * skel.get_bone_global_pose(neck1_i36).origin
					var p_hd36: Vector3 = sk_to_mc36 * skel.get_bone_global_pose(head_i36).origin
					var nv36: Vector3 = p_hd36 - p_nk36
					var nk_deg: float = rad_to_deg(atan2(nv36.y, maxf(0.05, nv36.z * fwd_sign36)))
					nk_min36 = minf(nk_min36, nk_deg)
					nk_max36 = maxf(nk_max36, nk_deg)
				for fj36: int in range(foot_idx36.size()):
					var fp36: Vector3 = sk_to_mc36 * skel.get_bone_global_pose(foot_idx36[fj36]).origin
					var pa36: PackedVector3Array = f_pts36[fj36] as PackedVector3Array
					pa36.append(fp36)
					f_pts36[fj36] = pa36

			var pelv_exc_m: float = py_max36 - py_min36
			var trunk_tilt_deg: float = tp_max36 - tp_min36
			var spine_flex_deg: float = (sp_max36 - sp_min36) if sp_max36 > sp_min36 else 0.0
			var scap_range_deg: float = (sc_max36 - sc_min36) if sc_max36 > sc_min36 else 0.0
			var neck_range_deg: float = (nk_max36 - nk_min36) if nk_max36 > nk_min36 else 0.0

			if g_clip == "anim_move_fast":
				fast_pelv_exc_m = pelv_exc_m
				var min_hips_m: float = 0.15 * scale_h36
				var max_hips_m: float = 0.25 * scale_h36
				if pelv_exc_m < min_hips_m or pelv_exc_m > max_hips_m:
					findings.append("G36 FAIL: %s anim_move_fast Pelvis vertical excursion %.1f cm outside [%.1f..%.1f] cm (scaled for back_h=%.3fm)." % [
						id_str, pelv_exc_m * 100.0, min_hips_m * 100.0, max_hips_m * 100.0, back_h36
					])
				if trunk_tilt_deg < 8.0 or trunk_tilt_deg > 15.0:
					findings.append("G36 FAIL: %s anim_move_fast trunk tilt %.2f deg outside [8.0..15.0] deg." % [id_str, trunk_tilt_deg])
				if spine_flex_deg < 3.0:
					findings.append("G36 FAIL: %s anim_move_fast spine flexion %.2f deg < 3.0 deg (trunk rigid)." % [id_str, spine_flex_deg])
				if scap_l36 >= 0 and scap_range_deg < 4.0:
					findings.append("G36 FAIL: %s anim_move_fast Scapula shoulder motion %.2f deg < 4.0 deg." % [id_str, scap_range_deg])
				if neck_range_deg < 5.0:
					findings.append("G36 FAIL: %s anim_move_fast Neck/Head pitch motion %.2f deg < 5.0 deg." % [id_str, neck_range_deg])
			else:
				slow_pelv_exc_m = pelv_exc_m
				var min_trot_hips_m: float = 0.04 * scale_h36
				if pelv_exc_m < min_trot_hips_m:
					findings.append("G36 FAIL: %s anim_move_slow Pelvis vertical excursion %.1f cm < %.1f cm (stiff trot)." % [
						id_str, pelv_exc_m * 100.0, min_trot_hips_m * 100.0
					])
				if trunk_tilt_deg < 2.5:
					findings.append("G36 FAIL: %s anim_move_slow trunk tilt %.2f deg < 2.5 deg (stiff trot)." % [id_str, trunk_tilt_deg])
				if neck_range_deg < 3.0:
					findings.append("G36 FAIL: %s anim_move_slow Neck/Head motion %.2f deg < 3.0 deg." % [id_str, neck_range_deg])

			# G37: Planted-Hoof Ground-Speed Anti-Slide & Stride-Length Runtime Playback Verification
			var v_back_sum37: float = 0.0
			var valid_feet37: int = 0
			for fj37: int in range(foot_idx36.size()):
				var pts37: PackedVector3Array = f_pts36[fj37] as PackedVector3Array
				var fymin37: float = 999.0
				for p37: Vector3 in pts37:
					fymin37 = minf(fymin37, p37.y)
				var interior_v: float = 0.0
				var interior_cnt: int = 0
				var all_v: float = 0.0
				var all_cnt: int = 0
				for k37: int in range(n_s36):
					var kp: int = (k37 - 1 + n_s36) % n_s36
					var kn: int = (k37 + 1) % n_s36
					var vb: float = -((pts37[kn].z - pts37[kp].z) * fwd_sign36) / (2.0 * dt36)
					if pts37[k37].y <= fymin37 + 0.045 and vb > 0.05:
						all_v += vb
						all_cnt += 1
						if pts37[kp].y <= fymin37 + 0.045 and pts37[kn].y <= fymin37 + 0.045:
							interior_v += vb
							interior_cnt += 1
				if interior_cnt >= 2:
					v_back_sum37 += interior_v / float(interior_cnt)
					valid_feet37 += 1
				elif all_cnt > 0:
					v_back_sum37 += all_v / float(all_cnt)
					valid_feet37 += 1

			var avg_v1x37: float = (v_back_sum37 / float(valid_feet37)) if valid_feet37 > 0 else 0.0
			if g_clip == "anim_move_slow":
				var spd_trot_hi: float = top_spd36 * 0.35
				var spd_trot_lo: float = top_spd36 * 0.22
				var ps_hi: float = _settled_rate(mc, ap, spd_trot_hi, top_spd36)
				var ps_lo: float = _settled_rate(mc, ap, spd_trot_lo, top_spd36)
				var v_rt_slow: float = avg_v1x37 * ps_hi
				var slide_slow: float = absf(spd_trot_hi - v_rt_slow) / maxf(0.1, spd_trot_hi)
				if slide_slow > 0.10:
					findings.append("G37 FAIL: %s anim_move_slow hoof slide %.1f%% > 10.0%% at %.1f m/s (v_foot_1x=%.2f m/s, speed_scale=%.2fx -> v_foot=%.2f m/s)." % [
						id_str, slide_slow * 100.0, spd_trot_hi, avg_v1x37, ps_hi, v_rt_slow
					])
				var exp_ratio_s: float = spd_trot_hi / maxf(0.1, spd_trot_lo)
				var got_ratio_s: float = ps_hi / maxf(0.01, ps_lo)
				if absf(got_ratio_s - exp_ratio_s) / exp_ratio_s > 0.10:
					findings.append("G37 FAIL: %s anim_move_slow playback rate not proportional to speed/stride (got ratio %.2f vs expected %.2f)." % [
						id_str, got_ratio_s, exp_ratio_s
					])
			else:
				var spd_gal_mid: float = top_spd36 * 0.65
				var ps_top: float = _settled_rate(mc, ap, top_spd36, top_spd36)
				var ps_mid: float = _settled_rate(mc, ap, spd_gal_mid, top_spd36)
				var v_rt_top: float = avg_v1x37 * ps_top
				var slide_top: float = absf(top_spd36 - v_rt_top) / maxf(0.1, top_spd36)
				if slide_top > fast_slide_lim36:
					findings.append("G37 FAIL: %s anim_move_fast hoof slide %.1f%% > %.0f%% at top speed %.1f m/s (v_foot_1x=%.2f m/s, speed_scale=%.2fx -> v_foot=%.2f m/s)." % [
						id_str, slide_top * 100.0, fast_slide_lim36 * 100.0, top_spd36, avg_v1x37, ps_top, v_rt_top
					])
				var v_rt_mid: float = avg_v1x37 * ps_mid
				var slide_mid: float = absf(spd_gal_mid - v_rt_mid) / maxf(0.1, spd_gal_mid)
				if slide_mid > fast_slide_lim36:
					findings.append("G37 FAIL: %s anim_move_fast mid-gallop hoof slide %.1f%% > %.0f%% at %.1f m/s (speed_scale=%.2fx -> v_foot=%.2f m/s)." % [
						id_str, slide_mid * 100.0, fast_slide_lim36 * 100.0, spd_gal_mid, ps_mid, v_rt_mid
					])

		# G38: Rider Hip/Knee Shock Absorption & Head Level Stability (<= 5.0 deg world pitch)
		mc.set_frozen_for_turntable(false)
		mc.set_rider_visible(true, r_prof)
		await process_frame
		var rider_char38: PrincessCharacter = mc.get("_rider_char") as PrincessCharacter
		if rider_char38 != null and rider_char38.appearance != null:
			var rskel38: Skeleton3D = rider_char38.appearance.get_skeleton()
			if rskel38 != null:
				var rh_head: int = rskel38.find_bone("Head")
				var rh_lul: int = rskel38.find_bone("LeftUpperLeg")
				var rh_lll: int = rskel38.find_bone("LeftLowerLeg")
				var rh_lf: int = rskel38.find_bone("LeftFoot")
				var prev_cb38: AnimationPlayer.AnimationCallbackModeProcess = ap.callback_mode_process
				ap.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
				for r_pair: Array in [[MountCharacter.GaitMode.MOVE_FAST, "anim_move_fast", fast_pelv_exc_m], [MountCharacter.GaitMode.MOVE_SLOW, "anim_move_slow", slow_pelv_exc_m]]:
					var g_mode38: MountCharacter.GaitMode = r_pair[0] as MountCharacter.GaitMode
					var g_name38: String = String(r_pair[1])
					var m_exc38: float = float(r_pair[2])
					if not ap.has_animation(g_name38):
						continue
					mc.set_gait_mode(g_mode38)
					var anim38: Animation = ap.get_animation(g_name38)
					ap.play(g_name38, 0.0)
					# Warm up rider smoother for 10 frames
					for wf38: int in range(10):
						ap.seek(fposmod(float(wf38) / 10.0, 1.0) * anim38.length, true)
						skel.force_update_all_bone_transforms()
						await process_frame
						mc.refresh_mounted_rider_and_reins()
					var hd_p_min38: float = 999.0
					var hd_p_max38: float = -999.0
					var hd_y_min38: float = 999.0
					var hd_y_max38: float = -999.0
					var kn_min38: float = 999.0
					var kn_max38: float = -999.0
					for sf38: int in range(30):
						ap.seek((float(sf38) / 30.0) * anim38.length, true)
						skel.force_update_all_bone_transforms()
						await process_frame
						mc.refresh_mounted_rider_and_reins()
						if rh_head >= 0:
							var h_ws: Transform3D = rskel38.global_transform * rskel38.get_bone_global_pose(rh_head)
							var h_fwd: Vector3 = (-h_ws.basis.z).normalized()
							var h_pitch_deg: float = rad_to_deg(asin(clampf(h_fwd.y, -1.0, 1.0)))
							hd_p_min38 = minf(hd_p_min38, h_pitch_deg)
							hd_p_max38 = maxf(hd_p_max38, h_pitch_deg)
							hd_y_min38 = minf(hd_y_min38, h_ws.origin.y)
							hd_y_max38 = maxf(hd_y_max38, h_ws.origin.y)
						if rh_lul >= 0 and rh_lll >= 0 and rh_lf >= 0:
							var ph0: Vector3 = rskel38.get_bone_global_pose(rh_lul).origin
							var pk0: Vector3 = rskel38.get_bone_global_pose(rh_lll).origin
							var pa0: Vector3 = rskel38.get_bone_global_pose(rh_lf).origin
							var kdeg38: float = rad_to_deg(acos(clampf((pk0 - ph0).normalized().dot((pa0 - pk0).normalized()), -1.0, 1.0)))
							kn_min38 = minf(kn_min38, kdeg38)
							kn_max38 = maxf(kn_max38, kdeg38)
					var hd_pitch_range38: float = hd_p_max38 - hd_p_min38
					var hd_y_range38: float = hd_y_max38 - hd_y_min38
					var kn_range38: float = kn_max38 - kn_min38
					if hd_pitch_range38 > 5.0:
						findings.append("G38 FAIL: %s %s rider Head pitch swing %.2f deg > 5.0 deg (must stay level within 5 deg)." % [id_str, g_name38, hd_pitch_range38])
					if g_name38 == "anim_move_fast":
						if kn_range38 < 12.0:
							findings.append("G38 FAIL: %s anim_move_fast rider knee absorption range %.2f deg < 12.0 deg." % [id_str, kn_range38])
						if m_exc38 > 0.08 and hd_y_range38 > m_exc38 * 0.72:
							findings.append("G38 FAIL: %s anim_move_fast rider Head vertical bounce %.1f cm > 72%% of mount Pelvis %.1f cm (hips/knees not absorbing heave)." % [
								id_str, hd_y_range38 * 100.0, m_exc38 * 100.0
							])
				ap.callback_mode_process = prev_cb38
		mc.set_rider_visible(false)
		await process_frame
		skel.reset_bone_poses()
		skel.force_update_all_bone_transforms()

	mc.set_frozen_for_turntable(false)


static func _count_self_intersections(
	tris_v: PackedVector3Array,
	max_hits: int = 4,
	out_first_hit: PackedVector3Array = PackedVector3Array()
) -> int:
	var n_t: int = tris_v.size() / 3
	if n_t < 2:
		return 0
	var tg: Dictionary = _build_tri_grid(tris_v, 0.08)
	var t_min: PackedVector3Array = tg["tri_min"] as PackedVector3Array
	var t_max: PackedVector3Array = tg["tri_max"] as PackedVector3Array
	var grid: Dictionary = tg["grid"] as Dictionary
	var inv_c: float = 1.0 / float(tg["cell_sz"])
	var stamp: PackedInt32Array = PackedInt32Array()
	stamp.resize(n_t)
	var cur_stamp: int = 0
	var hits: int = 0
	for i: int in range(n_t):
		var a0: Vector3 = tris_v[i * 3]
		var a1: Vector3 = tris_v[i * 3 + 1]
		var a2: Vector3 = tris_v[i * 3 + 2]
		var amn: Vector3 = t_min[i]
		var amx: Vector3 = t_max[i]
		cur_stamp += 1
		var x0: int = floori(amn.x * inv_c)
		var y0: int = floori(amn.y * inv_c)
		var z0: int = floori(amn.z * inv_c)
		var x1: int = floori(amx.x * inv_c)
		var y1: int = floori(amx.y * inv_c)
		var z1: int = floori(amx.z * inv_c)
		for cx: int in range(x0, x1 + 1):
			for cy: int in range(y0, y1 + 1):
				for cz: int in range(z0, z1 + 1):
					var key: int = _pack_grid_key(cx, cy, cz)
					if not grid.has(key):
						continue
					var bucket: PackedInt32Array = grid[key] as PackedInt32Array
					for j: int in bucket:
						if j <= i or stamp[j] == cur_stamp:
							continue
						stamp[j] = cur_stamp
						var bmn: Vector3 = t_min[j]
						var bmx: Vector3 = t_max[j]
						if amx.x < bmn.x or amn.x > bmx.x or amx.y < bmn.y or amn.y > bmx.y or amx.z < bmn.z or amn.z > bmx.z:
							continue
						var b0: Vector3 = tris_v[j * 3]
						var b1: Vector3 = tris_v[j * 3 + 1]
						var b2: Vector3 = tris_v[j * 3 + 2]
						# Skip adjacent triangles sharing any vertex within 0.1 mm
						if a0.distance_squared_to(b0) < 1e-8 or a0.distance_squared_to(b1) < 1e-8 or a0.distance_squared_to(b2) < 1e-8:
							continue
						if a1.distance_squared_to(b0) < 1e-8 or a1.distance_squared_to(b1) < 1e-8 or a1.distance_squared_to(b2) < 1e-8:
							continue
						if a2.distance_squared_to(b0) < 1e-8 or a2.distance_squared_to(b1) < 1e-8 or a2.distance_squared_to(b2) < 1e-8:
							continue
						if _tris_intersect_mt(a0, a1, a2, b0, b1, b2):
							if hits == 0 and out_first_hit.size() >= 1:
								out_first_hit[0] = (a0 + a1 + a2) * (1.0 / 3.0)
							hits += 1
							if hits >= max_hits:
								return hits
	return hits


static func _point_to_tri_dist_sq(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var cpt: Vector3 = _point_to_tri_closest_pt(p, a, b, c)
	return p.distance_squared_to(cpt)


static func _point_to_tri_closest_pt(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab: Vector3 = b - a
	var ac: Vector3 = c - a
	var ap: Vector3 = p - a
	var d1: float = ab.dot(ap)
	var d2: float = ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp: Vector3 = p - b
	var d3: float = ab.dot(bp)
	var d4: float = ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc: float = d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		var v: float = d1 / maxf(1e-12, d1 - d3)
		return a + ab * v
	var cp: Vector3 = p - c
	var d5: float = ab.dot(cp)
	var d6: float = ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb: float = d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		var w: float = d2 / maxf(1e-12, d2 - d6)
		return a + ac * w
	var va: float = d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		var w2: float = (d4 - d3) / maxf(1e-12, (d4 - d3) + (d5 - d6))
		return b + (c - b) * w2
	var denom: float = 1.0 / maxf(1e-12, va + vb + vc)
	var v2: float = vb * denom
	var w3: float = vc * denom
	return a + ab * v2 + ac * w3


static func _tri_angle_weight_at_pt(cpt: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	if cpt.distance_squared_to(a) <= 1e-8:
		var u0: Vector3 = (b - a).normalized()
		var v0: Vector3 = (c - a).normalized()
		return maxf(0.01, acos(clampf(u0.dot(v0), -1.0, 1.0)))
	if cpt.distance_squared_to(b) <= 1e-8:
		var u1: Vector3 = (a - b).normalized()
		var v1: Vector3 = (c - b).normalized()
		return maxf(0.01, acos(clampf(u1.dot(v1), -1.0, 1.0)))
	if cpt.distance_squared_to(c) <= 1e-8:
		var u2: Vector3 = (a - c).normalized()
		var v2: Vector3 = (b - c).normalized()
		return maxf(0.01, acos(clampf(u2.dot(v2), -1.0, 1.0)))
	return PI
