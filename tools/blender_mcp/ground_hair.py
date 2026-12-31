"""Sculpted anime hair for the ground mounts: mane, forelock, tail, chest ruff and fetlock tufts.

Every lock is one closed, tapered mesh that follows a centre line on the resting body. The locks get
a hand-drawn strand texture, soft volume normals, outline thickness and spring-chain weights that
`mount_fur_physics_modifier_3d.gd` drives in the game. Used by `build_ground_mounts.py`.

Coordinates are Blender's: +Y forward, +Z up, the mount's right side is +X.
"""
import copy
import math
import os

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import clean_and_decimate as cad

# Cells of the strand picture, 8 columns by 2 rows: broad upper locks, long locks in their shade, outer and inner locks of
# the tail, a rolled-up curl (kirin only) and a plain one for undersides and the inner cap
OVER, UNDER, TAIL, DEEP, SCROLL, PLAIN = (0, 1, 2, 3, 4), (5, 6, 7), (8, 9, 10), (11, 12, 13), 14, 15


def cell_uv(cell, u, v, cols=8):
    """Texture position of (u across, v from root to tip) inside a cell, V counted from the top."""
    col, row = cell % cols, cell // cols
    pad = 0.02
    return ((col + pad + (1.0 - 2.0 * pad) * u) / cols, (row + 0.004 + 0.992 * v) / 2.0)


def smoothstep(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def unit(v):
    v = np.asarray(v, float)
    return v / max(1e-9, float(np.linalg.norm(v)))


def curve(points, ts):
    """Centripetal Catmull-Rom through `points`, sampled at arc-length fractions `ts`."""
    p = np.asarray(points, float)
    p = np.vstack([2.0 * p[0] - p[1], p, 2.0 * p[-1] - p[-2]])
    dense = []
    for i in range(1, len(p) - 2):
        p0, p1, p2, p3 = p[i - 1 : i + 3]
        k0 = 0.0
        k1 = k0 + max(1e-6, np.linalg.norm(p1 - p0)) ** 0.5
        k2 = k1 + max(1e-6, np.linalg.norm(p2 - p1)) ** 0.5
        k3 = k2 + max(1e-6, np.linalg.norm(p3 - p2)) ** 0.5
        k = np.linspace(k1, k2, 25)[:, None]
        a1 = (k1 - k) / (k1 - k0) * p0 + (k - k0) / (k1 - k0) * p1
        a2 = (k2 - k) / (k2 - k1) * p1 + (k - k1) / (k2 - k1) * p2
        a3 = (k3 - k) / (k3 - k2) * p2 + (k - k2) / (k3 - k2) * p3
        b1 = (k2 - k) / (k2 - k0) * a1 + (k - k0) / (k2 - k0) * a2
        b2 = (k3 - k) / (k3 - k1) * a2 + (k - k1) / (k3 - k1) * a3
        seg = (k2 - k) / (k2 - k1) * b1 + (k - k1) / (k2 - k1) * b2
        dense.append(seg if i == 1 else seg[1:])
    d = np.vstack(dense)
    s = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(d, axis=0), axis=1))])
    want = np.clip(np.asarray(ts, float), 0.0, 1.0) * s[-1]
    return np.stack([np.interp(want, s, d[:, c]) for c in range(3)], axis=1)


def rows_along(points, count, bends=0.55, edges=None):
    """`count` arc-length fractions of a line from root to tip. The share `bends` of them goes where the line turns, or
    where its two `edges` turn: callable(points of the line, fractions) -> two lines beside it."""
    t = np.linspace(0.0, 1.0, 161)
    c = curve(points, t)
    turn = np.zeros(161)
    for line in (c,) if edges is None else edges(c, t):
        d = np.diff(line, axis=0)
        d /= np.linalg.norm(d, axis=1, keepdims=True) + 1e-12
        turn[1:-1] += np.arccos(np.clip((d[1:] * d[:-1]).sum(1), -1.0, 1.0))
    turn = np.convolve(turn, np.ones(9) / 9.0, mode="same")
    cum = np.concatenate([[0.0], np.cumsum(0.5 * (turn[1:] + turn[:-1]))])
    even = t if edges is None else 0.6 * t + 0.4 * t**4  # some more toward the pointed tip
    mix = (1.0 - bends) * even[:-1] + bends * np.interp(t[:-1], np.linspace(0, 1, len(cum)), cum) / max(1e-6, cum[-1])
    mix = np.append(mix, 1.0)
    return np.interp(np.linspace(0.0, 1.0, count), mix, t)


class RestSurface:
    """Ray and distance queries on the resting body, without ears, hooves, horn and antlers."""

    def __init__(self, body_obj, arm):
        me = body_obj.data
        names = {g.index: g.name for g in body_obj.vertex_groups}
        self.co = np.array([v.co[:] for v in me.vertices])
        ear = np.array([sum(g.weight for g in v.groups if names.get(g.group, "").startswith("Ear_")) > 0.25 for v in me.vertices])
        skin, accents, everything = [], [], []
        for p in me.polygons:
            mat = me.materials[p.material_index].name if me.materials[p.material_index] else ""
            vs = list(p.vertices)
            for k in range(1, len(vs) - 1):
                t = (vs[0], vs[k], vs[k + 1])
                everything.append(t)
                if mat.startswith("mat_mount_body"):
                    if not any(ear[i] for i in t):
                        skin.append(t)
                elif mat.startswith("mat_mount_accents") and min(self.co[i][2] for i in t) > 0.5:
                    accents.append(t)
        verts = [Vector(c) for c in self.co]
        self.skin = BVHTree.FromPolygons(verts, skin)
        more, caps = self._caps(skin)
        self.smooth_skin = BVHTree.FromPolygons(verts + more, [t for t in skin if not self._covered(verts, t)] + caps)
        self.whole = BVHTree.FromPolygons(verts, [t for t in everything if t not in set(accents)])
        self.everything = BVHTree.FromPolygons(verts, everything)
        self.accents = BVHTree.FromPolygons(verts, accents) if accents else None
        self.bone = {b.name: np.array(b.head_local[:]) for b in arm.data.bones}
        self.tail = {b.name: np.array(b.tail_local[:]) for b in arm.data.bones}

    def _covered(self, verts, t):
        """True for a triangle that faces other skin close by, as under the rear edge of the jaw."""
        a, b, c = (verts[i] for i in t)
        n = (b - a).cross(c - a)
        return n.length > 1e-12 and self.skin.ray_cast((a + b + c) / 3 + n.normalized() * 1e-4, n, 0.03)[0] is not None

    def _caps(self, skin):
        """Lids for the holes that the ears leave in the skin, or the inside could not be told from the outside there."""
        key = [tuple(k) for k in np.round(self.co / 1e-4).astype(int)]
        edges = {}
        for t in skin:
            for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
                edges.setdefault(frozenset((key[a], key[b])), []).append((a, b))
        rim = [e[0] for e in edges.values() if len(e) == 1]
        group = {}

        def root(k):
            while group.setdefault(k, k) != k:
                k = group[k]
            return k

        for a, b in rim:
            group[root(key[a])] = root(key[b])
        loops = {}
        for a, b in rim:
            loops.setdefault(root(key[a]), []).append((a, b))
        more, caps = [], []
        for loop in loops.values():
            caps += [(b, a, len(self.co) + len(more)) for a, b in loop]
            more.append(Vector(np.mean([self.co[a] for a, _ in loop], axis=0)))
        return more, caps

    def _ray(self, origin, direction, tree=None):
        hit = (tree or self.skin).ray_cast(Vector(origin), Vector(direction))
        return None if hit[0] is None else np.array(hit[0][:])

    def top(self, y, x=0.0):
        """Height of the back or the crest of the neck above the point (x, y)."""
        h = self._ray((x, y, 4.0), (0, 0, -1), self.whole)
        return None if h is None else float(h[2])

    def side(self, y, z, sgn):
        """Distance of the flank from the middle plane at the side-view point (y, z); 0 outside the outline."""
        h = self._ray((sgn * 2.0, y, z), (-sgn, 0, 0))
        return 0.0 if h is None else max(0.0, float(h[0]) * sgn)

    def front(self, x, z):
        h = self._ray((x, 4.0, z), (0, -1, 0))
        return None if h is None else float(h[1])

    def depth(self, p, tree=None):
        """Signed distance to the skin, negative inside."""
        p, tree = Vector(p), tree or self.whole
        co, nrm, _, d = tree.find_nearest(p)
        if d < 1e-6:
            return 0.0
        for _, other, _, e in tree.find_nearest_range(p, d + 1e-5):  # on an edge the faces on both sides decide together
            nrm = nrm + other
        return math.copysign(d, (p - co).dot(nrm))

    def earless(self):
        """The same surface for locks on neck and forehead: the skin that can be seen, without the ears."""
        bare = copy.copy(self)
        bare.whole = bare.skin = self.smooth_skin
        return bare

    def accent_gap(self, p):
        return 9.0 if self.accents is None else float(self.accents.find_nearest(Vector(p))[3])


class HairMesh:
    """Collects locks and turns them into one skinned Blender mesh. `cols` is the number of columns of its picture; the
    last cell of the picture is plain."""

    def __init__(self, cols=8):
        self.cols, self.plain = cols, 2 * cols - 1
        self.verts, self.faces, self.uvs = [], [], []  # uvs: (corners, share of the volume normal, underside?)
        self.proxy, self.alpha, self.weights = [], [], []
        self.locks = 0

    def uv(self, cell, u, v):
        return cell_uv(cell, u, v, self.cols)

    def tris(self):
        return sum(len(f) - 2 for f in self.faces)

    def lock(self, points, width, height, normal, weight, *, rings=9, sides=3, stamp=0, root=0.55, belly=0.5,
             power=1.7, blunt=1.0, cup=0.0, dome=None, twist=0.0, tile=0.0, flip=False, place=None, bury=1, v0=0.02, v1=0.98, soft=0.55, ts=None, surf=None, gap=0.006, free=0.12, bends=0.0):
        """Add one closed lock with a flat underside.

        points  centre line from root to tip          width, height  half width and ridge height in metres
        normal  callable(p) -> outward direction      weight         callable(t, p) -> {bone: weight}
        root    width at the root as a share          belly          where the taper to the tip starts (0..1)
        power   how late the taper sets in            blunt          0.5 for a round end instead of a pointed one
        cup     how far the edges hug the body        dome           the same near the root, for a round crest
        twist   turn of the lock along its length (radians)
        tile    slope across the lock that lifts one edge over the neighbour, as with roof tiles; ends toward the tip
        flip    mirrored picture                      place          callable(p) -> 0..1, where along the picture a ring lies
        sides   3 for a flat lock with one ridge, 6 for a round one
        bury    rings that stay hidden and unoutlined soft           share of the volume normal in the shading
        surf    keeps the lock `gap` metres off this surface beyond the share `free` of its length
        bends   share of the rings that goes where the line turns; `ts` places all of them by hand
        """
        def profile(t):
            return (root + (1.0 - root) * smoothstep(0.0, 0.32, t)) * (1.0 - np.clip((t - belly) / (1.0 - belly), 0, 1) ** power) ** blunt

        def edges(line, t):
            tan = np.gradient(line, axis=0)
            aside = np.cross(tan, [normal(q) for q in line])
            aside *= (width * profile(t) / (np.linalg.norm(aside, axis=1) + 1e-12))[:, None]
            return line + aside, line - aside

        ts = np.asarray(ts, float) if ts is not None else rows_along(points, rings, bends, edges)
        c, prof = curve(points, ts), profile(ts)
        sec = {3: [(-1.0, 0.0), (0.0, 1.0), (1.0, 0.0)],
               6: [(-1.0, 0.0), (-0.5, 0.86), (0.5, 0.86), (1.0, 0.0), (0.5, -0.86), (-0.5, -0.86)]}[sides]
        m, n = len(sec), len(ts)
        top = 4 if sides == 6 else m  # points on the drawn side

        def frames(c):
            """Outward, sideways and skin direction of every ring. Where the line runs along the outward direction, as in
            hooked tips and at the roots, that one says nothing: the ring then takes its turn over from its neighbour."""
            tan = [unit(q) for q in np.gradient(c, ts, axis=0, edge_order=2)]
            want = [q - T * float(q @ T) for q, T in ((unit(normal(p)), T) for p, T in zip(c, tan))]
            sure = [float(np.linalg.norm(q)) for q in want]
            first = max((i for i in range(1, n - 1) if 0.15 < ts[i] < 0.75), key=lambda i: round(sure[i], 1), default=1)
            out = [None] * n
            for way in (range(first, n), range(first - 1, -1, -1)):
                prev = unit(want[first])
                for i in way:
                    q, T = unit(want[i]), tan[i]
                    prev = unit(prev - T * float(prev @ T))
                    share = float(smoothstep(0.35, 0.90, sure[i]) * smoothstep(-0.2, 0.4, q @ prev))
                    prev = N = unit(prev * (1.0 - share) + q * share)
                    B, turn = np.cross(T, N), twist * (ts[i] - 0.25)
                    out[i] = (N * math.cos(turn) + B * math.sin(turn), B * math.cos(turn) - N * math.sin(turn), q if sure[i] > 0.2 else N)
            return out

        def ring(c, fr, i):
            w, h = width * prof[i], height * (0.35 + 0.65 * prof[i])
            N, B, _ = fr[i]
            k = cup if dome is None else dome + (cup - dome) * float(smoothstep(0.10, 0.45, ts[i]))
            lean = tile * float(1.0 - smoothstep(0.55, 0.95, ts[i]))
            return [c[i] + B * (sx * w) + N * (sy * h + lean * sx * w - k * (sx * w) ** 2 / max(1e-6, width)) for sx, sy in sec]

        if surf is not None:
            for turn in range(7):
                fr = frames(c)
                rows = [ring(c, fr, i) for i in range(n)]
                need = np.zeros(n)
                for i in range(n):
                    if ts[i] < free:
                        continue
                    low = [rows[i][0], rows[i][-1], c[i]]
                    need[i] = max(need[i], max(gap - surf.depth(p) for p in low))
                    if i + 1 < n:
                        mid = max(gap - surf.depth(0.5 * (p + q)) for p, q in zip(low, (rows[i + 1][0], rows[i + 1][-1], c[i + 1])))
                        need[i], need[i + 1] = max(need[i], mid), max(need[i + 1], mid)
                if need.max() < 5e-4:
                    break
                push = need.copy()  # lift the neighbours too, or the edge of the lock turns into a zigzag
                for reach, share in ((1, 0.80), (2, 0.45)):
                    push[reach:] = np.maximum(push[reach:], share * need[:-reach])
                    push[:-reach] = np.maximum(push[:-reach], share * need[reach:])
                for i in range(n):
                    if ts[i] >= free:
                        c[i] = c[i] + fr[i][2] * min(0.05, push[i])
                if turn in (1, 3):
                    inner = c[1:-1] + 0.35 * (0.5 * (c[:-2] + c[2:]) - c[1:-1])
                    keep = (ts[1:-1] >= free)[:, None]
                    c[1:-1] = np.where(keep, inner, c[1:-1])
        fr = frames(c)
        base = len(self.verts)
        for i in range(n - 1):
            for p in ring(c, fr, i):
                self.verts.append(p)
                self._attr(p, ts[i], normal, weight, bury, i)
        self.verts.append(c[-1])
        self._attr(c[-1], 1.0, normal, weight, bury, n - 1)
        tip = base + (n - 1) * m
        v = [v0 + (v1 - v0) * float(t if place is None else place(p)) for t, p in zip(ts, c)]
        frac = [0.5 * ((-1.0 if flip else 1.0) * sec[k][0] + 1.0) for k in range(m)]
        new, under = [], []
        for i in range(n - 1):
            for k in range(m):
                k2 = (k + 1) % m
                drawn = k < top - 1
                under.append(not drawn)
                q = stamp if drawn else self.plain
                a0, a1 = self.uv(q, frac[k], v[i]), self.uv(q, frac[k2], v[i])
                r0, r1 = base + i * m + k, base + i * m + k2
                if i < n - 2:
                    new.append(((r0, r1, r1 + m, r0 + m), (a0, a1, self.uv(q, frac[k2], v[i + 1]), self.uv(q, frac[k], v[i + 1]))))
                else:
                    new.append(((r0, r1, tip), (a0, a1, self.uv(q, 0.5, v[-1]))))
        o = self.uv(self.plain, 0.5, 0.0)
        for k in range(1, m - 1):
            new.append(((base, base + k + 1, base + k), (o, o, o)))
            under.append(True)
        self._add_closed(new, soft, under)
        self.locks += 1

    def _attr(self, p, t, normal, weight, bury, ring):
        self.proxy.append(unit(normal(p)))
        self.alpha.append(0.0 if ring < bury else (0.32 if ring == bury else 0.82))
        self.weights.append(weight(float(t), np.asarray(p, float)))

    def _add_closed(self, new, soft, under=None):
        """Append faces of one closed part and make sure that they face outward."""
        vol = 0.0
        for f, _ in new:
            a = np.asarray(self.verts[f[0]])
            for k in range(1, len(f) - 1):
                vol += float(np.dot(a, np.cross(self.verts[f[k]], self.verts[f[k + 1]])))
        for j, (f, uv) in enumerate(new):
            if vol < 0.0:
                f, uv = tuple(reversed(f)), tuple(reversed(uv))
            self.faces.append(f)
            self.uvs.append((uv, soft, bool(under and under[j])))

    def shell(self, rings, normal, weight, *, soft=0.8, alpha=0.0, v0=0.05, v1=0.30):
        """Closed strip under the locks. `rings` is a list of point rows of equal length, each row from side to side."""
        base = len(self.verts)
        n, m = len(rings), len(rings[0])
        for i, row in enumerate(rings):
            for k, p in enumerate(row):
                p = np.asarray(p, float)
                self.verts.append(p)
                self.proxy.append(unit(normal(p)))
                self.alpha.append(alpha)
                self.weights.append(weight(0.0, p))
        new = []
        for i in range(n - 1):
            for k in range(m):
                k2 = (k + 1) % m
                ua, ub = k / m, (k + 1) / m
                va, vb = v0 + (v1 - v0) * i / (n - 1), v0 + (v1 - v0) * (i + 1) / (n - 1)
                new.append(((base + i * m + k, base + i * m + k2, base + (i + 1) * m + k2, base + (i + 1) * m + k),
                            (self.uv(self.plain, ua, va), self.uv(self.plain, ub, va), self.uv(self.plain, ub, vb), self.uv(self.plain, ua, vb))))
        e = base + (n - 1) * m
        for k in range(1, m - 1):
            new.append(((base, base + k + 1, base + k), (self.uv(self.plain, 0.5, v0),) * 3))
            new.append(((e, e + k, e + k + 1), (self.uv(self.plain, 0.5, v1),) * 3))
        self._add_closed(new, soft)

    def to_object(self, name, material, arm):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in self.verts], [], self.faces)
        uv = me.uv_layers.new(name="UVMap")
        soft = np.zeros(len(self.verts))
        for poly, (uvs, s, _) in zip(me.polygons, self.uvs):
            poly.use_smooth = True
            for li, (u, v) in zip(poly.loop_indices, uvs):
                uv.data[li].uv = (u, 1.0 - v)
                soft[me.loops[li].vertex_index] = s
        me.materials.append(material)
        obj = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(obj)
        me.update()
        blended = []
        for v in me.vertices:
            s = soft[v.index]
            blended.append(Vector(unit(np.asarray(v.normal[:]) * (1.0 - s) + self.proxy[v.index] * s)))
        normals = [blended[l.vertex_index] for l in me.loops]
        for poly, (_, _, under) in zip(me.polygons, self.uvs):
            if under:  # an underside with the outer normals would catch the rim light
                for li in poly.loop_indices:
                    normals[li] = Vector(unit(np.asarray(poly.normal[:]) - 0.35 * np.asarray(normals[li][:])))
        me.normals_split_custom_set(normals)
        me.update()
        cad.bake_outline_vertex_colors(obj)
        me.normals_split_custom_set(normals)
        me.update()
        col = me.color_attributes["COLOR"]
        for l in me.loops:
            c = col.data[l.index].color
            col.data[l.index].color = (c[0], c[1], c[2], self.alpha[l.vertex_index])
        groups = {b.name: obj.vertex_groups.new(name=b.name) for b in arm.data.bones if b.name != "Root"}
        for i, w in enumerate(self.weights):
            top = sorted(((k, x) for k, x in w.items() if x > 1e-4), key=lambda kv: -kv[1])[:4]
            s = sum(x for _, x in top)
            for k, x in top:
                groups[k].add([i], x / s, "REPLACE")
        obj.parent = arm
        obj.modifiers.new(name="Armature", type="ARMATURE").object = arm
        return obj


# --------------------------------------------------------------------------------------------------
# Spring chains
# --------------------------------------------------------------------------------------------------

def replace_spring_bones(arm, chains):
    """Remove every ManeDyn*/TailDyn* bone and its keys, then build `chains`.

    chains: list of (prefix, parent bone, [joint positions..., tip position]).
    """
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    for b in [b for b in eb if b.name.startswith(("ManeDyn", "TailDyn"))]:
        eb.remove(b)
    for prefix, parent, pts in chains:
        prev = eb[parent]
        for i in range(len(pts) - 1):
            b = eb.new(f"{prefix}_{i + 1:02d}")
            b.head, b.tail = Vector(pts[i]), Vector(pts[i + 1])
            b.roll = 0.0
            b.use_connect = False
            b.use_deform = True
            b.parent = prev
            prev = b
    bpy.ops.object.mode_set(mode="OBJECT")
    if arm.animation_data:
        for tr in arm.animation_data.nla_tracks:
            for st in tr.strips:
                act = st.action
                for layer in act.layers:
                    for strip in layer.strips:
                        for bag in strip.channelbags:
                            for fc in [f for f in bag.fcurves if '"ManeDyn' in f.data_path or '"TailDyn' in f.data_path]:
                                bag.fcurves.remove(fc)


def chain_weight(static, prefix, joints, *, start=0.10, full=0.92, gain=0.95, reach=1.0):
    """Weight function for a lock that hangs on one spring chain.

    static  callable(p) -> {bone: weight} for the rooted part
    start   share of the lock that stays rooted;  full  place where the chain has taken over
    gain    greatest share of the chain;          reach how far along the chain the tip sits (0..1)
    """
    names = [f"{prefix}_{i + 1:02d}" for i in range(joints)]

    def fn(t, p):
        g = gain * float(smoothstep(start, full, t)) ** 0.75
        out = {k: v * (1.0 - g) for k, v in static(p).items()}
        x = min(1.0, max(0.0, (t - start) / (1.0 - start))) * reach * (joints - 1)
        i = min(joints - 2, int(x)) if joints > 1 else 0
        f = x - i
        out[names[i]] = out.get(names[i], 0.0) + g * (1.0 - f)
        if joints > 1:
            out[names[i + 1]] = out.get(names[i + 1], 0.0) + g * f
        return out

    return fn


def along(nodes):
    """Weights that follow a chain of (position, bone) nodes by projection onto their polyline."""
    pos = [np.asarray(p, float) for p, _ in nodes]
    names = [n for _, n in nodes]

    def fn(p):
        best = None
        for i in range(len(pos) - 1):
            d = pos[i + 1] - pos[i]
            u = float(np.clip((p - pos[i]) @ d / max(1e-9, d @ d), 0.0, 1.0))
            q = float(np.linalg.norm(p - pos[i] - d * u))
            if best is None or q < best[0]:
                best = (q, i, u)
        _, i, u = best
        u = float(smoothstep(0.0, 1.0, u))
        out = {names[i]: 1.0 - u}
        out[names[i + 1]] = out.get(names[i + 1], 0.0) + u
        return out

    return fn


# --------------------------------------------------------------------------------------------------
# Strand texture
# --------------------------------------------------------------------------------------------------

def paint_strands(path, *, tones, light, shade, line, seed, soft=0.6, size=1024, lines=(1, 2, 2, 2), scroll=None):
    """Draw the locks of OVER, UNDER, TAIL, DEEP and SCROLL, and one plain cell.

    The shader reads three things from a pixel. Red is the tone: 0.18 to 0.62 runs from the root colour to the tip colour.
    Green above red is painted light, blue below red is shade and ink. A lock's side u = 1 lies under its neighbour.
    tones   red at the root, on the way and at the tip, for each of the four kinds of locks
    light, shade, line  strength of the painted light, of the soft shade and of the drawn lines, 0..1
    soft    how soft the edges of the light are, 0..1
    lines   number of long lines on each kind                 scroll  (place v, height in v) of the rolled-up curl
    """
    rng = np.random.default_rng(seed)
    w, h = size // 8, size // 2
    img = np.zeros((size, size, 3))
    v = np.repeat((np.arange(h)[:, None] + 0.5) / h, w, axis=1)
    u = np.repeat(np.clip(((np.arange(w)[None, :] + 0.5) / w - 0.02) / 0.96, 0.0, 1.0), h, axis=0)

    def stroke(x, at, top, end, half, soft, blunt=0.75):
        """A brush stroke along the lock: 1 inside, soft at the sides, pointed at both ends."""
        s = np.clip((v - top) / (end - top), 0.0, 1.0)
        wide = half * np.sin(math.pi * s) ** blunt + 1e-5
        return np.where((s > 0.0) & (s < 1.0), 1.0 - smoothstep(wide * (1.0 - soft), wide * (1.0 + 0.6 * soft), np.abs(x - at)), 0.0)

    for cell in range(16):
        kind = next((i for i, cells in enumerate((OVER + (SCROLL,), UNDER, TAIL, DEEP)) if cell in cells), 0)
        first, body, last = tones[kind]
        turn = (0.70, 1.00) if kind == 0 else (0.42, 0.92)  # where the colour changes to that of the tips
        t = np.where(v < 0.4, first + (body - first) * smoothstep(0.0, 0.25, v), body + (last - body) * smoothstep(*turn, v))
        lit, dark = np.zeros_like(t), np.zeros_like(t)
        if cell == PLAIN:
            dark = dark + 0.8 * shade
        else:
            ph = rng.uniform(0, 2 * math.pi)
            bend = 0.045 * np.sin(2 * math.pi * 0.8 * v + ph) + 0.014 * np.sin(2 * math.pi * 1.9 * v + 1.7 * ph)
            x = u - bend
            t = t + 0.5 * (last - body) * (smoothstep(*turn, v + 0.16 * (x - 0.5)) - smoothstep(*turn, v))
            # shade: a clear band on the side that lies under the neighbour, softer toward the tip
            band = 0.55 * smoothstep(0.66, 0.76, x) + 0.45 * smoothstep(0.80, 0.98, x)
            if kind == 0:
                dark = band * (1.0 - smoothstep(0.42, 0.80, v))
            elif kind == 1:
                reach = 0.30 + 0.10 * np.sin(2 * math.pi * (0.9 * x + rng.uniform()))
                dark = np.maximum(1.0 - smoothstep(reach - 0.14, reach + 0.10, v), 0.7 * band * (1.0 - smoothstep(0.55, 0.95, v)))
            elif kind == 2:
                dark = 0.8 * band * (1.0 - smoothstep(0.70, 1.0, v))
            else:
                dark = np.maximum(0.95 - 0.55 * smoothstep(0.35, 0.95, v), band)
            dark = dark * shade
            # light: strokes that lie side by side and grow into one patch
            for at, top, end, much in ([(0.30, 0.13, 0.46, 1.0), (0.62, 0.52, 0.80, 0.35)], [(0.40, 0.44, 0.76, 0.75)], [(0.34, 0.08, 0.36, 1.0), (0.42, 0.48, 0.74, 0.55)], [(0.36, 0.14, 0.34, 0.45), (0.40, 0.56, 0.80, 0.40)])[kind]:
                patch = np.zeros_like(t)
                for off, long in ((-0.13, 0.78), (0.0, 1.0), (0.13, 0.70)):
                    mid = 0.5 * (top + end) + rng.uniform(-0.10, 0.10) * (end - top)
                    half = 0.5 * long * (end - top)
                    one = stroke(x, at + off + rng.uniform(-0.02, 0.02), mid - half, mid + half, rng.uniform(0.070, 0.095) * (1.0 + 0.5 * soft), soft, 0.60)
                    patch = 1.0 - (1.0 - patch) * (1.0 - one)
                lit = np.maximum(lit, much * patch)
            # ink: long lines, and short ones that open the tip
            for i in range(lines[kind]):
                at = 0.22 + 0.60 * (i + 0.5) / lines[kind] + rng.uniform(-0.08, 0.08)
                dark = np.maximum(dark, 0.62 * line * stroke(x, at, rng.uniform(0.03, 0.22), rng.uniform(0.66, 0.90), 0.016, 0.45))
            dark = np.maximum(dark, 0.55 * line * stroke(x, rng.uniform(0.30, 0.70), rng.uniform(0.52, 0.64), 1.04, 0.018, 0.45))
            if cell == SCROLL and scroll:
                v0, high = scroll
                a, b = (u - 0.50) / 0.42, (v - v0) / high
                r, turns = np.sqrt(a * a + b * b), 1.55  # turns of the spiral from the rim to the middle
                near = np.minimum.reduce([np.abs(r - np.clip(1.0 - (np.arctan2(b, a) / (2 * math.pi) + n) / turns, 0.0, 2.0)) for n in (0.0, 1.0)])
                near = np.where(r < 0.16, np.abs(r - 0.16), near)
                inside = 1.0 - smoothstep(0.92, 1.04, r)
                lit = np.maximum(lit * (1.0 - inside), inside * 0.55 * (1.0 - r))
                dark = np.maximum(dark * (1.0 - inside), 0.75 * line * (1.0 - smoothstep(0.035, 0.095, near)) * (1.0 - smoothstep(0.98, 1.10, r)))
            dark = np.maximum(dark, line * (1.0 - smoothstep(0.020, 0.070, np.minimum(u, 1.0 - u))))
        r, c = cell // 8, cell % 8
        t = np.clip(t, 0.12, 0.90)
        img[r * h : (r + 1) * h, c * w : (c + 1) * w] = np.stack([t, t + (1.0 - t) * np.clip(light * lit, 0, 1), t * (1.0 - np.clip(dark, 0, 0.96))], axis=2)
    _save(img, path)


def paint_fur(path, *, seed, size=1024, tone=0.66, line=0.50, shaded=(3, 4, 5, 6)):
    """Draw seven tufts of short fur and a plain cell, 4 columns by 2 rows: inked edges and notches that open toward the tip,
    so that one lock reads as several points of fur. The cells in `shaded` lie under other fur and have a dark root."""
    rng = np.random.default_rng(seed)
    w, h = size // 4, size // 2
    img = np.zeros((size, size))
    v = (np.arange(h)[:, None] + 0.5) / h
    u = np.clip(((np.arange(w)[None, :] + 0.5) / w - 0.02) / 0.96, 0.0, 1.0)
    for cell in range(8):
        t = np.full((h, w), tone)
        if cell == 7:
            t = t - 0.30
        else:
            t = t - (0.34 if cell in shaded else 0.12) * (1.0 - smoothstep(0.10, 0.62 if cell in shaded else 0.34, v + 0.10 * np.cos(9.0 * math.pi * u + cell)))
            t = t - 0.12 * (2.0 * np.abs(u - 0.5)) ** 3 * smoothstep(0.1, 0.5, v)
            for _ in range(5):  # strands that lie deeper
                x0, wid = rng.uniform(0.12, 0.88), rng.uniform(0.035, 0.09)
                t = t - rng.uniform(0.04, 0.13) * np.exp(-(((u - x0 - 0.03 * np.sin(5.0 * v + 9.0 * x0)) / wid) ** 2)) * smoothstep(0.0, 0.4, v)
            ink = np.zeros_like(t)
            for sgn in (-1.0, 1.0):  # notches: thin where they begin, wide where they reach the edge
                for x0, x1, va, vb in ((0.13, 0.50, 0.24, 0.62), (0.04, 0.34, 0.44, 0.86)):
                    va, vb = va + rng.uniform(-0.08, 0.08), vb + rng.uniform(-0.05, 0.05)
                    s = np.clip((v - va) / (vb - va), 0.0, 1.0)
                    at = 0.5 + sgn * (x0 + rng.uniform(0.0, 0.05) + (x1 - x0) * s**1.7)
                    wide = 0.007 + 0.045 * s**1.3
                    on = smoothstep(va - 0.01, va + 0.14, v) * (1.0 - smoothstep(vb - 0.02, vb + 0.03, v))
                    ink = np.maximum(ink, on * (1.0 - smoothstep(wide * 0.6, wide * 1.3, np.abs(u - at))))
            rim = 0.030 + 0.050 * smoothstep(0.3, 0.9, v)
            ink = np.maximum(ink, (1.0 - smoothstep(rim * 0.55, rim, np.minimum(u, 1.0 - u))) * smoothstep(0.10, 0.34, v))
            t = t - line * ink
        r, c = cell // 4, cell % 4
        img[r * h : (r + 1) * h, c * w : (c + 1) * w] = t
    _save(img, path)


def _save(img, path):
    """Writes a grey or coloured picture; the values are linear, the file is sRGB."""
    size = len(img)
    lin = np.clip(img, 0.004, 1.0) if img.ndim == 3 else np.clip(img, 0.02, 1.0)[:, :, None]
    srgb = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * lin ** (1 / 2.4) - 0.055)
    px = np.ones((size, size, 4), np.float32)
    px[:, :, :3] = srgb[::-1]
    im = bpy.data.images.new("strands", size, size, alpha=True)
    im.colorspace_settings.name = "sRGB"
    im.pixels.foreach_set(px.ravel())
    im.filepath_raw = os.path.abspath(path)
    im.file_format = "PNG"
    im.save()
    bpy.data.images.remove(im)
