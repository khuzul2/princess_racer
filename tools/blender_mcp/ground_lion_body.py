"""Body of the lion: skin, eyes, joints and weights after the template in `ground_lion.py`, with its coat. Used by
`build_ground_mounts.py`. Coordinates are Blender's: +Y forward, +Z up, right side +X.
"""
import math
import os

import bpy
import numpy as np

import ground_body as gb
import ground_coat
import ground_lion as gl
import ground_lion_coat as glc
from ground_lion_rig import LionRig

THIN = {"lid": 0.0, "fold": 0.0, "pit": 0.0, "mouth": 0.0, "teeth": 0.35}  # drawn outline of the parts, 0.85 elsewhere
CREASE = ((351.0, 389.0, 8.0), (363.0, 397.0, 21.0))  # from and to, in pixels of the sheet: behind the corner of the mouth the skin folds when he roars, and its outline would come through


def mirrored(weights):
    other = lambda n: n[:-2] + {"_R": "_L", "_L": "_R"}[n[-2:]] if n[-2:] in ("_R", "_L") else n
    return {other(n): x for n, x in weights.items()}


def part_tail(shape, corners):
    """The tail hangs free from its root on. At these corners, which it shares with the skin below it, both get a normal of
    their own, or dark and light wedges run from there over the rump."""
    near = [i for i in shape.of("mat_mount_body") if corners & set(shape.faces[i])]
    tail, acc = {i: all(shape.part.get(v) == "tail" for v in shape.faces[i]) for i in near}, {}
    for i in near:
        f = shape.faces[i]
        for k, v in enumerate(f):
            a, b = shape.co[f[(k + 1) % 3]] - shape.co[v], shape.co[f[k - 1]] - shape.co[v]
            n = np.cross(a, b)
            acc[v, tail[i]] = acc.get((v, tail[i]), 0.0) + n / np.linalg.norm(n) * math.atan2(np.linalg.norm(n), float(a @ b))
    around = {}  # the rump goes on there as it is beside the tail, without the fold that the tail hides
    for i in near:
        for v in corners & set(shape.faces[i]) if not tail[i] else ():
            around.setdefault(v, []).extend(n for u, n in zip(shape.faces[i], shape.nrm[i]) if u not in corners)
    for v, seen in around.items():
        if seen:
            acc[v, False] = np.sum(seen, axis=0)
    for i in near:
        shape.nrm[i] = [acc[v, tail[i]] / np.linalg.norm(acc[v, tail[i]]) if v in corners else n for v, n in zip(shape.faces[i], shape.nrm[i])]
        if not tail[i]:
            shape.alpha[i] = [0.0 if v in corners else x for v, x in zip(shape.faces[i], shape.alpha[i])]  # no ink line from the root outward


def rebuild(arm, obj, mount_id, masks=None):
    """New skin with nose, mouth and teeth in place of the old one. Returns template, rig and shape like `ground_body.rebuild`."""
    shape = gb.Shape.read(obj)
    sockets = {o.name.split(".")[0]: np.array(o.matrix_world.translation[:]) for o in bpy.data.objects if o.type == "EMPTY"}
    t = gl.LionTemplate()
    shape.drop(shape.of("mat_mount_body") + shape.of("mat_mount_accents"))
    right, left, _ = gb.add_template(shape, t, t)
    uv, part = glc.layout(t)
    ground_coat.skin_uv(shape, uv)
    own, hollow = shape.index("mat_mount_accents"), {x[t.head_base + v] for x in (right, left) for v in t.head.around if t.head_base + v in x}
    crease = np.flatnonzero(((t.pixel(np.array(t.co)) > CREASE[0]) & (t.pixel(np.array(t.co)) < CREASE[1])).all(axis=1))
    hollow |= {x[v] for x in (right, left) for v in crease if v in x}
    for (r, l), q, name in zip(shape.twins, uv, part):
        for i in (r, l):
            shape.alpha[i] = [THIN.get(shape.part[v], 0.0 if v in hollow else 0.85) for v in shape.faces[i]]
        if name in glc.OWN:
            shape.mat[r] = shape.mat[l] = own
            shape.uv[l] = [tuple(c) for c in q[::-1]]  # both halves show the same half of the picture
    gb.new_eyes(shape, arm, t)
    rig = LionRig(arm, t)
    rig.place_bones(arm)
    for v, w in enumerate(rig.whole(t.co)):
        if v in right and t.tag[v] != "fold":  # the fold moves with the lid, see `new_eyes`
            shape.w[right[v]] = w
            if left[v] != right[v]:
                shape.w[left[v]] = mirrored(w)
    gb.pattern_uv(shape)
    if masks:
        glc.paint(t, uv, part, *(os.path.join(masks, f"{mount_id}_{x}.png") for x in ("body_mask", "ilm_rgba")))
        glc.paint_accents(*(os.path.join(masks, f"{mount_id}_accent_{x}.png") for x in ("detail", "mask")))
    shape.smooth("mat_mount_body")
    shape.smooth("mat_mount_accents")
    gb.light_lids(shape, t)
    part_tail(shape, {half[v] for half in (right, left) for v in t.rows["tail0"][2:]})
    shape.write(obj, arm)
    for o in bpy.data.objects:
        if o.type == "EMPTY" and o.name.startswith("ReinBit"):
            o.parent_bone = "Spine_05"  # he wears no bridle: the reins hang from the rings of the breast strap
    places = {"ChamfronSocket": t.head.p(338.0, 334.0), "SaddleAnchor": t.at(*gl.SADDLE_ANCHOR)}
    for name in ("Stirrup_L", "Stirrup_R", "PassengerSnatchAnchor"):
        places[name] = places["SaddleAnchor"] + np.round(sockets[name] - sockets["SaddleAnchor"], 5)
    for name, q in places.items():
        gb.place_socket(name, q)
    return t, rig, shape
