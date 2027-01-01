"""Body of the lion: skin, eyes, joints and weights after the template in `ground_lion.py`, with its coat. Used by
`build_ground_mounts.py`. Coordinates are Blender's: +Y forward, +Z up, right side +X.
"""
import os

import bpy
import numpy as np

import ground_body as gb
import ground_coat
import ground_lion as gl
import ground_lion_coat as glc
from ground_lion_rig import LionRig

THIN = {"lid": 0.0, "fold": 0.0, "pit": 0.0, "mouth": 0.0, "teeth": 0.35}  # drawn outline of the parts, 0.85 elsewhere


def mirrored(weights):
    other = lambda n: n[:-2] + {"_R": "_L", "_L": "_R"}[n[-2:]] if n[-2:] in ("_R", "_L") else n
    return {other(n): x for n, x in weights.items()}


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
