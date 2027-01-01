extends SceneTree

# Every garment has to cover the same places of her body on every body shape as it covers on the neutral one, and an outer
# layer must not let the layer under it through. Dresses her in every garment of the wardrobe, gives her extreme shapes and
# counts the places of her skin that come out. Needs no display. `-- --report` prints every garment, `--only=<id part>`
# narrows it down, `--nofit` measures without the fit, for comparison.

const GarmentBodyFit = preload("res://scripts/character/garment_body_fit.gd")
const SCENE: String = "res://scenes/entities/princess_character.tscn"
## Skin this far in front of a garment shows
const SHOWS_M: float = 0.0005
## and no farther than this, or it is the other side of a fold
const DEEP_M: float = 0.03
## Godot's TriangleMesh misses hits on small triangles with short rays, so the rays are cast on a scaled-up copy
const RAY_SCALE: float = 100.0
## Places that may show on one garment and shape: the rays graze edges and hems
const MAX_PLACES: int = 25
## With every slider at its end, her thighs and arms run into her and into each other, so some places count that no one sees
const MAX_PLACES_EXTREME: int = 50
## Garments with a known spot that still shows. The poet blouse: the underside of her upper arm on the soft shape, as the
## fit leaves the armpit alone so that the sleeveless tops do not stick into her arm (headless_m2_verify)
## The riding dress: behind the armpit of the slim shape, no more than shows there without any fit
const KNOWN_PLACES: Dictionary = {"inner_01b_laced_vneck_poet": 55, "dress_04a_ranger_riding_dress": 35}
const SHAPES: Dictionary = {
	"neutral": {},
	"large bust": {"Body_Bust_Size": 1.0},
	"flat bust": {"Body_Bust_Size": -0.5},
	"curvy": {"Body_Bust_Size": 1.0, "Body_Hip_Width": 1.0, "Body_Glute_Volume": 1.0, "Body_Thigh_Fullness": 1.0},
	"slim": {"Body_Bust_Size": -0.5, "Body_Waist_Taper": 1.0, "Body_Hip_Width": -0.4, "Body_Glute_Volume": -0.3, "Body_Thigh_Fullness": -0.35, "Body_Arm_Tone": -0.35, "Body_Shoulder_Width": -0.4},
	"soft": {"fat": 1.0, "Body_Bust_Size": 0.6},
	"strong": {"muscle": 1.0, "Body_Shoulder_Width": 1.0, "Body_Arm_Tone": 1.0},
	"stocky": {"stocky": 1.0},
	"everything": {"Body_Bust_Size": 1.0, "Body_Waist_Taper": -1.0, "Body_Hip_Width": 1.0, "Body_Glute_Volume": 1.0, "Body_Thigh_Fullness": 1.0, "Body_Shoulder_Width": 1.0, "Body_Arm_Tone": 1.0, "fat": 1.0, "muscle": 1.0, "stocky": 1.0},
}
const SLOTS: PackedStringArray = ["LEGWEAR", "INNER_TOP", "GLOVES", "BOTTOM", "MID_TOP", "OUTER_COAT"]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var only: String = ""
	for arg: String in args:
		if arg.begins_with("--only="):
			only = arg.substr(7)
	var wdb: Node = root.get_node("WardrobeDB")
	var princess: Node3D = (load(SCENE) as PackedScene).instantiate() as Node3D
	root.add_child(princess)
	await process_frame

	var items: Dictionary = {} # slot -> ids
	for slot: String in SLOTS:
		items[slot] = []
	for slot: String in SLOTS:
		for data: GarmentData in wdb.call("get_garments_by_slot", GarmentData.SLOT_KEYS.find(slot)):
			if only.is_empty() or String(data.id).contains(only):
				(items[slot] as Array).append(data.id)
	var outfits: int = 0
	for slot: String in SLOTS:
		outfits = maxi(outfits, (items[slot] as Array).size())
	var failures: int = 0
	var checked: int = 0
	var worst: Dictionary = {} # garment -> [places, shape, depth, places over the limit of that shape]
	var fit_ms: float = 0.0
	for round_i: int in range(outfits):
		var profile: PrincessProfile = PrincessProfile.new()
		for slot: String in GarmentData.SLOT_KEYS:
			profile.set_equipped_item(slot, &"none")
		for slot: String in SLOTS:
			var list: Array = items[slot]
			if round_i < list.size():
				profile.set_equipped_item(slot, list[round_i])
		var covered: Dictionary = {}
		for shape_name: String in SHAPES:
			var shape: Dictionary = SHAPES[shape_name]
			for key: String in PrincessProfile.CANONICAL_MORPH_NAMES:
				if key.begins_with("Body_"):
					profile.set_morph(key, 0.0)
			profile.fat_mass = shape.get("fat", 0.0)
			profile.muscle_mass = shape.get("muscle", 0.0)
			profile.stocky_slender = shape.get("stocky", 0.0)
			for key: String in shape:
				if key.begins_with("Body_"):
					profile.set_morph(key, shape[key])
			var before: int = Time.get_ticks_msec()
			princess.call("apply_profile", profile, false)
			fit_ms = maxf(fit_ms, Time.get_ticks_msec() - before)
			if args.has("--nofit"):
				_unfit(princess)
			var shown: Dictionary = _measure(princess, covered, shape_name == "neutral")
			for garment: String in shown:
				checked += 1
				var places: int = shown[garment][0]
				var limit: int = maxi(KNOWN_PLACES.get(garment, 0), MAX_PLACES_EXTREME if shape_name == "everything" else MAX_PLACES)
				if not worst.has(garment) or places - limit > worst[garment][3]:
					worst[garment] = [places, shape_name, shown[garment][1], places - limit]

	var names: Array = worst.keys()
	names.sort()
	for garment: String in names:
		var bad: bool = worst[garment][3] > 0
		failures += 1 if bad else 0
		if bad or args.has("--report"):
			print("%s %s: %d places show on '%s', up to %.0f mm" % ["FAIL" if bad else "  ok", garment, worst[garment][0], worst[garment][1], worst[garment][2] * 1000.0])
	var hair_under: int = await _hair_under_cape(princess)
	if hair_under != 0:
		failures += 1
		print("FAIL hair: %d joints of her back hair hang inside the mantle" % hair_under)
	print("[outfit_fit] %d garments, %d measurements, slowest change of shape %.0f ms" % [names.size(), checked, fit_ms])
	if failures > 0 or names.is_empty():
		print("[outfit_fit] FAIL: %d garments or hair show through" % failures)
		quit(1)
		return
	print("[outfit_fit] PASS")
	quit(0)


## Joints of her still back hair that lie between her and the mantle's drape, or -1 without a mantle or hair to try
func _hair_under_cape(princess: Node3D) -> int:
	var profile: PrincessProfile = PrincessProfile.new()
	for slot: String in GarmentData.SLOT_KEYS:
		profile.set_equipped_item(slot, &"none")
	profile.set_equipped_item("OUTER_COAT", &"outer_05b_woodland_swallowtail_capelet")
	profile.hair_back_id = &"back_wavy"
	profile.hair_bangs_id = &"bangs_wavy"
	profile.hair_scalp_id = &"scalp_wavy"
	princess.call("apply_profile", profile, true)
	for _i: int in range(90):
		await process_frame
	var skel: Skeleton3D = princess.find_children("*", "Skeleton3D", true, false)[0]
	var cape: ContinuumClothLattice = (princess.get("_layered_cloth_mod") as LayeredClothPhysicsModifier3D).get_outer_lattice()
	var drape: TriangleMesh = cape.drape_surface() if cape != null else null
	if drape == null:
		return -1
	var to_cape: Transform3D = (skel.global_transform * skel.get_bone_global_pose(cape.parent_bone_idx) * cape.parent_bind_inv).affine_inverse()
	var under: int = 0
	var tried: int = 0
	for modifier: AnimeHairPhysicsModifier3D in princess.get("_hair_physics_modifiers"):
		var hair: Skeleton3D = modifier.get_skeleton()
		for chain: Dictionary in modifier.get("_chains"):
			if chain["is_bangs"]:
				continue
			for bone: int in chain["bones"]:
				var p: Vector3 = to_cape * (hair.global_transform * hair.get_bone_global_pose(bone).origin)
				var hit: Dictionary = drape.intersect_segment(Vector3(p.x, p.y, -0.4), Vector3(p.x, p.y, 0.9))
				if not hit.is_empty():
					tried += 1
					if p.z < (hit.position as Vector3).z - 0.005 and p.z > (hit.position as Vector3).z - 0.14:
						under += 1
	return under if tried > 0 else -1


func _unfit(princess: Node3D) -> void:
	var skel: Skeleton3D = princess.find_children("*", "Skeleton3D", true, false)[0]
	for mi: Node in skel.get_children():
		if mi is MeshInstance3D and mi.has_meta(GarmentBodyFit.SOURCE_META):
			var values: Array = []
			for b: int in range((mi as MeshInstance3D).mesh.get_blend_shape_count()):
				values.append((mi as MeshInstance3D).get_blend_shape_value(b))
			(mi as MeshInstance3D).mesh = mi.get_meta(GarmentBodyFit.SOURCE_META)
			for b: int in range(values.size()):
				(mi as MeshInstance3D).set_blend_shape_value(b, values[b])
			mi.remove_meta(GarmentBodyFit.STATE_META)


## Garment -> [places that show, deepest]. On the neutral shape, notes what each garment covers. Skin shows where a garment
## has slipped under it and nothing else she wears covers the place. "<lower> through <upper>" counts the layers.
func _measure(princess: Node3D, covered: Dictionary, is_neutral: bool) -> Dictionary:
	var skel: Skeleton3D = princess.find_children("*", "Skeleton3D", true, false)[0]
	var skin: Array = _posed(skel.get_node("Princess_Body") as MeshInstance3D)
	var worn: Array = [] # [id, posed arrays, soup]
	var all_faces: PackedVector3Array = PackedVector3Array()
	for slot: String in SLOTS:
		for mi: MeshInstance3D in princess.call("get_wardrobe_slot_meshes", slot):
			# the mesh without the cloth's own grid, which the shader would otherwise move
			var shaped: Array = _posed(mi, mi.get_meta("orig_lattice_mesh") if mi.has_meta("orig_lattice_mesh") else mi.mesh)
			var soup: TriangleMesh = TriangleMesh.new()
			soup.create_from_faces(_scaled(shaped[2]))
			all_faces.append_array(shaped[2])
			worn.append([String((princess.get("_equipped_wardrobe_ids") as Dictionary)[slot]), shaped, soup])
	var out: Dictionary = {}
	if all_faces.is_empty():
		return out
	var everything: TriangleMesh = TriangleMesh.new()
	everything.create_from_faces(_scaled(all_faces))
	for i: int in range(worn.size()):
		var garment_id: String = worn[i][0]
		out[garment_id] = _count(skin[0], skin[1], worn[i][2], everything, covered, garment_id, is_neutral)
		for j: int in range(i):
			var pair: String = "%s through %s" % [worn[j][0], garment_id]
			out[pair] = _count(worn[j][1][0], worn[j][1][1], worn[i][2], null, covered, pair, is_neutral)
	return out


func _count(verts: PackedVector3Array, normals: PackedVector3Array, soup: TriangleMesh, others: TriangleMesh, covered: Dictionary, key: String, is_neutral: bool) -> Array:
	if is_neutral:
		var list: PackedInt32Array = PackedInt32Array()
		for v: int in range(verts.size()):
			if not soup.intersect_segment((verts[v] + normals[v] * 0.0002) * RAY_SCALE, (verts[v] + normals[v] * 0.05) * RAY_SCALE).is_empty():
				list.append(v)
		covered[key] = list
	var places: int = 0
	var deepest: float = 0.0
	for v: int in covered.get(key, PackedInt32Array()):
		var p: Vector3 = verts[v]
		var n: Vector3 = normals[v]
		if not soup.intersect_segment((p - n * SHOWS_M) * RAY_SCALE, (p + n * 0.09) * RAY_SCALE).is_empty():
			continue
		var behind: Dictionary = soup.intersect_segment((p - n * SHOWS_M) * RAY_SCALE, (p - n * DEEP_M) * RAY_SCALE)
		if behind.is_empty():
			continue
		if others != null and not others.intersect_segment((p - n * SHOWS_M) * RAY_SCALE, (p + n * 0.09) * RAY_SCALE).is_empty():
			continue
		places += 1
		deepest = maxf(deepest, p.distance_to((behind.position as Vector3) / RAY_SCALE))
	return [places, deepest]


func _scaled(faces: PackedVector3Array) -> PackedVector3Array:
	var out: PackedVector3Array = faces.duplicate()
	for i: int in range(out.size()):
		out[i] *= RAY_SCALE
	return out


## [vertices, outward normals, triangle corners] of a mesh with its keys applied
func _posed(mi: MeshInstance3D, of: Mesh = null) -> Array:
	var mesh: ArrayMesh = (of if of != null else mi.mesh) as ArrayMesh
	var verts: PackedVector3Array = PackedVector3Array()
	var faces: PackedVector3Array = PackedVector3Array()
	var idx_all: PackedInt32Array = PackedInt32Array()
	for s: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(s)
		var shapes: Array = mesh.surface_get_blend_shape_arrays(s)
		var base: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var now: PackedVector3Array = base.duplicate()
		for b: int in range(mesh.get_blend_shape_count()):
			var at: int = mi.find_blend_shape_by_name(mesh.get_blend_shape_name(b))
			var w: float = mi.get_blend_shape_value(at) if at >= 0 else 0.0
			if absf(w) > 0.0005:
				var shape: PackedVector3Array = shapes[b][Mesh.ARRAY_VERTEX]
				var offset: bool = mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
				for v: int in range(now.size()):
					now[v] += (shape[v] - (Vector3.ZERO if offset else base[v])) * w
		var first: int = verts.size()
		verts.append_array(now)
		for i: int in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
			idx_all.append(first + i)
			faces.append(now[i])
	var sums: Dictionary = {}
	for i: int in range(0, idx_all.size(), 3):
		var n: Vector3 = (verts[idx_all[i + 2]] - verts[idx_all[i]]).cross(verts[idx_all[i + 1]] - verts[idx_all[i]])
		for k: int in range(3):
			var place: Vector3i = Vector3i((verts[idx_all[i + k]] * 20000.0).round())
			sums[place] = sums.get(place, Vector3.ZERO) + n
	var normals: PackedVector3Array = PackedVector3Array()
	normals.resize(verts.size())
	for v: int in range(verts.size()):
		normals[v] = (sums.get(Vector3i((verts[v] * 20000.0).round()), Vector3.UP) as Vector3).normalized()
	return [verts, normals, faces]
