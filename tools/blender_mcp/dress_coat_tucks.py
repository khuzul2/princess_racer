#!/usr/bin/env python3
"""
Shape keys that let a one-piece dress lie under an outer garment. Used by `build_dresses.py`.

- `Tuck_Coat` and `Tuck_Coat_Skirt` are for the long coats (outer garments with `Skirt_*` chains). They draw in what is
  wider than the inside of these coats: the skirt with its folds, bows and sashes. Below the coats the skirt gets its own
  width back. The first key holds the part down to the hips, the second one the part below them.
- `Tuck_Cape` is for the capes (outer garments with `Cape_*` chains) that are not sheer. Sleeves and frills lie down where a
  cape rests on them. A short skirt moves in behind her, or it would come through the cape in the saddle.

The game sets `Tuck_Coat` before it binds the cloth grid, so the moving cloth is tucked as well. The other two come after
it: the skirt has to keep its full width in the grid, or her legs come through it when she runs.

The inside is measured on the finished coats, so build the dresses again when a coat changes its cut.
"""

import json
import math
import struct

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

# Heights and angles at which the insides are measured. Angles as in the tailoring form: 0 = front, +90 deg = her left side.
N_Z = 137
Z_STEP = 0.01
N_ANG = 144
ANG_STEP = 2.0 * math.pi / N_ANG

# The bodice lies this far from the tailoring form, folds of its facets included. Cloth up to here is not pressed.
BODICE_M = 0.0065
# The tuck fades out between these heights. Above them are collars, straps and the shoulders.
TOP_Z = (1.27, 1.22)
# Least space for all layers of the dress together, where a coat lies tight on her back or hips
LEAST_ROOM_M = 0.0045
# Least distance of pressed cloth from the skin
SKIN_GAP_M = 0.0022
# Space between the widest cloth of the dress and the lining of a long coat, at the hips and at the hem of the coat
COAT_GAP_M = (0.004, 0.012)
# Between these heights the tuck goes over from `Tuck_Coat` into `Tuck_Coat_Skirt`.
HIPS_Z = (0.84, 0.70)

# Behind her, from this angle on, a floor-length skirt is fixed to her hips down to this height. Its cloth would pile up in
# the saddle and come out above the coat. For this, `Tuck_Coat` lifts these points so far that the game leaves them out of
# the cloth grid, which only takes points up to her waist. `Tuck_Coat_Skirt` puts them back after the bind.
FIXED_Z = 0.55
FIXED_ANG = math.radians(80.0)
FIXED_LIFT_M = 0.6
# The coats are open in front, 20 degrees to each side. Above the waist no coat lies there, so nothing has to give way.
FRONT_ANG = (math.radians(14.0), math.radians(22.0))
FRONT_Z = (0.93, 1.00)
# Skirts with a hem below this height are floor-length.
LONG_HEM_Z = 0.30

# Share of the upper arm down to which a sleeve lies flat under a cape, and where it is full again: in front and behind her
CAPE_SLEEVE_FRONT = (0.35, 0.60)
CAPE_SLEEVE_BACK = (0.55, 0.80)
# Distance of flat sleeves and frills from the skin under a cape
CAPE_SLEEVE_M = 0.0028
# In the saddle a short skirt follows the bones and not the cloth grid, and would come through a cape that lies on the horse.
# So it moves in behind her, by this share of its distance from the skin, but by no more than `CAPE_SEAT_MAX_M`. This fades
# in between these heights and angles. There are two pairs of angles, for the height of the cantle and for the hem below it,
# because the skirt has to keep covering the ends of the cantle.
CAPE_SEAT_Z = (0.94, 0.86)
CAPE_SEAT_ANG = ((130.0, 155.0), (108.0, 138.0))
CANTLE_Z = (0.72, 0.60)
CAPE_SEAT_SHARE = 0.5
CAPE_SEAT_MAX_M = 0.06


def smoothstep(edge0: float, edge1: float, x):
    t = np.clip((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def read_glb_surface(path: str) -> BVHTree:
    """Surface of a finished garment in Blender axes. An import would leave its materials and bones in the scene."""
    with open(path, "rb") as fh:
        data = fh.read()
    json_size = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + json_size])
    blob = data[20 + json_size + 8:]

    def numbers(index: int, dtype, width: int):
        acc = doc["accessors"][index]
        view = doc["bufferViews"][acc["bufferView"]]
        assert "byteStride" not in view and "sparse" not in acc, f"{path}: unexpected layout of the file"
        start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        return np.frombuffer(blob, dtype, acc["count"] * width, start)

    points, faces = [], []
    for prim in (p for mesh in doc["meshes"] for p in mesh["primitives"]):
        kind = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32}[doc["accessors"][prim["indices"]]["componentType"]]
        faces += (numbers(prim["indices"], kind, 1).astype(int).reshape(-1, 3) + len(points)).tolist()
        co = numbers(prim["attributes"]["POSITION"], np.float32, 3).reshape(-1, 3).tolist()
        points += [Vector((x, -z, y)) for x, y, z in co]
    return BVHTree.FromPolygons(points, faces)


def measure(form, surface: BVHTree, outside: bool):
    """
    Distance from the axis of the form to the first surface outside of her skin, or to the last one. NaN where there is none.
    Flaps of a coat that stick in her chest are left out.
    """
    table = np.full((N_Z, N_ANG), np.nan)
    for zi in range(N_Z):
        axis = form.axis(zi * Z_STEP)
        for ai in range(N_ANG):
            d, skin = form.direction(ai * ANG_STEP), form.radius(zi * Z_STEP, ai * ANG_STEP)
            hit = surface.ray_cast(axis + d * 1.5, -d, 1.5)[0] if outside else surface.ray_cast(axis + d * skin, d, 1.5)[0]
            if hit is not None:
                table[zi, ai] = (hit - axis).length
    return table


def close_gaps(table, least_share: float):
    """Bridges gaps around her, such as an open front. Rows with less cloth than `least_share` of the circle stay empty."""
    ang = np.arange(N_ANG)
    for row in table:
        good = np.isfinite(row)
        if good.mean() > least_share:
            row[:] = np.interp(ang, ang[good], row[good], period=N_ANG)
        else:
            row[:] = np.nan
    return [zi for zi in range(N_Z) if np.isfinite(table[zi, 0])]


def blur(table, sigma: float):
    """Gaussian blur over height and angle, `sigma` in samples."""
    reach = int(math.ceil(2.5 * sigma))
    weights = np.exp(-0.5 * (np.arange(-reach, reach + 1) / sigma) ** 2)
    weights /= weights.sum()
    padded = np.pad(np.pad(table, ((reach, reach), (0, 0)), mode="edge"), ((0, 0), (reach, reach)), mode="wrap")
    rows = sum(w * padded[k:k + N_Z] for k, w in enumerate(weights))
    return sum(w * rows[:, k:k + N_ANG] for k, w in enumerate(weights))


def look_up(table, z: float, phi: float) -> float:
    zf = max(0.0, min(N_Z - 1.001, z / Z_STEP))
    af = (phi / ANG_STEP) % N_ANG
    z0, a0 = int(zf), int(af) % N_ANG
    fz, fa, a1 = zf - z0, af % 1.0, (a0 + 1) % N_ANG
    low = table[z0, a0] * (1.0 - fa) + table[z0, a1] * fa
    high = table[z0 + 1, a0] * (1.0 - fa) + table[z0 + 1, a1] * fa
    return float(low * (1.0 - fz) + high * fz)


def room_under_coats(form, paths):
    """How wide the dress may be under every long coat, and the height of the lowest hem. Below it the coat's slope goes on."""
    inside = np.min([np.nan_to_num(measure(form, read_glb_surface(p), False), nan=np.inf) for p in paths], axis=0)
    rows = close_gaps(inside, 0.5)
    hem, top = rows[0], rows[-1]
    slope = (inside[hem + 2] - inside[hem + 12]) / 10.0
    for zi in range(N_Z):
        if zi < hem:
            inside[zi] = inside[hem] + slope * (hem - zi)
        elif zi > top:
            inside[zi] = inside[top]
    z = np.arange(N_Z)[:, None] * Z_STEP
    return inside - COAT_GAP_M[1] - (COAT_GAP_M[0] - COAT_GAP_M[1]) * smoothstep(hem * Z_STEP, 0.95, z), hem * Z_STEP


def width_of_dress(form, points, faces):
    """Widest cloth of the dress around each place. Smooth, so that the folds keep their shape when they are pressed."""
    table = measure(form, BVHTree.FromPolygons(points, faces), True)
    rows = close_gaps(table, 0.3)
    for zi in range(N_Z):
        table[zi] = table[min(rows, key=lambda row: abs(row - zi))]
    padded = np.pad(np.pad(table, ((2, 2), (0, 0)), mode="edge"), ((0, 0), (2, 2)), mode="wrap")
    return blur(np.max([padded[i:i + N_Z, k:k + N_ANG] for i in range(5) for k in range(5)], axis=0), 1.5)


def press(d: float, room: float, widest: float) -> float:
    """
    New distance of a point of the dress from the skin. Cloth between the bodice and the `widest` cloth around the point is
    pressed into the space between the bodice and the end of the `room`. Where even the bodice is too thick, it moves closer
    to the skin.
    """
    room = max(room, LEAST_ROOM_M)
    if widest <= room or d <= 0.0:
        return d
    thin = min(BODICE_M, 0.5 * room)
    if d <= BODICE_M:
        return d * thin / BODICE_M
    share = (d - BODICE_M) / max(widest - BODICE_M, 1e-4)
    return thin + (room - thin) * min(share, 1.1)


def move_over_skin(ref, form, co, new_distance):
    """
    Moves a point straight to or from the axis of the form. `new_distance(d, skin, z, phi)` gives its new distance from the
    skin: `d` is the old one and `skin` the radius of her body there.
    """
    axis = form.axis(co.z)
    phi = math.atan2(-co.x, co.y - axis.y)
    skin = form.radius(co.z, phi)
    d = math.hypot(co.x, co.y - axis.y) - skin
    new = new_distance(d, skin, co.z, phi)
    if abs(new - d) < 1e-5:
        return Vector()
    target = axis + form.direction(phi) * (skin + new)
    loc, nrm, _i, _d = ref.bvh.find_nearest(target, 0.03)
    if loc is not None and (target - loc).dot(nrm) < SKIN_GAP_M:
        target = loc + nrm * SKIN_GAP_M
    return target - co


def add_key(obj, name: str, moves):
    key = obj.shape_key_add(name=name, from_mix=False)
    base = np.empty(moves.size, np.float32)
    obj.data.vertices.foreach_get("co", base)
    key.data.foreach_set("co", base + moves.ravel().astype(np.float32))
    key.value = 0.0


def add_coat_tucks(obj, ref, form, moving, coat_paths):
    """
    `Tuck_Coat` and `Tuck_Coat_Skirt`. `moving` is False for sleeves and shoulder frills. Call it for the finished dress,
    before the export.
    """
    points = [v.co.copy() for v in obj.data.vertices]
    obj.data.calc_loop_triangles()
    faces = [tuple(t.vertices) for t in obj.data.loop_triangles if all(moving[i] for i in t.vertices)]
    width = width_of_dress(form, points, faces)
    room, hem = room_under_coats(form, coat_paths)
    z = np.arange(N_Z)[:, None] * Z_STEP
    room += (1.0 - smoothstep(0.02, hem, z)) * np.maximum(width - room, 0.0)

    def under_coat(d, skin, height, phi):
        new = press(d, look_up(room, height, phi) - skin, look_up(width, height, phi) - skin)
        front = (1.0 - float(smoothstep(*FRONT_ANG, abs(phi)))) * float(smoothstep(*FRONT_Z, height))
        return d + (new - d) * float(smoothstep(TOP_Z[0], TOP_Z[1], height)) * (1.0 - front)

    moves = np.array([move_over_skin(ref, form, co, under_coat) if moving[vi] and co.z < TOP_Z[0] else Vector()
                      for vi, co in enumerate(points)])
    below = smoothstep(*HIPS_Z, np.array([co.z for co in points]))[:, None]
    lift = np.zeros_like(moves)
    if min(co.z for co in points) < LONG_HEM_Z:
        chains = {group.index for group in obj.vertex_groups if group.name.startswith("Skirt_")}
        for vi, v in enumerate(obj.data.vertices):
            if v.co.z > FIXED_Z and abs(math.atan2(v.co.x, v.co.y)) > FIXED_ANG and any(g.group in chains for g in v.groups):
                lift[vi, 2] = FIXED_LIFT_M
    add_key(obj, "Tuck_Coat", moves * (1.0 - below) + lift)
    add_key(obj, "Tuck_Coat_Skirt", moves * below - lift)


def share_under_cape(ref, co) -> float:
    """1 where a sleeve lies flat under a cape, 0 where it stays full."""
    side = -1 if co.x < 0.0 else 1
    t = 2.0 * ref.arm_t(co, side)
    centre, tangent, _up, _fwd = ref.arm_center_and_frame(max(0.0, 0.5 * t), side)
    out = co - centre
    out -= tangent * out.dot(tangent)
    front = Vector((0.0, 1.0, 0.0)) - tangent * tangent.y
    behind = float(smoothstep(-0.2, 0.7, -out.dot(front) / max(out.length * front.length, 1e-6)))
    flat, full = ((1.0 - behind) * a + behind * b for a, b in zip(CAPE_SLEEVE_FRONT, CAPE_SLEEVE_BACK))
    return 1.0 - float(smoothstep(flat, full, t))


def add_cape_tuck(obj, ref, form, sleeve, frill, seat: bool = True):
    """
    `Tuck_Cape`, for a short dress with cloth on the shoulders. `sleeve` and `frill` tell which points belong to one. Their
    flat shape comes from `Tuck_Sleeves`. Without `seat` the skirt stays as it is.
    """
    flat = obj.data.shape_keys.key_blocks["Tuck_Sleeves"].data
    points = [v.co.copy() for v in obj.data.vertices]

    def under_cape(d, _skin, height, phi):
        low = smoothstep(*CANTLE_Z, height)
        start, full = (a + (b - a) * low for a, b in zip(*CAPE_SEAT_ANG))
        behind = smoothstep(start, full, math.degrees(abs(phi))) * smoothstep(*CAPE_SEAT_Z, height)
        return d - min(CAPE_SEAT_MAX_M, CAPE_SEAT_SHARE * max(0.0, d - BODICE_M)) * float(behind)

    moves = np.zeros((len(points), 3))
    for vi, co in enumerate(points):
        if frill[vi] or sleeve[vi]:
            loc, nrm, _i, _d = ref.bvh.find_nearest(flat[vi].co)
            lift = max(0.0, (flat[vi].co - loc).dot(nrm) - CAPE_SLEEVE_M)
            moves[vi] = (flat[vi].co - nrm * lift - co) * (1.0 if frill[vi] else share_under_cape(ref, co))
        elif seat and co.z < CAPE_SEAT_Z[0]:
            moves[vi] = move_over_skin(ref, form, co, under_cape)
    add_key(obj, "Tuck_Cape", moves)
