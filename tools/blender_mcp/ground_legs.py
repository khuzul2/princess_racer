"""Legs of the ground mounts horse, unicorn and kirin.

Below a cut at the elbow and above the hock the old legs are replaced by clean rings traced from the approved
Gate A sheets, with low sloping hooves. The joints of the rig come from the same tables, so that knees, hocks and
fetlocks bend where they are drawn. Used by `ground_body.py`. Coordinates are Blender's: +Y forward, +Z up.
"""
import math

import bmesh
import numpy as np
from mathutils import Vector

PX = 0.00473  # metres per pixel of the sheets

# Rings in sheet pixels: height, front edge and back edge ahead of the middle of the hoof, half width, width of the back edge
FRONT = (
    (118, 3.5, -23.0, 11.0, 0.72),
    (106, 1.5, -23.0, 10.3, 0.70),
    (97, 0.6, -24.0, 10.8, 0.66),
    (87, -0.4, -23.4, 10.6, 0.66),
    (78, -2.5, -21.0, 9.0, 0.66),
    (62, -4.0, -20.0, 7.8, 0.66),
    (48, -4.4, -20.0, 7.5, 0.66),
    (39, -3.5, -20.8, 8.3, 0.66),
    (31, -1.0, -20.4, 9.1, 0.66),
    (22.5, 3.2, -15.0, 8.2, 0.70),
)
REAR = (
    (138, 34.5, -7.0, 12.3, 0.62),
    (125, 26.0, -13.0, 9.6, 0.50),
    (114, 18.5, -20.5, 9.0, 0.44),
    (104, 11.5, -20.2, 9.6, 0.52),
    (94, 5.5, -19.0, 9.7, 0.62),
    (82, 1.5, -18.5, 8.1, 0.66),
    (62, -0.5, -19.0, 7.4, 0.66),
    (44, 0.0, -19.4, 7.9, 0.66),
    (34.5, 2.0, -18.2, 9.2, 0.66),
    (25.5, 5.2, -13.0, 8.5, 0.70),
)
JOINTS = {  # ahead of the middle of the hoof, height
    "front": dict(knee=(-11.6, 94.0), fetlock=(-10.6, 32.0), hoof=(0.0, 0.0)),
    "rear": dict(hock=(-3.0, 106.0), fetlock=(-8.0, 36.0), hoof=(0.0, 0.0)),
}
LEGS = {  # cut heights in metres, scale, and how far ahead of the middle of the cut the hoof stands (pixels)
    "mount_horse": dict(front=0.760, rear=0.780, scale=1.07, ahead=(7.0, -22.0)),
    "mount_unicorn": dict(front=0.750, rear=0.770, scale=1.05, ahead=(7.0, -22.0)),
    "mount_kirin": dict(front=0.655, rear=0.670, scale=0.95, ahead=(7.0, -22.0)),
}


def ring(cx, cy, z, front, back, half, sharp):
    """Eight points around a leg, from the front over the +x side."""
    mid, d = 0.5 * (front + back), 0.5 * (front - back)
    ys = (1.0, 0.74, 0.0, -0.76, -1.0, -0.76, 0.0, 0.74)
    xs = (0.0, 0.72, 1.0, sharp, 0.0, -sharp, -1.0, -0.72)
    return [(cx + half * x, cy + mid + d * y, z) for x, y in zip(xs, ys)]


def foot_ring(centre, n, ahead, behind, half, z_front, z_back):
    """Outline of a hoof seen from above, from the toe over the +x side."""
    out = []
    for k in range(n):
        a = 2 * math.pi * k / n
        c, s = math.cos(a), math.sin(a)
        y = (ahead if c > 0 else behind) * math.copysign(abs(c) ** 0.92, c)
        out.append((centre[0] + half * math.copysign(abs(s) ** 0.86, s), centre[1] + y, z_back + (z_front - z_back) * (c + 1) / 2))
    return out


def new_legs(shape, arm, mount_id):
    """Replace the legs below the cuts. Returns the joints as {(side, sign): {name: (x, y, z)}}."""
    import ground_body as gb

    spec = LEGS[mount_id]
    k = PX * spec["scale"]
    skin = shape.of("mat_mount_body")
    bm, names = gb.to_bmesh(shape, skin)
    slits = [e for e in bm.edges if e.is_boundary]
    if slits:
        bmesh.ops.holes_fill(bm, edges=slits, sides=14)
    legs = [(side, sgn) for side in ("front", "rear") for sgn in (1, -1)]
    mid = 0.5 * (arm.data.bones["FrontFoot_R"].head_local.y + arm.data.bones["RearFoot_R"].head_local.y)

    def here(q, side, sgn):
        return q.x * sgn > 0 and (q.y > mid) == (side == "front")

    for side, sgn in legs:
        zc = spec[side]
        fs = [f for f in bm.faces if here(f.calc_center_median(), side, sgn) and min(v.co.z for v in f.verts) < zc]
        geom = list({e for f in fs for e in f.edges} | {v for f in fs for v in f.verts}) + fs
        bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-4, plane_co=Vector((0, 0, zc)), plane_no=Vector((0, 0, 1)))
        gone = [f for f in bm.faces if here(f.calc_center_median(), side, sgn) and f.calc_center_median().z < zc]
        bmesh.ops.delete(bm, geom=gone, context="FACES")
        bmesh.ops.remove_doubles(bm, verts=[v for v in bm.verts if v.is_boundary and here(v.co, side, sgn)], dist=0.008)
    base = gb.from_bmesh(shape, bm, names, skin)
    rims = {}
    for side, sgn in legs:
        edges = [e for e in bm.edges if e.is_boundary and all(here(v.co, side, sgn) for v in e.verts)]
        rims[side, sgn] = [base + i for i in gb.walk(edges, lambda q: q.y, lambda q: q.x)]
    bm.free()
    shape.drop([i for i in shape.of("mat_mount_accents") if max(shape.co[v][2] for v in shape.faces[i]) < 0.13])
    body, horn = shape.index("mat_mount_body"), shape.index("mat_mount_accents")
    joints = {}
    for side, sgn in legs:
        rim, table = rims[side, sgn], FRONT if side == "front" else REAR
        bone = ("Front" if side == "front" else "Rear") + "Foot_" + ("R" if sgn > 0 else "L")
        q = np.array([shape.co[i] for i in rim])
        cut = 0.5 * (q.min(0) + q.max(0))
        x1 = arm.data.bones[bone].head_local.x
        y1 = cut[1] + spec["ahead"][0 if side == "front" else 1] * k
        lf = gb.Loft()
        prev = top = lf.put(q)
        for i, (h, f, b, half, sharp) in enumerate(table):
            t = min(1.0, (i + 1) / 4)
            cur = lf.put(ring(cut[0] + (x1 - cut[0]) * t, y1, h * k, f * k, b * k, half * k, sharp))
            (lf.zipper if i == 0 else lf.bridge)(prev, cur)
            prev = cur
        s = spec["scale"]
        crown = lf.put(foot_ring((x1, y1 - 0.012 * s), 10, 0.050 * s, 0.049 * s, 0.051 * s, 0.079 * s, 0.045 * s))
        inner = lf.put(foot_ring((x1, y1 - 0.012 * s), 5, 0.036 * s, 0.036 * s, 0.036 * s, 0.071 * s, 0.042 * s))
        lf.zipper(prev, crown)
        lf.zipper(crown, inner)
        lf.cap(inner)
        at, n = len(shape.co), len(top)
        shape.co += lf.co
        shape.w += [shape.w[i] for i in rim] + [{bone: 1.0}] * (len(lf.co) - n)
        shape.add([tuple(rim[v] - at if v < n else v for v in f) for f in lf.faces], body, at)
        hf = gb.Loft()
        up = hf.put(foot_ring((x1, y1 - 0.012 * s), 12, 0.0475 * s, 0.047 * s, 0.0485 * s, 0.082 * s, 0.048 * s))
        low = hf.put(foot_ring((x1, y1), 12, 0.080 * s, 0.066 * s, 0.064 * s, 0.0, 0.0))
        hf.bridge(up, low)
        hf.cap(low)
        at = len(shape.co)
        shape.co += hf.co
        shape.w += [{bone: 1.0}] * len(hf.co)
        shape.add(hf.faces, horn, at)
        for i in range(len(shape.faces) - len(hf.faces), len(shape.faces)):
            shape.uv[i] = [(0.12, 0.2 + 0.6 * min(1.0, shape.co[v][2] / (0.082 * s))) for v in shape.faces[i]]
        joints[side, sgn] = {name: (x1, y1 + f * k, h * k) for name, (f, h) in JOINTS[side].items()}
    return joints
