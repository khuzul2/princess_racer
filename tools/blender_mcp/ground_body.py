"""Bodies of the ground mounts horse, unicorn and kirin.

The skin comes from the shared template in `ground_template.py`; eyes and horn are kept from the old models. Joints
and weights come from `ground_rig.py`, texture coordinates from `ground_coat.py`. Used by `build_ground_mounts.py`.
Coordinates are Blender's: +Y forward, +Z up, right side +X.
"""
import math
import os

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import clean_and_decimate as cad
import ground_coat
import ground_rig
import ground_template as gt
from ground_loft import PX, Loft


class Shape:
    """Editable copy of a skinned mesh. Faces keep their material, corner UVs, normals and outline thickness."""

    def __init__(self):
        self.co, self.w, self.faces, self.mat, self.uv, self.uv2, self.nrm, self.alpha = [], [], [], [], [], [], [], []
        self.materials = []
        self.pixel, self.part, self.twins = {}, {}, []  # of the template: sheet pixel and part of a vertex, mirrored pairs of faces

    @classmethod
    def read(cls, obj):
        me, s = obj.data, cls()
        names = {g.index: g.name for g in obj.vertex_groups}
        s.materials = list(me.materials)
        s.co = [np.array(v.co[:]) for v in me.vertices]
        s.w = [{names[g.group]: g.weight for g in v.groups if g.weight > 1e-4} for v in me.vertices]
        u1, u2 = me.uv_layers[0].data, me.uv_layers[1].data if len(me.uv_layers) > 1 else me.uv_layers[0].data
        col = me.color_attributes[0].data
        for p in me.polygons:
            s.faces.append(tuple(p.vertices))
            s.mat.append(p.material_index)
            s.uv.append([tuple(u1[l].uv) for l in p.loop_indices])
            s.uv2.append([tuple(u2[l].uv) for l in p.loop_indices])
            s.nrm.append([np.array(me.corner_normals[l].vector[:]) for l in p.loop_indices])
            s.alpha.append([col[l].color[3] for l in p.loop_indices])
        return s

    def index(self, name):
        return next(i for i, m in enumerate(self.materials) if m and m.name.startswith(name))

    def of(self, name):
        k = self.index(name)
        return [i for i, m in enumerate(self.mat) if m == k]

    def weld(self, face_ids, eps=1e-4):
        """Give the faces shared corners wherever they touch."""
        first, move = {}, {}
        for i in face_ids:
            for v in self.faces[i]:
                key = tuple(np.round(self.co[v] / eps).astype(int))
                move[v] = first.setdefault(key, v)
        for i in face_ids:
            self.faces[i] = tuple(move[v] for v in self.faces[i])

    def add(self, faces, mat, base, uv2=None):
        for f in faces:
            self.faces.append(tuple(base + i for i in f))
            self.mat.append(mat)
            self.uv.append([(0.5, 0.5)] * len(f))
            self.uv2.append([(0.5, 0.5)] * len(f) if uv2 is None else [uv2[i] for i in f])
            self.nrm.append([None] * len(f))
            self.alpha.append([0.85] * len(f))

    def drop(self, face_ids):
        gone = set(face_ids)
        for a in ("faces", "mat", "uv", "uv2", "nrm", "alpha"):
            setattr(self, a, [x for i, x in enumerate(getattr(self, a)) if i not in gone])

    def smooth(self, name):
        """Angle-weighted smooth normals for all faces of one material."""
        ids, acc = self.of(name), {}
        for i in ids:
            f = self.faces[i]
            p = [self.co[v] for v in f]
            for k in range(len(f)):
                a, b = p[(k + 1) % len(f)] - p[k], p[k - 1] - p[k]
                n = np.cross(a, b)
                ln = np.linalg.norm(n)
                if ln < 1e-12:
                    continue
                ang = math.atan2(ln, float(a @ b))
                key = tuple(np.round(p[k] / 1e-4).astype(int))
                acc[key] = acc.get(key, 0.0) + n / ln * ang
        for i in ids:
            out = []
            for v in self.faces[i]:
                n = acc.get(tuple(np.round(self.co[v] / 1e-4).astype(int)), np.array([0.0, 0.0, 1.0]))
                out.append(n / max(1e-9, np.linalg.norm(n)))
            self.nrm[i] = out

    def write(self, obj, arm):
        used = sorted({v for f in self.faces for v in f})
        new = {v: i for i, v in enumerate(used)}
        me = bpy.data.meshes.new("Mount_Body")
        me.from_pydata([tuple(self.co[v]) for v in used], [], [tuple(new[v] for v in f) for f in self.faces])
        for m in self.materials:
            me.materials.append(m)
        a, b = me.uv_layers.new(name="UVMap"), me.uv_layers.new(name="UVMap.001")
        normals = []
        for p, f, m, u, u2, n in zip(me.polygons, self.faces, self.mat, self.uv, self.uv2, self.nrm):
            p.material_index, p.use_smooth = m, True
            order = [list(p.vertices).index(new[v]) for v in f]
            for k, li in enumerate(p.loop_indices):
                j = order.index(k) if k in order else k
                a.data[li].uv, b.data[li].uv = u[j], u2[j]
                normals.append(Vector(n[j]))
        old = obj.data
        obj.data = me
        bpy.data.meshes.remove(old)
        obj.vertex_groups.clear()
        groups = {b_.name: obj.vertex_groups.new(name=b_.name) for b_ in arm.data.bones if b_.name != "Root"}
        for v in used:
            top = sorted(((k, x) for k, x in self.w[v].items() if x > 1e-3 and k in groups), key=lambda t: -t[1])[:4]
            s = sum(x for _, x in top)
            for k, x in top:
                groups[k].add([new[v]], x / s, "REPLACE")
        me.normals_split_custom_set(normals)
        me.update()
        a.active = True
        cad.bake_outline_vertex_colors(obj)
        me.normals_split_custom_set(normals)
        me.update()
        col = me.color_attributes["COLOR"].data
        for p, al in zip(me.polygons, self.alpha):
            for li, x in zip(p.loop_indices, al):
                c = col[li].color
                col[li].color = (c[0], c[1], c[2], x)


def add_template(shape, t, paper):
    """Skin and hooves of template `t`, both halves. `paper` is the horse's template: all mounts share its faces."""
    skin, horn = shape.index("mat_mount_body"), shape.index("mat_mount_accents")

    def halves(co, faces, mat, tags=None, pixels=None):
        used, right, left = sorted({v for f in faces for v in f}), {}, {}
        for sgn, new in ((1.0, right), (-1.0, left)):
            for v in used:
                q = np.array(co[v], float)
                if abs(q[0]) < 1e-9:
                    q[0] = 0.0
                    if v in right:
                        new[v] = right[v]
                        continue
                new[v] = len(shape.co)
                shape.co.append(q * (sgn, 1, 1))
                shape.w.append({})
                if tags is not None:
                    shape.part[new[v]] = tags[v]
                    shape.pixel[new[v]] = pixels[v] * (1, 1, sgn)
        a = len(shape.faces)
        shape.add([tuple(right[v] for v in f) for f in faces], mat, 0)
        shape.add([tuple(left[v] for v in f[::-1]) for f in faces], mat, 0)
        return right, left, [(a + i, a + len(faces) + i) for i in range(len(faces))]

    right, left, shape.twins = halves(t.co, paper.faces, skin, t.tag, paper.pixel(np.array(paper.co)))
    feet = {}
    for (side, lf), (_, pf) in zip(t.hooves, paper.hooves):
        r, l, pairs = halves(lf.co, pf.faces, horn)
        top = max(q[2] for q in lf.co)
        for i in (i for pair in pairs for i in pair):
            shape.uv[i] = [(0.12, 0.2 + 0.6 * float(shape.co[v][2]) / top) for v in shape.faces[i]]
        for ids, s in ((r, "_R"), (l, "_L")):
            for v in ids.values():
                shape.w[v] = {("Front" if side == "front" else "Rear") + "Foot" + s: 1.0}
        feet[side] = top
    return right, left, feet


def rebuild(arm, obj, mount_id, masks=None):
    """New skin, hooves and horn parts in place of the old ones, with joints and weights to match. With `masks`, a
    folder, the coat pictures are written too."""
    shape = Shape.read(obj)
    sockets = {o.name.split(".")[0]: np.array(o.matrix_world.translation[:]) for o in bpy.data.objects if o.type == "EMPTY"}
    t = gt.Template(mount_id)
    paper = t if mount_id == "mount_horse" else gt.Template("mount_horse")
    accents = [i for i in shape.of("mat_mount_accents") if mount_id != "mount_unicorn" or min(shape.co[v][2] for v in shape.faces[i]) < 0.5]
    shape.drop(shape.of("mat_mount_body") + accents)
    right, left, feet = add_template(shape, t, paper)
    if mount_id == "mount_kirin":
        new_antlers(shape, t.head)
    if mount_id == "mount_unicorn":
        move_horn(shape, t.head)
    place_eyes(shape, arm, t)
    thin_eyes(shape)
    rig = ground_rig.Rig(arm, t)
    rig.place_bones(arm)
    skin = sorted(shape.part)
    for v, w in zip(skin, rig.skin([shape.co[v] for v in skin])):
        q, part, s = shape.co[v], shape.part[v], "R" if shape.co[v][0] > 0 else "L"
        if part == "chin":
            far = np.linalg.norm(q * (1 if s == "R" else -1, 1, 1) - t.head.corner()) / (PX * t.head.s)
            x = float(np.clip((far - 4.0) / 9.0, 0.0, 1.0))
            w = {"Jaw": 0.35 + 0.65 * x, "Head": 0.65 - 0.65 * x}
        elif part in ("ear_R", "ear_L"):
            w = {"Ear_" + s: 1.0}
        elif part in ("leg_f", "leg_r") and q[2] < (1.04 * feet["front" if part == "leg_f" else "rear"]):
            w = {("Front" if part == "leg_f" else "Rear") + "Foot_" + s: 1.0}
        shape.w[v] = w
    pattern_uv(shape)
    uv, part = ground_coat.layout(paper)
    ground_coat.skin_uv(shape, uv)
    if masks:
        ground_coat.paint(mount_id, t, paper, uv, part, os.path.join(masks, f"{mount_id}_body_mask.png"), os.path.join(masks, f"{mount_id}_ilm_rgba.png"))
    shape.smooth("mat_mount_body")
    shape.smooth("mat_mount_accents")
    shape.write(obj, arm)
    head = t.head
    places = {"ReinBit_R": head.p(338.5, 343.0, 19.5), "ReinBit_L": head.p(338.5, 343.0, 19.5) * (-1, 1, 1), "ChamfronSocket": head.p(334.0, 283.0)}
    places["SaddleAnchor"] = t.joint(gt.SOCKETS["SaddleAnchor"])
    for name in ("Stirrup_L", "Stirrup_R", "PassengerSnatchAnchor"):
        places[name] = places["SaddleAnchor"] + sockets[name] - sockets["SaddleAnchor"]
    for name, q in places.items():
        place_socket(name, q)
    return t, rig, shape


def place_socket(name, q):
    o = next(o for o in bpy.data.objects if o.type == "EMPTY" and o.name.startswith(name))
    m = o.matrix_world.copy()
    m.translation = Vector(q)
    o.matrix_world = m


EYE_AT = (350.0, 291.5)  # sheet pixel of the pupil
EYE_SCALE = {"mount_horse": 1.05, "mount_unicorn": 1.05, "mount_kirin": 1.05}


def place_eyes(shape, arm, t):
    """Set the eyes on the new cheeks and move every bone of the head to its new place."""
    skin, head, mount_id, ear = shape.of("mat_mount_body"), t.head, t.id, t.spec["ear"]
    tree = BVHTree.FromPolygons([Vector(q) for q in shape.co], [shape.faces[i] for i in skin])
    moved = {}
    for s, sgn in (("R", 1.0), ("L", -1.0)):
        ids = sorted({v for name in ("mat_mount_eye_sclera", "mat_mount_eye_iris", "mat_mount_eyelash") for i in shape.of(name) for v in shape.faces[i] if shape.co[v][0] * sgn > 0})
        iris = sorted({v for i in shape.of("mat_mount_eye_iris") for v in shape.faces[i] if shape.co[v][0] * sgn > 0})
        scl = sorted({v for i in shape.of("mat_mount_eye_sclera") for v in shape.faces[i] if shape.co[v][0] * sgn > 0})
        pts = np.array([shape.co[v] for v in iris])
        c0 = pts.mean(0)
        n0 = np.linalg.svd(pts - c0)[2][2]
        n0 = n0 * math.copysign(1.0, n0[0] * sgn)
        k = EYE_SCALE[mount_id] * head.s / 1.05
        # skin around the pupil: average plane of a few rays
        target = head.p(*EYE_AT)
        hits = []
        for dy, dz in ((0, 0), (0.026, 0), (-0.026, 0), (0, 0.014), (0, -0.014)):
            h = tree.ray_cast(Vector((sgn * 1.0, target[1] + dy, target[2] + dz)), Vector((-sgn, 0, 0)))
            hits.append((np.array(h[0][:]), np.array(h[1][:])))
        n1 = sum(h[1] for h in hits)
        n1 = n1 * math.copysign(1.0, n1[0] * sgn)
        n1 = n1 / np.linalg.norm(n1) + np.array([0.0, 0.26, 0.06])
        n1 /= np.linalg.norm(n1)
        rot = np.array(Vector(n0).rotation_difference(Vector(n1)).to_matrix())
        rim = min(float((shape.co[v] - c0) @ n0) for v in scl) * k  # back edge of the white
        c1 = hits[0][0] + n1 * (-rim - 0.009)
        for v in ids:
            shape.co[v] = c1 + rot @ ((shape.co[v] - c0) * k)
        idset = set(ids)
        for i, f in enumerate(shape.faces):
            if f[0] in idset and shape.nrm[i][0] is not None:
                shape.nrm[i] = [rot @ n for n in shape.nrm[i]]
        moved[s] = (c0, rot, k, c1)
    where = {}
    for b in arm.data.bones:
        h, t = np.array(b.head_local[:]), np.array(b.tail_local[:])
        if b.name.startswith(("Eye_", "EyelidUpper_", "EyelidLower_")):
            c0, rot, k, c1 = moved[b.name[-1]]
            where[b.name] = (c1 + rot @ ((h - c0) * k), rot @ (t - h), rot @ np.array(b.matrix_local.col[2][:3]))
        elif b.name in ("Ear_L", "Ear_R"):
            sgn = 1.0 if b.name[-1] == "R" else -1.0
            q = head.p(*ear["base"]) * (sgn, 1, 1)
            where[b.name] = (q, t - h, np.array(b.matrix_local.col[2][:3]))
        elif b.name == "Jaw":
            where[b.name] = (head.p(366.0, 318.0), t - h, np.array(b.matrix_local.col[2][:3]))
        elif b.name == "Head":
            where[b.name] = (head.p(371.0, 294.0), t - h, np.array(b.matrix_local.col[2][:3]))
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (h, d, z) in where.items():
        e = arm.data.edit_bones[name]
        for c in e.children:
            c.use_connect = False
        e.use_connect = False
        e.head, e.tail = Vector(h), Vector(h + d)
        e.align_roll(Vector(z))
    bpy.ops.object.mode_set(mode="OBJECT")


# --------------------------------------------------------------------------------------------------
# Antlers, horn, eyes and pattern coordinates
# --------------------------------------------------------------------------------------------------

ANTLER = (  # beam and tines of the right antler: sheet pixels (side view) with the distance from the middle, then the radius
    (((358, 283, 17), (359, 272, 20.5), (365, 262.5, 25), (377, 255.5, 33), (391, 248.5, 41), (404, 238, 47), (411.5, 225, 48.5), (412.5, 212, 45), (408.5, 201, 41)),
     (6.2, 5.2, 4.7, 4.3, 3.9, 3.5, 2.8, 1.9, 0.0), 6),
    (((361, 266, 23.5), (357.5, 256, 22.5), (357, 247, 22), (360.5, 237, 24)), (3.6, 2.9, 2.1, 0.0), 5),
    (((389, 249.5, 40), (389, 239, 39), (387, 229, 36), (389.5, 218, 33)), (3.4, 2.8, 2.0, 0.0), 5),
)


def new_antlers(shape, head):
    """Slender antlers that sweep back, with two tines each. They replace the old antlers and nose strokes."""
    horn = shape.index("mat_mount_accents")
    shape.drop([i for i in shape.of("mat_mount_accents") if min(shape.co[v][2] for v in shape.faces[i]) > 0.5])
    k = PX * head.s
    for sgn in (1, -1):
        lf = Loft()
        for points, radii, sides in ANTLER:
            foot = head.p(358, 283, 17)
            lf.tube([foot + k * np.array([w - 17, 358 - x, 283 - y]) for x, y, w in points], [r * k for r in radii], sides)
        at = len(shape.co)
        shape.co += [q * (sgn, 1, 1) for q in lf.co]
        shape.w += [{"Head": 1.0}] * len(lf.co)
        shape.add([f if sgn > 0 else f[::-1] for f in lf.faces], horn, at)
        for i in range(len(shape.faces) - len(lf.faces), len(shape.faces)):
            shape.uv[i] = [(0.55, 0.5)] * 3


def move_horn(shape, head):
    """Set the unicorn's horn on the new forehead."""
    ids = {v for i in shape.of("mat_mount_accents") for v in shape.faces[i] if shape.co[v][2] > 0.5}
    q = np.array([shape.co[v] for v in ids])
    foot = q[q[:, 2] < q[:, 2].min() + 0.05].mean(0)
    to = head.p(345.5, 274.0) - foot
    for v in ids:
        shape.co[v] = shape.co[v] + to


def thin_eyes(shape):
    """Drop the back of the eyeballs, which nobody can see."""
    out = []
    for s in (1.0, -1.0):
        iris = np.array([shape.co[v] for i in shape.of("mat_mount_eye_iris") for v in shape.faces[i] if shape.co[v][0] * s > 0])
        c = iris.mean(0)
        n = np.linalg.svd(iris - c)[2][2]
        n = n * math.copysign(1.0, n[0] * s)
        for i in shape.of("mat_mount_eye_sclera"):
            q = [shape.co[v] for v in shape.faces[i]]
            if q[0][0] * s > 0 and max(float((x - c) @ n) for x in q) < -0.012:
                out.append(i)
    shape.drop(out)


def pattern_uv(shape):
    """Second UV set from the rest position, the same formula as `bake_mount_bind_uv2`."""
    used = np.array([shape.co[v] for v in sorted({v for f in shape.faces for v in f})])
    lo, hi = used.min(0), used.max(0)
    dy, dz, dx = max(0.5, hi[1] - lo[1]), max(0.5, hi[2] - lo[2]), max(0.18, float(np.abs(used[:, 0]).max()))
    for i, f in enumerate(shape.faces):
        q = [shape.co[v] for v in f]
        shape.uv2[i] = [(float(np.clip((p[1] - lo[1]) / dy, 0.02, 0.98)), float(np.clip((p[2] - lo[2]) / dz * 0.88 + 0.10 * (1.0 - min(1.0, abs(p[0]) / dx)), 0.02, 0.98))) for p in q]
