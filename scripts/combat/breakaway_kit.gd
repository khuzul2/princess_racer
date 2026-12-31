class_name BreakawayKit
extends RefCounted

## The pieces of a training dummy or patrol knight, as cut by tools/blender_mcp/build_breakaway_dummies.py. All dummies
## of one model share them.


class Piece:
	extends RefCounted
	var name: StringName = &""
	var mesh: Mesh = null
	## Place in the intact model
	var home: Transform3D = Transform3D.IDENTITY
	var shape: ConvexPolygonShape3D = null


var pieces: Array[Piece] = []


## Null if the model has no pieces. It then flies as a whole.
static func load_for_model(model_path: String) -> BreakawayKit:
	var path: String = model_path.get_basename() + "_pieces.glb"
	if not ResourceLoader.exists(path):
		return null
	var packed: PackedScene = ResourceLoader.load(path) as PackedScene
	if packed == null:
		return null
	var kit: BreakawayKit = BreakawayKit.new()
	var scene: Node = packed.instantiate()
	for n: Node in scene.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh == null:
			continue
		var piece: Piece = Piece.new()
		piece.name = StringName(mi.name)
		piece.mesh = mi.mesh
		var up: Node = mi
		while up != scene and up is Node3D:
			piece.home = (up as Node3D).transform * piece.home
			up = up.get_parent()
		piece.shape = mi.mesh.create_convex_shape(true, true)
		kit.pieces.append(piece)
	scene.free()
	return kit if not kit.pieces.is_empty() else null
