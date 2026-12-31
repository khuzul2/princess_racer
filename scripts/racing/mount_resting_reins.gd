class_name MountRestingReins
extends RefCounted
## Reins of a ground mount while nobody rides, as the approved sheets show them: one closed loop that hangs from both bit
## rings, runs along the neck and lies on the saddle, in front of the pommel or behind its horn.

## loop, leave      middle of the loop and the point on the right where it leaves the saddle, from SaddleAnchor (metres)
## length           strap from the bit ring to `leave`
## low, wide        height of its hanging part over SaddleAnchor when the mount stands, and how far it stands out there
## rise, turn, bend share of the strap where it has reached the neck, where it turns in to the saddle, and how sharply
const SPEC: Dictionary = {
	"mount_horse": {"loop": Vector3(0.0, -0.0026, -0.2235), "leave": Vector3(0.085, -0.0266, -0.231), "length": 0.87, "low": -0.17, "wide": 0.204, "rise": 0.46, "turn": 0.76, "bend": 6.0},
	"mount_unicorn": {"loop": Vector3(0.0, 0.0479, -0.1309), "leave": Vector3(0.062, 0.0379, -0.1809), "length": 0.85, "low": -0.162, "wide": 0.173, "rise": 0.46, "turn": 0.7, "bend": 2.0},
	"mount_kirin": {"loop": Vector3(0.0, 0.0455, -0.1179), "leave": Vector3(0.06, 0.031, -0.1599), "length": 0.765, "low": -0.15, "wide": 0.192, "rise": 0.44, "turn": 0.58, "bend": 2.6},
	"mount_pony": {"loop": Vector3(0.0, -0.0416, -0.1474), "leave": Vector3(0.1, -0.0481, -0.1514), "length": 0.54, "low": -0.208, "wide": 0.171, "rise": 0.48, "turn": 0.8, "bend": 6.0},
}

const HANG: int = 18 ## rows from the bit to `leave`, closer together toward the saddle
const HOOK: int = 5 ## rows from there to the middle of the loop
const SEG: int = 4 ## corners of the strap, so that the loop has no more triangles than the two reins in the rider's hands

static var _index: PackedInt32Array = PackedInt32Array() # the same for every loop


static func fits(mount_id: String) -> bool:
	return SPEC.has(mount_id)


## Draws the loop into `mesh`. All places are in the space of the mount; `thick` and `broad` are half the strap's size.
static func lay(mesh: ArrayMesh, mount_id: String, bit_l: Vector3, bit_r: Vector3, saddle: Transform3D, thick: float, broad: float) -> void:
	var points: PackedVector3Array = PackedVector3Array()
	var faces: PackedVector3Array = PackedVector3Array() # where the broad side of the strap looks
	var head_x: float = (bit_l.x + bit_r.x) * 0.5
	_side(points, faces, SPEC[mount_id], 1.0, bit_r, head_x, saddle)
	var left: PackedVector3Array = PackedVector3Array()
	var left_faces: PackedVector3Array = PackedVector3Array()
	_side(left, left_faces, SPEC[mount_id], -1.0, bit_l, head_x, saddle)
	for i: int in range(left.size() - 2, -1, -1): # both sides end in the same middle point
		points.append(left[i])
		faces.append(left_faces[i])

	var rows: int = points.size()
	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	verts.resize(rows * SEG)
	norms.resize(rows * SEG)
	for i: int in range(rows):
		var along: Vector3 = (points[mini(i + 1, rows - 1)] - points[maxi(i - 1, 0)]).normalized()
		var out: Vector3 = (faces[i] - along * faces[i].dot(along)).normalized()
		var edge: Vector3 = out.cross(along)
		for k: int in range(SEG):
			var to_out: float = 1.0 if k == 0 or k == 3 else -1.0
			var to_edge: float = 1.0 if k < 2 else -1.0
			norms[i * SEG + k] = (out * to_out + edge * to_edge) * sqrt(0.5)
			verts[i * SEG + k] = points[i] + out * (to_out * thick) + edge * (to_edge * broad)
	if _index.is_empty():
		for i: int in range(rows - 1):
			for k: int in range(SEG):
				var a: int = i * SEG + k
				var b: int = i * SEG + (k + 1) % SEG
				_index.append_array(PackedInt32Array([a, b, b + SEG, a, b + SEG, a + SEG]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = _index
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## One side from the bit ring to the middle of the loop. The strap keeps its length, so it hangs lower when the head comes
## closer. The lower it hangs and the more the mount rears, the wider the part of the neck and shoulder that it must clear.
static func _side(points: PackedVector3Array, faces: PackedVector3Array, spec: Dictionary, side: float, bit: Vector3, head_x: float, saddle: Transform3D) -> void:
	var size: float = saddle.basis.y.length()
	var ahead: Vector3 = -saddle.basis.z.normalized()
	var tilt: float = absf(atan2(ahead.y, Vector2(ahead.x, ahead.z).length()))
	var middle: Vector3 = saddle * (spec["loop"] as Vector3)
	var leave: Vector3 = saddle * ((spec["leave"] as Vector3) * Vector3(side, 1.0, 1.0))
	var chord: float = bit.distance_to(leave)
	var sag: float = sqrt(maxf(0.0, 0.375 * chord * (float(spec["length"]) * size - chord))) # parabola of that length

	var low_t: float = _share(8)
	var low_point: Vector3 = bit.lerp(leave, low_t) - Vector3(0.0, sag * 4.0 * low_t * (1.0 - low_t), 0.0)
	var lower: float = float(spec["low"]) * size - (low_point - saddle.origin).dot(saddle.basis.y.normalized())
	var stand_out: float = (float(spec["wide"]) + 0.05 * tilt) * size + 0.45 * maxf(0.0, lower)
	var out_x: float = lerpf(saddle.origin.x, head_x, 0.35) + side * stand_out
	var rise: float = maxf(0.1, float(spec["rise"]) - 0.30 * tilt)
	for i: int in range(HANG):
		var t: float = _share(i)
		var p: Vector3 = bit.lerp(leave, t)
		p.y -= sag * 4.0 * t * (1.0 - t)
		p.x = lerpf(bit.x, out_x, smoothstep(0.0, rise, t))
		p.x = lerpf(p.x, leave.x, pow(clampf((t - float(spec["turn"])) / (1.0 - float(spec["turn"])), 0.0, 1.0), float(spec["bend"])))
		points.append(p)
		faces.append(_facing(side, 1.1 * smoothstep(0.78, 1.0, t)))
	for i: int in range(1, HOOK + 1):
		var u: float = float(i) / float(HOOK)
		var c: float = cos(u * PI * 0.5)
		points.append(middle + (leave - middle) * Vector3(c, c * c, c * c))
		faces.append(_facing(side, lerpf(1.1, PI * 0.5, u)))


static func _share(row: int) -> float:
	return 1.0 - pow(1.0 - float(row) / float(HANG - 1), 1.35)


## The broad side looks outward along the neck and up where the strap lies on the saddle.
static func _facing(side: float, up: float) -> Vector3:
	return Vector3(side * cos(up), sin(up), 0.0)
