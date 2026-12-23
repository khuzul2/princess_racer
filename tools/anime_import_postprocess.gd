@tool
extends EditorScenePostImport


func _post_import(scene: Node) -> Object:
	if scene is Node3D:
		var source_name: String = get_source_file().get_file().to_lower()
		var slot: int = HairRigHelper.HAIR_SLOT_BACK
		if source_name.contains("scalp"):
			slot = HairRigHelper.HAIR_SLOT_SCALP
		elif source_name.contains("bangs"):
			slot = HairRigHelper.HAIR_SLOT_BANGS
		HairRigHelper.configure_hair_module_instance(
			scene as Node3D,
			slot,
			Color(0.45, 0.25, 0.14, 1.0),
			Color(0.86, 0.62, 0.34, 1.0),
			Color(0.88, 0.22, 0.38, 1.0)
		)
	return scene
