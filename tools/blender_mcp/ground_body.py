"""Bodies of the ground mounts pony, horse, unicorn and kirin.

The skin comes from the shared template in `ground_template.py`; the horn of the unicorn is kept from the old model. Joints
and weights come from `ground_rig.py`, texture coordinates from `ground_coat.py`. Used by `build_ground_mounts.py`.
Coordinates are Blender's: +Y forward, +Z up, right side +X.
"""
import math
import os

import bpy
import numpy as np
from mathutils import Matrix, Vector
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
            for k, x in ground_rig.strongest(self.w[v], groups):
                groups[k].add([new[v]], x, "REPLACE")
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
    for pair in shape.twins:  # no drawn outline around eyeballs and nostrils
        for i in pair:
            shape.alpha[i] = [0.0 if shape.part[v] in ("lid", "fold", "pit", "nostril") else 0.85 for v in shape.faces[i]]
    feet = {}
    for (side, lf), (_, pf) in zip(t.hooves, paper.hooves):
        r, l, pairs = halves(lf.co, pf.faces, horn)
        top, crown = max(q[2] for q in lf.co), lf.co[:12]
        turn = {}  # place around the wall, from the toe over the outer side; both rings have twelve points
        for ids in (r, l):
            turn |= {ids[v]: v % 12 for v in range(24)}
        for i in (i for pair in pairs for i in pair):
            f = shape.faces[i]
            a = [turn[v] for v in f]
            a = [x + 12 if max(a) - x > 6 else x for x in a]  # the last faces end where the first begin
            (u0, u1), (v0, v1) = ground_coat.HOOF, ground_coat.WALL
            shape.uv[i] = [(u0 + (u1 - u0) * x / 12, v0 + (v1 - v0) * float(np.clip(shape.co[v][2] / crown[x % 12][2], 0.0, 1.0))) for x, v in zip(a, f)]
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
    uv, zones = ground_coat.layout(paper)
    ground_coat.skin_uv(shape, uv)  # before any face is dropped: `twins` counts faces
    if mount_id == "mount_kirin":
        new_antlers(shape, t)
    if mount_id == "mount_unicorn":
        new_horn(shape, t)
    new_eyes(shape, arm, t)
    rig = ground_rig.Rig(arm, t)
    rig.place_bones(arm)
    skin = sorted(shape.part)
    for v, w in zip(skin, rig.skin([shape.co[v] for v in skin])):
        q, part, s = shape.co[v], shape.part[v], "R" if shape.co[v][0] > 0 else "L"
        if part == "fold":
            continue  # moves with the lid, see `new_eyes`
        if part == "chin":
            far = np.linalg.norm(q * (1 if s == "R" else -1, 1, 1) - t.head.corner()) / (PX * t.head.s)
            x = float(np.clip((far - 4.0) / 9.0, 0.0, 1.0))
            w = {"Jaw": 0.35 + 0.65 * x, "Head": 0.65 - 0.65 * x}
        elif part in ("ear_R", "ear_L"):
            w = {"Ear_" + s: 1.0}
        elif part in ("lid", "pit"):
            w = {"Head": 1.0}
        elif part in ("leg_f", "leg_r") and q[2] < (1.02 * feet["front" if part == "leg_f" else "rear"]):
            w = {("Front" if part == "leg_f" else "Rear") + "Foot_" + s: 1.0}
        shape.w[v] = w
    pattern_uv(shape)
    if masks:
        ground_coat.paint(mount_id, t, paper, uv, zones, os.path.join(masks, f"{mount_id}_body_mask.png"), os.path.join(masks, f"{mount_id}_ilm_rgba.png"))
        ground_coat.paint_accents(os.path.join(masks, f"{mount_id}_accent_detail.png"), mount_id)
    shape.smooth("mat_mount_body")
    shape.smooth("mat_mount_accents")
    calm_jaw(shape, t)
    out = t.head.gaze()[0]
    for f, normals in zip(shape.faces, shape.nrm):  # the lid is lit as when it is closed
        parts = [shape.part.get(v) for v in f]
        if "fold" in parts and "pit" not in parts:
            normals[:] = [out * (np.sign(shape.co[v][0]), 1, 1) if p == "fold" else n for v, p, n in zip(f, parts, normals)]
    shape.write(obj, arm)
    head = t.head
    places = {"ReinBit_R": head.p(338.5, 343.0, 19.5), "ReinBit_L": head.p(338.5, 343.0, 19.5) * (-1, 1, 1), "ChamfronSocket": head.p(334.0, 283.0)}
    places["SaddleAnchor"] = t.joint(gt.SOCKETS["SaddleAnchor"])
    for name in ("Stirrup_L", "Stirrup_R", "PassengerSnatchAnchor"):
        places[name] = places["SaddleAnchor"] + sockets[name] - sockets["SaddleAnchor"]
    for name, q in places.items():
        place_socket(name, q)
    return t, rig, shape


def calm_jaw(shape, t):
    """The cheek ends in the skin of the neck. Its last visible faces are lit as they lie, without the hidden ones behind
    them, or the rim light covers them as a broad pale strip."""
    ids, own = shape.of("mat_mount_body"), {}
    for i in ids:
        a, b, c = (shape.co[v] for v in shape.faces[i][:3])
        n = np.cross(b - a, c - a)
        n = n / max(1e-12, np.linalg.norm(n))
        for v in shape.faces[i]:
            if shape.part.get(v) == "head" and n[0] * np.sign(shape.co[v][0]) > 0.5:
                own.setdefault(v, []).append(n)
    for i in ids:
        for k, v in enumerate(shape.faces[i]):
            sx, sy = np.asarray(t.pixel(shape.co[v])).reshape(-1)[:2]
            if v in own and shape.nrm[i][k][1] < -0.5 and sx > 370.0 and 270.0 < sy < 345.0:
                n = np.mean(own[v], axis=0)
                shape.nrm[i][k] = n / np.linalg.norm(n)


def place_socket(name, q):
    """Put a socket at q. It stays level however its bone lies, since the rider sits upright on the saddle's axes."""
    o = next(o for o in bpy.data.objects if o.type == "EMPTY" and o.name.startswith(name))
    o.matrix_world = Matrix.Translation(Vector(q))


def new_eyes(shape, arm, t):
    """Eyes that sit in the sockets of the template, and every bone of the head at its new place.

    The blink turns the bone EyelidUpper by 30 degrees. It lies so far behind and below the lid that the lid comes down
    to the lower one and passes in front of the eyeball. The dark lid line and a fold of skin above it hang on it."""
    head, ear, look = t.head, t.spec["ear"], t.head.look
    k, n = PX * head.s, len(look["rim"])
    white, iris, dark = (shape.index("mat_mount_" + m) for m in ("eye_sclera", "eye_iris", "eyelash"))
    shape.drop(shape.of("mat_mount_eye_sclera") + shape.of("mat_mount_eye_iris") + shape.of("mat_mount_eyelash"))
    out, up, back = head.gaze()
    low = sorted(look["lid"][6:] + look["lid"][:1])
    way = [np.interp(x, *zip(*low)) + 0.5 - y for x, y in look["lid"][1:6]]  # pixels to the lower lid, for the points 1 to 5 of the upper one
    far, rise, fall = max(way), math.radians(27.0), math.radians(3.0)
    x, y = look["lid"][1 + way.index(far)]
    pivot = head.eye_at(x, y, -0.55) - (out * math.cos(rise) + up * math.sin(rise)) * far * k / (math.sin(rise) + math.sin(fall))

    def turned(q):
        """Place of a point after the whole blink."""
        d, c, s = q - pivot, math.cos(rise + fall), math.sin(rise + fall)
        y, z = float(d @ out), float(d @ up)
        return pivot + back * float(d @ back) + out * (y * c + z * s) + up * (z * c - y * s)

    share = [1.0 if g == far else min(1.0, g * k / max(1e-6, float((q - turned(q)) @ up))) for g, q in zip(way, (head.eye_at(x, y, -0.55) for x, y in look["lid"][1:6]))]

    for s, sgn in (("R", 1.0), ("L", -1.0)):

        def points(rows):
            at = len(shape.co)
            for q, w in rows:
                shape.co.append(q * (sgn, 1, 1))
                shape.w.append(w)
            return list(range(at, at + len(rows)))

        def add(faces, mat, uv=None, view=None):
            """Faces turned so that they can be seen from outside, or away from the point `view`."""
            def seen(f):
                a, b, c = (shape.co[v] for v in f)
                way = out * (sgn, 1, 1) if view is None else a + b + c - 3 * view
                return float(np.cross(b - a, c - a) @ way)

            total = sum(seen(f) for f in faces)
            faces = [f if (total if view is None else seen(f)) > 0 else f[::-1] for f in faces]
            at = len(shape.faces)
            shape.add(faces, mat, 0)
            for i in range(at, len(shape.faces)):
                shape.alpha[i] = [0.0] * 3
                if uv:
                    shape.uv[i] = [uv[v] for v in shape.faces[i]]

        def band(a, b, ring=True):
            out_ = []
            for i in range(len(a) if ring else len(a) - 1):
                j = (i + 1) % len(a)
                out_ += [(a[i], b[i], b[j]), (a[i], b[j], a[j])]
            return out_

        fixed, upper, lower, ball = {"Head": 1.0}, "EyelidUpper_" + s, "EyelidLower_" + s, {"Eye_" + s: 1.0}
        hung = [{upper: a, "Head": 1.0 - a} if a < 1 else {upper: 1.0} for a in share]
        lid_w = [fixed] + hung + [fixed] + [{lower: 1.0}] * (n - 7)
        folds = np.array([head.eye_at(x, y, 0.25) for x, y in look["rim"][1:6]]) * (sgn, 1, 1)
        for v in (v for v, part in shape.part.items() if part == "fold" and shape.co[v][0] * sgn > 0):
            shape.w[v] = hung[int(np.argmin(np.linalg.norm(folds - shape.co[v], axis=1)))]
        rim = points([(head.eye_at(x, y, 0.55), w) for (x, y), w in zip(look["rim"], [fixed] + hung + [fixed] * (n - 6))])
        lid = points([(head.eye_at(x, y, -0.55), w) for (x, y), w in zip(look["lid"], lid_w)])
        add(band(rim, lid), dark)
        # eyeball: one shallow dome with iris and white in one material
        rings, uv = [], {}
        for scale, lift in ((1.10, -1.15), (0.58, 0.15), (0.0, 0.55)):
            offs = [(x * scale, y * scale) for x, y in look["lid"]][: n if scale else 1]
            ids = points([(head.eye_at(x, y, lift), ball) for x, y in offs])
            for v, (x, y) in zip(ids, offs):
                p, q = x / look["iris"][0] * 0.18, y / look["iris"][1] * 0.324  # the game draws the iris this wide and high
                uv[v] = (0.25 + p, 0.5 - q) if sgn > 0 else (0.75 - p, 0.5 - q)
            rings.append(ids)
        add(band(rings[0], rings[1]) + [(rings[1][i], rings[2][0], rings[1][(i + 1) % n]) for i in range(n)], iris, uv)
        # light edge of the lower lid
        low = [i % n for i in range(7, n + 1)]
        edge = points([(head.eye_at(look["lid"][i][0] * 0.88, look["lid"][i][1] * 0.86, -0.50), {lower: 1.0}) for i in low[:-1]])
        add(band([lid[i] for i in low[:-1]], edge, ring=False), white)
        # lashes: thin spikes at the outer corner
        for (x0, y0), (x1, y1) in look["lashes"]:
            d = np.array([x1 - x0, y1 - y0]) / math.hypot(x1 - x0, y1 - y0)
            hold = float(np.interp(x0, [x for x, _ in look["rim"][1:7]], share + [0.0]))
            w = {upper: hold, "Head": 1.0 - hold}
            foot = points([(head.eye_at(x0 - d[1] * a, y0 + d[0] * a, h), w) for a, h in ((-0.75, 0.45), (0.75, 0.45), (0.0, 1.1))])
            tip = points([(head.eye_at(x1, y1, 1.9), w)])[0]
            add([(foot[0], foot[1], tip), (foot[1], foot[2], tip), (foot[2], foot[0], tip)], dark, view=sum(shape.co[v] for v in foot + [tip]) / 4)
    for m in ("mat_mount_eye_sclera", "mat_mount_eye_iris", "mat_mount_eyelash"):
        shape.smooth(m)
    where = {}
    for b in arm.data.bones:
        h, t = np.array(b.head_local[:]), np.array(b.tail_local[:])
        if b.name.startswith(("Eye_", "EyelidUpper_", "EyelidLower_")):
            m = np.array([1.0 if b.name[-1] == "R" else -1.0, 1.0, 1.0])
            q = pivot if "Upper" in b.name else head.eye_at(0.0, 0.0) - out * 4.0 * k
            where[b.name] = (q * m, out * m * np.linalg.norm(t - h), up * m)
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

ANTLER = (  # beam and tines of one antler: pixels of the kirin's sheet (side view) with the distance from the middle, then the radius
    (((357.0, 301, 11.5), (358.7, 285, 18.2), (362.5, 272, 21.5), (371, 264.5, 27), (391, 254.5, 39.5), (401, 249.5, 43.5), (409, 242.5, 46), (414.8, 232.5, 47), (417.6, 220, 47.2),
      (416.2, 203, 42.4)), (7.6, 5.7, 5.7, 5.2, 4.9, 4.9, 4.5, 3.8, 2.9, 0.0), 6),
    (((363.5, 273, 21), (360.8, 260, 22.6), (361.6, 251, 22.2), (364.6, 244, 21.3), (365.9, 241.8, 21)), (5.4, 4.2, 2.9, 1.5, 0.0), 5),
    (((393.5, 254, 41), (395.3, 242, 37.8), (396, 232, 35.6), (394.8, 224.6, 33.9), (394.3, 222.4, 33.4)), (4.5, 3.8, 2.8, 1.5, 0.0), 5),
)


def new_antlers(shape, t):
    """Antlers that sweep back and up, with two tines each. They replace the old antlers and nose strokes."""
    horn = shape.index("mat_mount_accents")
    shape.drop([i for i in shape.of("mat_mount_accents") if min(shape.co[v][2] for v in shape.faces[i]) > 0.5])
    (u0, u1), beam = ground_coat.HORN, np.array([q for q in ANTLER[0][0]], float)
    ends = [t.at(*q) for q in ANTLER[0][0][:3]]
    t.roots = [(ends[0], ends[1], 7.6 * t.k, 5.7 * t.k), (ends[1], ends[2], 5.7 * t.k, 5.7 * t.k)]
    along = np.r_[0.0, np.cumsum(np.linalg.norm(np.diff(beam, axis=0), axis=1))]
    for sgn in (1, -1):
        lf, place = Loft(), []  # place of every point in the picture: around, along; a tine goes on where it leaves the beam
        for points, radii, sides in ANTLER:
            lf.tube([t.at(*q) for q in points], [r * t.k for r in radii], sides)
            q = np.array(points, float)
            start = along[np.linalg.norm(beam - q[0], axis=1).argmin()] / along[-1] if points is not ANTLER[0][0] else 0.0
            way = np.r_[0.0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]
            rows = start + (1.0 - start) * way / way[-1]
            place += [(k / sides, r) for r in rows[:-1] for k in range(sides)] + [(None, 1.0)]
        at = len(shape.co)
        shape.co += [q * (sgn, 1, 1) for q in lf.co]
        shape.w += [{"Head": 1.0}] * len(lf.co)
        shape.add([f if sgn > 0 else f[::-1] for f in lf.faces], horn, at)
        for i, f in enumerate(shape.faces[len(shape.faces) - len(lf.faces):], len(shape.faces) - len(lf.faces)):
            a = [place[v - at] for v in f]
            seen = [x for x, _ in a if x is not None]
            seam = max(seen) - min(seen) > 0.5
            a = [(np.mean([x + 1.0 if seam and x < 0.5 else x for x in seen]) if x is None else x + 1.0 if seam and x < 0.5 else x, y) for x, y in a]
            shape.uv[i] = [(u0 + (u1 - u0) * x, 0.02 + 0.96 * y) for x, y in a]


def new_horn(shape, t):
    """Smooth horn with a round foot in the forehead, in place of the old one. Its thread is painted, see `ground_coat.paint_accents`."""
    horn, sides = shape.index("mat_mount_accents"), 12
    shape.drop([i for i in shape.of("mat_mount_accents") if min(shape.co[v][2] for v in shape.faces[i]) > 0.5])
    tip, foot = t.at(279.0, 226.0), t.at(333.5, 287.5)
    t.roots = [(foot, 0.9 * foot + 0.1 * tip, 7.5 * t.k, 6.9 * t.k)]
    x, z = np.array([1.0, 0.0, 0.0]), (tip - foot) / np.linalg.norm(tip - foot)
    y = np.cross(z, x)
    lf, rows = Loft(), []
    for s, r in ((-0.045, 0.55), (-0.02, 0.86), *((s, (1.0 - s) ** 0.82) for s in (0.02, 0.12, 0.26, 0.41, 0.56, 0.71, 0.84, 0.94))):
        turn = [2.0 * math.pi * i / sides for i in range(sides)]
        rows.append((s, lf.put([foot + (tip - foot) * s + 7.5 * r * t.k * (math.cos(a) * x + math.sin(a) * y) for a in turn])))
    end = lf.put([tip])[0]
    lf.cap(rows[0][1], turn=True)
    at = len(shape.co)
    shape.co += lf.co
    shape.w += [{"Head": 1.0}] * len(lf.co)
    corner = lambda i, s: (ground_coat.HORN[0] + (ground_coat.HORN[1] - ground_coat.HORN[0]) * i / sides, 0.02 + 0.96 * max(0.0, s))
    for (s0, a), (s1, b) in zip(rows, rows[1:]):
        for i in range(sides):
            j = (i + 1) % sides
            shape.add([(a[i], a[j], b[j]), (a[i], b[j], b[i])], horn, at)
            shape.uv[-2:] = [[corner(i, s0), corner(i + 1, s0), corner(i + 1, s1)], [corner(i, s0), corner(i + 1, s1), corner(i, s1)]]
    shape.add(lf.faces, horn, at)
    shape.uv[-len(lf.faces):] = [[corner(0, 0.0)] * 3 for _ in lf.faces]
    s0, a = rows[-1]
    for i in range(sides):
        shape.add([(a[i], a[(i + 1) % sides], end)], horn, at)
        shape.uv[-1] = [corner(i, s0), corner(i + 1, s0), corner(i + 0.5, 1.0)]


def pattern_uv(shape):
    """Second UV set from the rest position, the same formula as `bake_mount_bind_uv2`."""
    used = np.array([shape.co[v] for v in sorted({v for f in shape.faces for v in f})])
    lo, hi = used.min(0), used.max(0)
    dy, dz, dx = max(0.5, hi[1] - lo[1]), max(0.5, hi[2] - lo[2]), max(0.18, float(np.abs(used[:, 0]).max()))
    for i, f in enumerate(shape.faces):
        q = [shape.co[v] for v in f]
        shape.uv2[i] = [(float(np.clip((p[1] - lo[1]) / dy, 0.02, 0.98)), float(np.clip((p[2] - lo[2]) / dz * 0.88 + 0.10 * (1.0 - min(1.0, abs(p[0]) / dx)), 0.02, 0.98))) for p in q]
