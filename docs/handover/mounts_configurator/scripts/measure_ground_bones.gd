extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await process_frame
	for id in ["mount_pony", "mount_horse", "mount_unicorn", "mount_kirin"]:
		var md: MountData = ResourceLoader.load("res://data/mounts/%s.tres" % id) as MountData
		var mc: MountCharacter = (ResourceLoader.load("res://scenes/entities/mount_character.tscn") as PackedScene).instantiate() as MountCharacter
		get_root().add_child(mc)
		mc.load_mount(md)
		var skel: Skeleton3D = mc._skeleton
		var inv_mc: Transform3D = mc.global_transform.affine_inverse()
		var sk_to_mc: Transform3D = inv_mc * skel.global_transform
		print("=== %s (Blender X, Y=-z, Z=y) ===" % id)
		for bn in ["Pelvis","Spine_01","Spine_02","Spine_03","Chest","Neck_01","Neck_02","Neck_03","Head","Scapula_L","FrontThigh_L","FrontShin_L","FrontFetlock_L","FrontFoot_L","RearThigh_L","RearShin_L","RearHock_L","RearFoot_L"]:
			var bi: int = skel.find_bone(bn)
			if bi >= 0:
				var p: Vector3 = sk_to_mc * skel.get_bone_global_rest(bi).origin
				print("  %-15s (%+.3f, %+.3f, %+.3f)" % [bn, p.x, -p.z, p.y])
		mc.queue_free()
	quit(0)
