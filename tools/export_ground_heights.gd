extends SceneTree
## Writes the ground of the Proving Grounds: the height at every corner of its drawn grid, one line for each x and one number
## for each z. The finer pieces of FineGround are left out. The Blender scripts that build rocks for a slope read it.
## Run: godot --headless --script res://tools/export_ground_heights.gd [-- <file>]     (default: test_output/ground_heights.csv)


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var path: String = args[0] if not args.is_empty() else ProjectSettings.globalize_path("res://test_output/ground_heights.csv")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("Can't write ", path)
		quit(1)
		return
	var side: int = RoyalProvingGrounds.TERRAIN_GRID_N
	var extent_m: float = RoyalProvingGrounds.TERRAIN_EXTENT_M
	for i: int in side + 1:
		var line: PackedStringArray = PackedStringArray()
		for j: int in side + 1:
			line.append("%.4f" % RoyalProvingGrounds.sample_terrain_height((float(i) / side - 0.5) * extent_m, (float(j) / side - 0.5) * extent_m))
		file.store_line(",".join(line))
	print("ground heights: ", path, ", ", side + 1, " x ", side + 1, " corners, ", extent_m, " m wide")
	quit(0)
