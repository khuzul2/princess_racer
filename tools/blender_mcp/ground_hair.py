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
from mathutils.interpolate import poly_3d_calc

import clean_and_decimate as cad
from ground_rig import strongest

# Cells of the strand picture, 8 columns by 2 rows: broad upper locks, long locks in their shade, outer and inner locks of
# the tail, a rolled-up curl (kirin only) and a plain one for undersides and the inner cap
OVER, UNDER, TAIL, DEEP, SCROLL, PLAIN = (0, 1, 2, 3, 4), (5, 6, 7), (8, 9, 10), (11, 12, 13), 14, 15


def cell_uv(cell, u, v, cols=8, rows=2):
    """Texture position of (u across, v from root to tip) inside a cell, V counted from the top."""
    col, row = cell % cols, cell // cols
    pad = 0.02
    return ((col + pad + (1.0 - 2.0 * pad) * u) / cols, (row + 0.004 + 0.992 * v) / rows)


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
    return np.stack([np.interp(want, s, d[:, c]) for c in range(d.shape[1])], axis=1)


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


def _frames(c, ts, normal, twist=0.0):
    """Outward, sideways and skin direction of every ring of a lock. Where its line runs along the outward direction, as in
    hooked tips and at the roots, that one says nothing: the ring then takes its turn over from its neighbour."""
    n = len(ts)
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


def _lift_off(c, ts, normal, twist, edges, surf, gap, free):
    """Moves the centre line `c` of a lock outward until it and its two `edges` lie at least `gap` over the skin beyond the
    share `free` of its length."""
    n = len(ts)
    for turn in range(7):
        fr = _frames(c, ts, normal, twist)
        rows = [edges(c, fr, i) for i in range(n)]
        need = np.zeros(n)
        for i in range(n):
            if ts[i] < free:
                continue
            low = [*rows[i], c[i]]
            need[i] = max(need[i], max(gap - surf.depth(p) for p in low))
            if i + 1 < n:
                mid = max(gap - surf.depth(0.5 * (p + q)) for p, q in zip(low, (*rows[i + 1], c[i + 1])))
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


class HairMesh:
    """Collects locks and turns them into one skinned Blender mesh. Its picture has `cols` times `rows` cells; the last one
    is plain."""

    def __init__(self, cols=8, rows=2):
        self.cols, self.rows, self.plain = cols, rows, rows * cols - 1
        self.verts, self.faces, self.uvs = [], [], []  # uvs: (corners, share of the volume normal, underside?)
        self.proxy, self.alpha, self.weights = [], [], []
        self.lit = None  # how far hair may face down before it is turned up for the light
        self.locks = 0

    def uv(self, cell, u, v):
        return cell_uv(cell, u, v, self.cols, self.rows)

    def tris(self):
        return sum(len(f) - 2 for f in self.faces)

    def lock(self, points, width, height, normal, weight, *, rings=9, sides=3, stamp=0, root=0.55, belly=0.5,
             power=1.7, blunt=1.0, cup=0.0, dome=None, twist=0.0, tile=0.0, flip=False, place=None, bury=1, v0=0.02, v1=0.98, soft=0.55, ts=None, surf=None, gap=0.006, free=0.12, bends=0.0, bare=0.0, lining=None):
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
        lining  picture of the underside where it shows, as on tips that curl; plain if not given
        bare    share of the length without an underside, where the lock lies on others: no outline is drawn around it there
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

        def ring(c, fr, i):
            w, h = width * prof[i], height * (0.35 + 0.65 * prof[i])
            N, B, _ = fr[i]
            k = cup if dome is None else dome + (cup - dome) * float(smoothstep(0.10, 0.45, ts[i]))
            lean = tile * float(1.0 - smoothstep(0.55, 0.95, ts[i]))
            return [c[i] + B * (sx * w) + N * (sy * h + lean * sx * w - k * (sx * w) ** 2 / max(1e-6, width)) for sx, sy in sec]

        if surf is not None:
            _lift_off(c, ts, normal, twist, lambda c, fr, i: [q for k, q in enumerate(ring(c, fr, i)) if k in (0, m - 1)], surf, gap, free)
        fr = _frames(c, ts, normal, twist)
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
        new, under, leave = [], [], []
        for i in range(n - 1):
            for k in range(m):
                k2 = (k + 1) % m
                drawn = k < top - 1
                under.append(not drawn)
                leave.append(not drawn and ts[i + 1] <= bare)
                q = stamp if drawn else self.plain if lining is None else lining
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
            leave.append(bare > 0.0)
        self._add_closed(new, soft, under, leave)
        self.locks += 1

    def _attr(self, p, t, normal, weight, bury, ring):
        self.proxy.append(unit(normal(p)))
        self.alpha.append(0.0 if ring < bury else (0.32 if ring == bury else 0.82))
        self.weights.append(weight(float(t), np.asarray(p, float)))

    def _add_closed(self, new, soft, under=None, leave=None):
        """Append faces of one closed part, except those marked in `leave`, and make sure that they face outward."""
        vol = 0.0
        for f, _ in new:
            a = np.asarray(self.verts[f[0]])
            for k in range(1, len(f) - 1):
                vol += float(np.dot(a, np.cross(self.verts[f[k]], self.verts[f[k + 1]])))
        for j, (f, uv) in enumerate(new):
            if leave and leave[j]:
                continue
            if vol < 0.0:
                f, uv = tuple(reversed(f)), tuple(reversed(uv))
            self.faces.append(f)
            self.uvs.append((uv, soft, bool(under and under[j])))

    def plume(self, rows, weight, place, *, ridges=7, rings=15, groove=0.07, turn=0.3, sway=0.30, cells=TAIL, v0=0.04, v1=0.99, soft=0.8, bury=1, bends=0.5, seed=1):
        """One closed bundle of long hair with soft ridges that run from the root to its pointed tip.

        rows    (centre, vector from the centre to the outer edge, half width across) as seven numbers, root first; the last
                one is the tip                        weight, place  as for a lock
        ridges  number of locks around the bundle     groove  depth of the grooves between them as a share
        turn    how far they wind around it, `sway` how far they swing to and fro on the way, in radians
        Returns callable(t, angle, lift) -> point on the bundle; the angle runs from the outer edge to the mount's right.
        """
        rng, rows = np.random.default_rng(seed), np.asarray(rows, float)
        ts = rows_along(rows, rings, bends)
        phase = np.arange(2 * ridges) - 1.0 + 0.6 * rng.uniform(-0.5, 0.5, 2 * ridges) * (np.arange(2 * ridges) != 1)
        phase *= math.pi / ridges  # one ridge runs along the outer edge
        deep = np.where(np.arange(2 * ridges) % 2, 1.0 + groove, 1.0 - groove * rng.uniform(0.7, 1.3, 2 * ridges))

        def wind(t):
            """The ridges wind around the bundle and sway on their way down."""
            return turn * (t - 0.3) + sway * math.sin(2 * math.pi * (1.15 * t - 0.10)) * float(smoothstep(0.02, 0.30, t))

        def on(t, angle, lift=0.0, share=1.0):
            row = curve(rows, (t,))[0] if np.isscalar(t) else t
            d, w = row[3:6], row[6]
            a, b = math.cos(angle), math.sin(angle)
            out = unit(d * a / max(1e-9, float(d @ d)) + np.array([b / max(1e-9, w), 0.0, 0.0]))
            return row[:3] + (d * a + np.array([w * b, 0.0, 0.0])) * share + out * lift, out

        base, m, at = len(self.verts), 2 * ridges, curve(rows, ts)
        for i, t in enumerate(ts[:-1]):
            for c in range(m):
                p, out = on(at[i], phase[c] + wind(t), 0.0, 1.0 + (deep[c] - 1.0) * float(smoothstep(0.02, 0.2, t)))
                self.verts.append(p)
                self._attr(p, t, lambda _, out=out: out, weight, bury, i)
        self.verts.append(at[-1, :3])
        self._attr(at[-1, :3], 1.0, lambda _: unit(at[-1, :3] - at[-3, :3]), weight, bury, rings)
        tip, new = len(self.verts) - 1, []
        far = [v0 + (v1 - v0) * float(place(p)) for p in self.verts[base:]]
        for c in range(m):
            cell, lock, c2 = cells[(c // 2) % len(cells)], c % 2, (c + 1) % m
            mirror = (c // 2) % 2
            u0, u1 = (0.5 * lock, 0.5 * lock + 0.5) if not mirror else (1.0 - 0.5 * lock, 0.5 - 0.5 * lock)
            for i in range(rings - 1):
                r0, r1 = i * m + c, i * m + c2
                if i < rings - 2:
                    new.append(((base + r0, base + r1, base + r1 + m, base + r0 + m),
                                (self.uv(cell, u0, far[r0]), self.uv(cell, u1, far[r1]), self.uv(cell, u1, far[r1 + m]), self.uv(cell, u0, far[r0 + m]))))
                else:
                    new.append(((base + r0, base + r1, tip), (self.uv(cell, u0, far[r0]), self.uv(cell, u1, far[r1]), self.uv(cell, 0.5, far[-1]))))
        for c in range(1, m - 1):
            new.append(((base, base + c + 1, base + c), (self.uv(self.plain, 0.5, 0.0),) * 3))
        self._add_closed(new, soft)
        self.locks += ridges
        return lambda t, angle, lift=0.0: on(t, angle + wind(t), lift)[0]

    def fleece(self, locks, normal, *, ts, split, ridge, groove, over, under, edge, laps=(0.30, 0.45), spread=0.18, surf=None, gap=0.006, free=0.12, fold=None, soft=0.8, bare=0.5, lining=DEEP, comb=0.0, swell=1.0, tuck=None, rim=0.82):
        """Neighbouring locks as one surface: a closed sheet from the roots to the row `split`, from there on every lock lies
        over the next one and ends in its own tip. Its lines run on from the crest to the tips without a seam, and no gap
        opens between two locks before they taper.

        locks   one after the other as dict(points, width, weight, stamp, v0, v1, belly, power, blunt), meant as in `lock`;
                `width` holds on the free side of the first and the last one. With `half`, callable(p) -> half width, the
                tips follow a drawn outline instead of `width`, `belly`, `power` and `blunt`. `flip` mirrors its picture,
                `bare` holds for this lock instead of the one below
        ts      places of the rows, the same for all locks           split   the last row in which they hang together
        ridge   height of the middle of a lock, `groove` depth of the line between two of them in the sheet, `over` height of
                the edge that lies on the next lock and `under` depth of the other one, in metres
        laps    how far these two edges reach beyond the line between the locks, as shares of the way to it
        edge    half width of the first and the last lock on their free side as long as they belong to the sheet
        spread  share of the length after `split` over which the edges come apart
        fold    how far the first row turns in under the sheet and back      bare   as in `lock`      lining   cells of the undersides
        comb    0 lets the painted strands run together in the tips, 1 lets them run on side by side until the edge cuts them off
        swell   share of `ridge` and `groove` at the roots      tuck    leaves undersides out that lie less than this below their lock
        rim     strength of the ink line along the free edges
        Returns for every lock where its rows ended up: both edges and the middle, and their places in the picture.
        """
        ts, count, n = np.asarray(ts, float), len(locks), len(ts)
        grown = swell + (1.0 - swell) * np.asarray(smoothstep(0.0, 0.7 * ts[split], ts))
        taper = [(1.0 - np.clip((ts - o["belly"]) / (1.0 - o["belly"]), 0, 1) ** o["power"]) ** o["blunt"] for o in locks]
        apart = np.asarray(smoothstep(ts[split], min(0.98, ts[split] + spread), ts))
        lines = [curve(o["points"], ts) for o in locks]
        drawn = [[o["half"](p) for p in c] if "half" in o else None for o, c in zip(locks, lines)]
        taper = [t if h is None else np.clip(np.array(h) / max(h[split:]), 0.0, 1.0) for t, h in zip(taper, drawn)]
        way = [lines[min(a + 1, count - 1)][split] - lines[max(a - 1, 0)][split] for a in range(count)]
        sides = [1.0 if float(_frames(c, ts, normal)[split][1] @ w) > 0 else -1.0 for c, w in zip(lines, way)]

        def seam(a, i):
            """Point between lock `a` and the next one in row `i`, or on the free side of the first and the last lock."""
            if 0 <= a < count - 1:
                p = 0.5 * (lines[a][i] + lines[a + 1][i])
                return p - unit(normal(p)) * groove * grown[i]
            b = max(a, 0)
            N, B, _ = frames[b][i]
            wide = edge * (0.3 + 0.7 * float(smoothstep(0.05, ts[split], ts[i])))
            wide += ((locks[b]["width"] if drawn[b] is None else drawn[b][i]) - wide) * apart[i]
            return lines[b][i] + B * sides[b] * (1.0 if a >= 0 else -1.0) * wide - N * edge * (1.0 - 0.7 * apart[i])

        def rims(a, i):
            """The two edges of lock `a`: the one on top of the next lock, and the one below the last."""
            c, N, f, thin, out = lines[a][i], frames[a][i][0], apart[i], taper[a][i], []
            for b, lap, high in ((a, laps[0], over), (a - 1, laps[1], -under)):
                way, B = seam(b, i) - c, frames[a][i][1] * (sides[a] if b == a else -sides[a])
                far = float(np.linalg.norm(way))
                if drawn[a] is None:
                    flat = way * (far * (1.0 + lap * f if 0 <= b < count - 1 else 1.0) * (thin if i > split else 1.0) / max(far, 1e-9))
                    flat = flat + B * max(0.0, 0.45 * f * thin * locks[a]["width"] - float(flat @ B))  # where two locks run into each other, or it would turn over
                else:  # from the line between two locks to the drawn outline, which lies square to the lock
                    flat = unit(way / max(far, 1e-9) * (1.0 - f) + B * f) * (far + (drawn[a][i] - far) * f)
                out.append(c + flat + N * (high - float(flat @ N)) * (0.35 + 0.65 * thin) * f)
            return out

        for turn in range(7):
            frames = [_frames(c, ts, normal) for c in lines]
            if surf is None:
                break
            edges = [[rims(a, i) for i in range(n)] for a in range(count)]
            need = np.zeros((count, n))
            for a, c in enumerate(lines):
                for i in np.flatnonzero(ts >= free):
                    low = [*edges[a][i], c[i]]
                    need[a, i] = max(need[a, i], max(gap - surf.depth(p) for p in low))
                    if i + 1 < n:
                        mid = max(gap - surf.depth(0.5 * (p + q)) for p, q in zip(low, (*edges[a][i + 1], c[i + 1])))
                        need[a, i], need[a, i + 1] = max(need[a, i], mid), max(need[a, i + 1], mid)
            if need.max() < 5e-4:
                break
            push = need.copy()  # lift the neighbours too, or the edges turn into zigzags
            for reach, share in ((1, 0.80), (2, 0.45)):
                push[:, reach:] = np.maximum(push[:, reach:], share * need[:, :-reach])
                push[:, :-reach] = np.maximum(push[:, :-reach], share * need[:, reach:])
            push[1:], push[:-1] = np.maximum(push[1:], 0.5 * need[:-1]), np.maximum(push[:-1], 0.5 * need[1:])
            for a, c in enumerate(lines):
                for i in np.flatnonzero(ts >= free):
                    c[i] = c[i] + frames[a][i][2] * min(0.05, push[a, i])
                if turn in (1, 3):
                    inner = c[1:-1] + 0.35 * (0.5 * (c[:-2] + c[2:]) - c[1:-1])
                    c[1:-1] = np.where((ts[1:-1] >= free)[:, None], inner, c[1:-1])

        edges = [[rims(a, i) for i in range(n)] for a in range(count)]
        crown = [[lines[a][i] + frames[a][i][0] * ridge * grown[i] * (0.35 + 0.65 * (taper[a][i] if i > split else 1.0)) for i in range(n)] for a in range(count)]
        for a in range(count - 2, -1, -1):  # every lock lies on the next one, also where that one stands out further
            below = BVHTree.FromPolygons([Vector(p) for i in range(n) for p in (edges[a + 1][i][0], crown[a + 1][i], edges[a + 1][i][1])],
                                         [(3 * i + x, 3 * i + x + 1, 3 * i + x + 4, 3 * i + x + 3) for i in range(split, n - 1) for x in (0, 1)])
            lift = np.zeros(n)
            for i in range(split + 1, n):
                N = unit(normal(lines[a][i]))
                for p in (edges[a][i][0], 0.5 * (edges[a][i][0] + crown[a][i]), crown[a][i]):
                    hit = below.ray_cast(Vector(p + N * 0.06), Vector(-N), 0.06)
                    if hit[0] is not None:
                        lift[i] = max(lift[i], 0.06 - hit[3] + 0.25 * over)
            lift = np.maximum(lift, 0.5 * np.maximum(np.append(lift[1:], 0.0), np.append(0.0, lift[:-1])))
            for i in range(split + 1, n):
                N = unit(normal(lines[a][i])) * min(0.04, lift[i]) * apart[i] ** 0.5
                edges[a][i][0], crown[a][i], lines[a][i] = edges[a][i][0] + N, crown[a][i] + N, lines[a][i] + N
                edges[a][i][1] = edges[a][i][1] + N * 0.5

        for a in range(1, count):  # and none comes out of the one above it
            above = BVHTree.FromPolygons([Vector(p) for i in range(n) for p in (edges[a - 1][i][0], crown[a - 1][i], edges[a - 1][i][1])],
                                         [(3 * i + x, 3 * i + x + 1, 3 * i + x + 4, 3 * i + x + 3) for i in range(split, n - 1) for x in (0, 1)])
            for i in range(split + 1, n):
                N = unit(normal(edges[a][i][1]))
                hit = above.ray_cast(Vector(edges[a][i][1]), Vector(-N), 0.04)
                if hit[0] is not None:
                    edges[a][i][1] = edges[a][i][1] - N * (hit[3] + 0.3 * under)

        def put(p, i, owners, alpha):
            w = {}
            for a in owners:
                for bone, x in locks[a]["weight"](float(ts[i]), p).items():
                    w[bone] = w.get(bone, 0.0) + x / len(owners)
            self.verts.append(p)
            self.proxy.append(unit(normal(p)))
            self.alpha.append(alpha)
            self.weights.append(w)
            return len(self.verts) - 1

        def hidden(a, i, lo, hi, lid):
            """Whether the underside of lock `a` stays below its upper faces `lid` between the rows `i` and `i + 1`, by more than
            `tuck` in the middle, however this four-cornered face is split into triangles."""
            p, q, r, s = (np.asarray(self.verts[v]) for v in (lo[i], lo[i + 1], hi[i], hi[i + 1]))
            N = unit(normal(lines[a][i]))
            for x in (0.15, 0.3, 0.5, 0.7, 0.85):
                for y in (0.0, 0.3, 0.7, 1.0):
                    for at in (p + (q - p) * y + (r - p) * x if x + y <= 1.0 else s + (r - s) * (1.0 - y) + (q - s) * (1.0 - x),
                               p + (q - p) * (y - x) + (s - p) * x if y >= x else p + (r - p) * (x - y) + (s - p) * y):
                        hit = lid.ray_cast(Vector(at - N * 0.002), Vector(N), 0.10)
                        if hit[0] is None or hit[3] - 0.002 < tuck * (1.0 - abs(2.0 * x - 1.0)):
                            return False
            return True

        ink = lambda i: 0.0 if fold and i == 0 else 0.82
        seams = [[put(seam(a, i), i, [b for b in (a, a + 1) if 0 <= b < count], ink(i) if 0 <= a < count - 1 else 0.0) for i in range(split + 1)] for a in range(-1, count)]
        top, laid, plain = [], [], self.uv(self.plain, 0.5, 0.0)
        for a, (o, c) in enumerate(zip(locks, lines)):
            mid = [put(crown[a][i], i, [a], ink(i)) for i in range(n - 1)]
            tip = put(c[-1], n - 1, [a], 0.82)
            hi, lo = list(seams[a + 1]), list(seams[a])
            for i in range(split + 1, n - 1):
                for line, place in zip((hi, lo), edges[a][i]):
                    line.append(put(place, i, [a], rim))
            top.append((hi, mid, lo))
            v = [o["v0"] + (o["v1"] - o["v0"]) * float(t) for t in ts]
            faces = []
            wide = [float(np.linalg.norm(np.subtract(self.verts[p], self.verts[q]))) for p, q in zip(hi, lo)]
            u = [0.5 * comb * (1.0 - min(1.0, x / wide[split])) if i > split else 0.0 for i, x in enumerate(wide)] + [0.5]
            lid = [] if tuck is None else [q for left, right in ((hi, mid), (mid, lo)) for i in range(n - 2) for q in ((left[i], right[i], right[i + 1]), (left[i], right[i + 1], left[i + 1]), (left[i], right[i], left[i + 1]), (right[i], right[i + 1], left[i + 1]))]
            lid = lid and BVHTree.FromPolygons([Vector(p) for p in self.verts], lid + [(line[n - 2], other[n - 2], tip) for line, other in ((hi, mid), (mid, lo))])
            laid.append(dict(rows=[[np.array(self.verts[q]) for q in line + [tip]] for line in (hi, mid, lo)], u=u, v=v))
            for i in range(n - 1):
                for left, right, k in ((hi, mid, 0), (mid, lo, 1)):
                    (u0, u1), (u2, u3) = (((u[j], 0.5), (0.5, 1.0 - u[j]))[k] for j in (i, i + 1))
                    if o.get("flip"):
                        u0, u1, u2, u3 = 1.0 - u0, 1.0 - u1, 1.0 - u2, 1.0 - u3
                    a0, a1 = self.uv(o["stamp"], u0, v[i]), self.uv(o["stamp"], u1, v[i])
                    if i < n - 2:
                        faces.append(((left[i], right[i], right[i + 1], left[i + 1]), (a0, a1, self.uv(o["stamp"], u3, v[i + 1]), self.uv(o["stamp"], u2, v[i + 1])), False))
                    else:
                        faces.append(((left[i], right[i], tip), (a0, a1, self.uv(o["stamp"], 0.5, v[-1])), False))
                if ts[i + 1] > o.get("bare", bare) and i >= split and (tuck is None or i == n - 2 or hidden(a, i, lo, hi, lid)):  # the wind turns the tips over
                    if i == split and rim == 0.0:  # the ink of the seam would come through the lock
                        lo[i], hi[i] = (put(self.verts[q], i, [x for x in (b, b + 1) if 0 <= x < count], 0.0) for q, b in ((lo[i], a - 1), (hi[i], a)))
                    b0, b1 = self.uv(lining[a % 3], 0.0, v[i]), self.uv(lining[a % 3], 1.0, v[i])
                    if i == n - 2:
                        faces.append(((lo[i], hi[i], tip), (b0, b1, self.uv(lining[a % 3], 0.5, v[-1])), True))
                    else:
                        faces.append(((lo[i], hi[i], hi[i + 1], lo[i + 1]), (b0, b1, self.uv(lining[a % 3], 1.0, v[i + 1]), self.uv(lining[a % 3], 0.0, v[i + 1])), True))
            self._add_sheet(faces, soft)
        if fold:
            hem = []
            for hi, mid, lo in top:
                hem += [lo, mid]
            hem.append(top[-1][0])
            tucked = []
            for column, x in zip(hem, range(len(hem))):
                p0, p1 = (np.asarray(self.verts[column[i]]) for i in (0, 1))
                owners = [b for b in ((x // 2,) if x % 2 else (x // 2 - 1, x // 2)) if 0 <= b < count]
                tucked.append(put(p0 - unit(normal(p0)) * fold[0] + unit(p1 - p0) * fold[1], 0, owners, 0.0))
            faces = [((hem[x][0], hem[x + 1][0], tucked[x + 1], tucked[x]), (plain,) * 4, True) for x in range(len(hem) - 1)]
            self._add_sheet([(f[::-1], uv, under) for f, uv, under in faces] if self._looks_out(faces) else faces, soft, turn=False)
        self.locks += count
        return laid

    def ribbon(self, line, half, normal, *, height, stamp, side=1, rim=0, sink=0.004, slope=0.25, v0=0.05, v1=0.90, lap=0.002, soft=0.8):
        """Lock that lies on the hair built so far and moves with it, such as a rolled-up curl. It needs no underside.

        line    points along its middle, near the hair     half    half width at each of them
        height  of its middle above that hair              lap     the same for its edges, in metres
        slope   how steeply it may follow the hair below   side    -1 swaps the two edges, so that the drawn line lies outside
        rim     points from the start on that also get a wall from the outer edge down to the hair, and `sink` metres into it
        """
        below = BVHTree.FromPolygons([Vector(v) for v in self.verts], self.faces)
        line, half, n = np.asarray(line, float), np.asarray(half, float), len(line)
        places, axes = [], []
        for p, d, wide in zip(line, np.gradient(line, axis=0), half):
            N = unit(normal(p))
            aside = unit(np.cross(d, N)) * wide * side
            places.append((p + aside, p, p - aside))
            axes.append(N)
        hits = []
        for row, N in zip(places, axes):
            for p in row:
                hit = below.ray_cast(Vector(p + N * 0.08), Vector(-N), 0.20)
                hits.append(hit if hit[0] is not None else below.find_nearest(Vector(p)))
        flat = np.array([p for row in places for p in row])
        high = np.array([(np.array(hit[0]) - p) @ axes[i // 3] for i, (hit, p) in enumerate(zip(hits, flat))])
        level = np.max(high[None, :] - slope * np.linalg.norm(flat[:, None] - flat[None, :], axis=2), axis=1)  # it bridges hollows

        def put(j, up, alpha=0.82):
            face, w = self.faces[hits[j][2]], {}
            for i, share in zip(face, poly_3d_calc([Vector(self.verts[i]) for i in face], hits[j][0])):
                for bone, x in self.weights[i].items():
                    w[bone] = w.get(bone, 0.0) + x * share
            self.verts.append(flat[j] + axes[j // 3] * up)
            self.proxy.append(axes[j // 3])
            self.alpha.append(alpha)
            self.weights.append(w)
            return len(self.verts) - 1

        far = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
        v = v0 + (v1 - v0) * far / far[-1]
        rows = [[put(3 * i, level[3 * i] + lap), put(3 * i + 1, level[3 * i + 1] + lap + height * min(1.0, 2.0 * half[i] / max(half))), put(3 * i + 2, level[3 * i + 2] + lap)] for i in range(n)]
        faces = []
        for i in range(n - 1):
            for k, u in ((0, 0.0), (1, 0.5)):
                a, b = rows[i], rows[i + 1]
                faces.append(((a[k], a[k + 1], b[k + 1], b[k]), tuple(self.uv(stamp, x, y) for x, y in ((u, v[i]), (u + 0.5, v[i]), (u + 0.5, v[i + 1]), (u, v[i + 1]))), False))
        foot = [put(3 * i, min(high[3 * i], level[3 * i]) - sink) for i in range(rim)]
        for i in range(rim - 1):
            q = [self.uv(DEEP[0], x, y) for x, y in ((0.3, v[i]), (0.6, v[i]), (0.6, v[i + 1]), (0.3, v[i + 1]))]
            faces.append(((foot[i], rows[i][0], rows[i + 1][0], foot[i + 1]), tuple(q), False))
        self._add_sheet(faces, soft)

    def _looks_out(self, faces):
        """Whether these faces look away from the body on the whole."""
        total = 0.0
        for f, _, _ in faces:
            a, b, c = (np.asarray(self.verts[f[k]]) for k in (0, 1, 2))
            total += float(np.cross(b - a, c - a) @ self.proxy[f[0]])
        return total > 0.0

    def _add_sheet(self, faces, soft, turn=True):
        """Append (corners, places in the picture, underside?) and turn them all if the drawn ones look inward."""
        flip = turn and not self._looks_out([f for f in faces if not f[2]])
        for f, uv, under in faces:
            self.faces.append(tuple(reversed(f)) if flip else f)
            self.uvs.append((tuple(reversed(uv)) if flip else uv, soft, under))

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
            n = unit(np.asarray(v.normal[:]) * (1.0 - s) + self.proxy[v.index] * s)
            if self.lit is not None and n[2] < self.lit:  # the picture holds the shadows already, so the light from above must not add its own
                n = unit((n[0], n[1], self.lit + 0.15 * (n[2] - self.lit)))
            blended.append(Vector(n))
        normals = [blended[l.vertex_index] for l in me.loops]
        for poly, (_, _, under) in zip(me.polygons, self.uvs):
            if under:  # an underside with the outer normals would catch the rim light
                for li in poly.loop_indices:
                    n = np.asarray(poly.normal[:]) - 0.35 * np.asarray(normals[li][:])
                    normals[li] = Vector(unit(n if self.lit is None else (n[0], n[1], max(n[2], 0.0))))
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
            for k, x in strongest(w, groups):
                groups[k].add([i], x, "REPLACE")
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


def paint_silk(path, *, tones, light, shade, line, seed, glow=0.0, size=1024, scroll=None, lines=1, wave=2.4, shine=(1.0, 1.0, 1.0, 1.0)):
    """Draw the same cells as `paint_strands` for hair that lies as one closed mass: soft shade under the neighbour, a band of
    light streaks on the bulge and fine lines that follow the lock. Same meaning of the three channels and of the settings.
    The side u = 0 of the upper locks lies on top and carries the drawn line; ridges of a plume meet in a line on both sides.
    glow    how far the light also turns the hair to the colour of its tips, which keeps it warm on dark hair
    lines   strong lines along every lock, `wave` how much they sway
    shine   share of the light for the upper, the lower, the tail and the deep cells"""
    rng = np.random.default_rng(seed)
    w, h = size // 8, size // 2
    img = np.zeros((size, size, 3))
    v = np.repeat((np.arange(h)[:, None] + 0.5) / h, w, axis=1)
    u = np.repeat(np.clip(((np.arange(w)[None, :] + 0.5) / w - 0.02) / 0.96, 0.0, 1.0), h, axis=0)

    def stroke(x, at, top, end, half, soft, blunt=0.6):
        s = np.clip((v - top) / (end - top), 0.0, 1.0)
        wide = half * np.sin(math.pi * s) ** blunt + 1e-5
        return np.where((s > 0.0) & (s < 1.0), 1.0 - smoothstep(wide * (1.0 - soft), wide * (1.0 + soft), np.abs(x - at)), 0.0)

    def spikes(x, count):
        """Uneven strands across the lock, 0..1."""
        at = np.linspace(-0.2, 1.2, 2 * count + 1) + rng.uniform(-0.3, 0.3, 2 * count + 1) / count
        high = np.where(np.arange(2 * count + 1) % 2, rng.uniform(0.55, 1.0, 2 * count + 1), rng.uniform(0.0, 0.35, 2 * count + 1))
        return np.interp(x, np.sort(at), high)

    def flow(k, a, b):
        """Place across the lock that sways once along it."""
        return u - 0.030 * k * np.sin(2 * math.pi * (0.75 * v + a)) - 0.012 * np.sin(2 * math.pi * (1.7 * v + b))

    for cell in range(16):
        kind = next((i for i, cells in enumerate((OVER + (SCROLL,), UNDER, TAIL, DEEP)) if cell in cells), 0)
        first, body, last = tones[kind]
        turn = (0.66, 1.00) if kind == 0 else (0.42, 0.92)
        x = flow(1.0, *rng.uniform(0, 1, 2))
        t = np.where(v < 0.4, first + (body - first) * smoothstep(0.0, 0.25, v), body + (last - body) * smoothstep(*turn, v + 0.12 * (x - 0.5)))
        lit, dark = np.zeros_like(t), np.zeros_like(t)
        if cell == PLAIN:
            dark = dark + 0.8 * shade
        else:
            low = smoothstep(0.45, 1.0, x)  # toward the side that lies under the neighbour
            valley = np.clip(np.abs(2.0 * x - 1.0), 0.0, 1.0) ** 2.2
            if kind == 0:
                dark = 0.9 * low * (1.0 - 0.75 * smoothstep(0.50, 0.95, v))
            elif kind == 1:
                dark = np.maximum(1.0 - smoothstep(0.18, 0.52, v + 0.10 * np.sin(2 * math.pi * (1.3 * x + rng.uniform()))), 0.7 * low * (1.0 - 0.7 * smoothstep(0.5, 0.95, v)))
            elif kind == 2:
                dark = 0.34 * valley * (1.0 - 0.6 * smoothstep(0.55, 1.0, v)) + (0.0, 0.30, 0.14)[cell % 3 - 2]
            else:
                dark = 0.75 - 0.35 * smoothstep(0.35, 0.95, v) + 0.25 * valley
            dark = dark * shade + 0.10 * shade * spikes(x, 14)
            # light: a band across the lock whose upper and lower edge run out in strands, on the bulge and weaker further down
            for mid, half, much in ([(0.31, 0.085, 1.0), (0.66, 0.05, 0.40)], [(0.58, 0.07, 0.45)], [(0.28, 0.034, 1.0), (0.63, 0.030, (0.55, 0.20, 0.40)[cell % 3])], [(0.28, 0.05, 0.45), (0.66, 0.04, 0.30)])[kind]:
                if kind == 0:  # not every lock shines
                    mid, much = mid + rng.uniform(-0.04, 0.03), much * (1.0, 0.25, 0.75, 0.10, 0.55, 0.8)[cell % 6]
                over, below, much_here = spikes(x, 9), spikes(x, 11), spikes(x, 7)
                reach = (1.0 - smoothstep(0.34, 0.80, x)) * smoothstep(0.0, 0.10, x) if kind < 2 else 1.0 - 0.75 * valley
                top, end = mid - half * (0.5 + 1.1 * over * reach), mid + half * (0.4 + 1.9 * below * reach)
                one = smoothstep(top - 0.03, top + 0.03, v) * (1.0 - smoothstep(end - 0.022, end + 0.022, v)) * reach * (0.50 + 0.50 * much_here)
                lit = np.maximum(lit, much * one)
            # lines along the lock: strong ones that swell in the middle, and one that opens the tip
            for i in range(lines):
                at = (i + 1.0) / (lines + 1.0) + rng.uniform(-0.14, 0.14)
                y = flow(wave, *rng.uniform(0, 1, 2))
                top = rng.uniform(0.10, 0.40)
                dark = np.maximum(dark, 0.62 * line * stroke(y, at, top, top + rng.uniform(0.35, 0.50), 0.019 if kind < 2 else 0.030, 0.45, 1.1))
            dark = np.maximum(dark, 0.55 * line * stroke(x, rng.uniform(0.35, 0.65), rng.uniform(0.55, 0.66), 1.04, 0.015, 0.45))
            if cell == SCROLL and scroll:
                v0, high = scroll
                a, b = (u - 0.50) / 0.42, (v - v0) / high
                r, turns = np.sqrt(a * a + b * b), 1.55
                near = np.minimum.reduce([np.abs(r - np.clip(1.0 - (np.arctan2(b, a) / (2 * math.pi) + n) / turns, 0.0, 2.0)) for n in (0.0, 1.0)])
                near = np.where(r < 0.16, np.abs(r - 0.16), near)
                inside = 1.0 - smoothstep(0.92, 1.04, r)
                lit = np.maximum(lit * (1.0 - inside), inside * 0.55 * (1.0 - r))
                dark = np.maximum(dark * (1.0 - inside), 0.75 * line * (1.0 - smoothstep(0.035, 0.095, near)) * (1.0 - smoothstep(0.98, 1.10, r)))
            if kind < 2:
                dark = np.maximum(dark, line * (1.0 - smoothstep(0.014, 0.040, u)))
                dark = np.maximum(dark, 0.7 * line * (1.0 - smoothstep(0.010, 0.034, 1.0 - u)) * smoothstep(0.45, 0.70, v))
            else:
                part = 0.15 + 0.85 * smoothstep(-0.3, 0.6, np.sin(2 * math.pi * (1.4 * v + rng.uniform())))
                dark = np.maximum(dark, 0.65 * line * part * (1.0 - smoothstep(0.010, 0.038, np.minimum(u, 1.0 - u))))
        r, c = cell // 8, cell % 8
        lit = lit * (1.0 - 0.6 * dark) * shine[kind]
        t = np.clip(t + np.maximum(0.62 - t, 0.0) * glow * lit, 0.12, 0.90)
        img[r * h : (r + 1) * h, c * w : (c + 1) * w] = np.stack([t, t + (1.0 - t) * np.clip(light * lit, 0, 1), t * (1.0 - np.clip(dark, 0, 0.96))], axis=2)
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
