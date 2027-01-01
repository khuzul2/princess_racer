"""Mane, elbow tufts and tail tuft of the lion, after its approved sheet. Points are pixels of that sheet: side view, height
and distance from the middle.

The mane is one smooth hood around the neck, given by lines along which its hair flows, from the hairline around the face to
the rim on withers, shoulders and chest. Three tiers of locks lie on it like shingles: a golden one with the crown and the
ring around the face, a brown and a dark one. The locks of a tier hang together at first and end in tips of their own.
"""
import math

import numpy as np
from mathutils import Vector, kdtree

import ground_lion_hair_paint as paint
from ground_lion import EAR as EAR_CUP
from ground_hair import HairMesh, chain_weight, curve, smoothstep, unit

LEFT, RIGHT = -1, 1
GRID = (16, 4)  # columns and rows of the picture; each lock of the right side has a cell of its own, which its twin on the left shares
CROWN, RING, AMBER, DARK, TUFT_CELL, EAR, UNDER, HOOK, FUR = 0, 7, 16, 32, 48, 49, (52, 53, 54), 55, 63  # the first cells of the tiers and what follows them

HOOD = (  # from the parting on the crown (0) over the ear (3) and the cheek (6) down to the middle of the throat (10)
    ((353, 319, 0), (356.5, 303, 0), (370, 289, 0), (395, 285, 0), (419, 291.5, 0), (439, 304, 0), (456, 323.5, 0), (470, 346, 0), (481.5, 368.5, 0)),
    ((360, 316, 10), (366.5, 297.5, 18), (383.5, 286, 23), (408, 286, 26), (430, 296.5, 30), (448.5, 313.5, 33), (463.5, 338, 35), (475, 360.5, 36), (483, 382, 35)),
    ((367, 313, 19), (379, 300, 30), (396, 297, 33.5), (415, 302, 35.5), (433, 314, 44), (448, 333, 52), (460, 357, 55), (468, 381, 54), (473, 401, 51)),
    ((371, 315, 25), (384, 312, 35), (400, 315, 43), (416, 323, 52), (430, 338, 60), (440, 358, 66), (448, 380, 68), (455, 402, 65), (459, 420, 60)),
    ((375, 323, 32), (388, 333, 43), (402, 344, 52.5), (414, 358, 61.5), (424, 376, 68.5), (431, 395, 70), (436, 414, 68), (439, 431, 63.5), (440, 445, 58)),
    ((380, 336, 38), (392, 349, 47), (403, 366, 55.5), (411, 386, 61.5), (416, 406, 63.5), (420, 426, 62), (423, 446, 56), (427, 465, 49), (432, 484, 41)),
    ((380.5, 353, 39.5), (391, 368, 47.5), (398, 388, 53), (402, 409, 54.5), (405.5, 429, 52), (410, 449, 46.5), (416, 468, 40), (424, 488, 33), (434, 508, 25)),
    ((374, 371, 36.5), (383, 387, 43.5), (389, 406, 46), (392, 426, 44), (396.5, 446, 39.5), (403, 465, 33.5), (410.5, 483, 27), (418, 500, 20.5), (428, 516, 13)),
    ((366, 383.5, 27.5), (374, 400, 33), (379.5, 418, 33.5), (383, 437, 30), (388, 456, 25.5), (394.5, 474, 20.5), (402, 490, 15.5), (410, 505, 11), (420, 519, 7)),
    ((361, 392.5, 16), (364, 406, 19), (367.5, 421.5, 18.5), (371.5, 437, 15.5), (377, 453, 12.5), (384, 469, 10), (392.5, 484.5, 7.5), (402, 499, 5.5), (412.5, 514.5, 3.5)),
    ((356.5, 399.5, 0), (359, 412, 0), (362, 426, 0), (366, 440, 0), (372, 455, 0), (379.5, 470, 0), (388, 485, 0), (398, 500, 0), (411, 518, 0)),
)


FACE = 0.7  # how much the ring around the face follows the head instead of the neck
BLADE = 0.6  # how much of what the shoulder blades would move stays on the breast
ROWS = (0.0, 0.16, 0.31, 0.45, 0.58, 0.69, 0.79, 0.88, 0.95, 1.0)
HEM = (0.0, 0.20, 0.38, 0.53, 0.64, 0.73, 0.81, 0.88, 0.945, 1.0)  # most of them where the claws bend
WIDE = 0.12  # one place around the hood measured in shares of the way to its rim


class Layer:
    """Smooth surface through paths from the root to the tip, on one side of the mount."""

    def __init__(self, t, paths, side, *, across=41, down=25):
        self.t, self.count = t, len(paths)
        way = [np.array([t.at(sx, sy, side * w) for sx, sy, w in path]) for path in paths]
        s = np.linspace(0.0, 1.0, down)
        way = np.array([curve(p, s) for p in way])  # (path, share, 3)
        at = np.linspace(0.0, self.count - 1.0, across)
        self.grid = np.stack([self._through(way[:, j], at) for j in range(down)], axis=1)  # (place, share, 3)
        du, dv = np.gradient(self.grid, axis=0), np.gradient(self.grid, axis=1)
        du[(0, -1), :, 1:] = 0.0
        n = np.cross(du, dv)
        n /= np.linalg.norm(n, axis=2, keepdims=True) + 1e-12
        axis = np.array([0.0, *t.at(400.0, 400.0)[1:]])
        if float(((self.grid - axis) * n).sum(axis=2).mean()) < 0:
            n = -n
        self.normals = n.reshape(-1, 3)
        self.tree = kdtree.KDTree(across * down)
        for i, q in enumerate(self.grid.reshape(-1, 3)):
            self.tree.insert(Vector(q), i)
        self.tree.balance()

    @staticmethod
    def _through(points, at):
        """Catmull-Rom through `points`, by their numbers; it goes on beyond the middle plane as its own mirror image."""
        p = np.vstack([points[1] * (-1, 1, 1), points, points[-2] * (-1, 1, 1)])
        i = np.clip(np.floor(at).astype(int), 0, len(points) - 2)
        f = (at - i)[:, None]
        a, b, c, d = (p[i + k] for k in range(4))
        return 0.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f**2 + (3 * b - a - 3 * c + d) * f**3)

    def point(self, a, s):
        """Place `a` counts the paths, `s` runs from the root to the tip."""
        g = self.grid
        x, y = np.clip(a / (self.count - 1.0), 0, 1) * (g.shape[0] - 1), np.clip(s, 0, 1.15) * (g.shape[1] - 1)  # tips may hang over the rim
        i, j = min(int(x), g.shape[0] - 2), min(int(y), g.shape[1] - 2)
        u, v = x - i, y - j
        return (g[i, j] * (1 - u) + g[i + 1, j] * u) * (1 - v) + (g[i, j + 1] * (1 - u) + g[i + 1, j + 1] * u) * v

    def normal(self, p):
        out = np.zeros(3)
        for _, i, d in self.tree.find_n(Vector(p), 6):
            out += self.normals[i] / (d + 0.004)
        return unit(out)


def ear_frame(base, tip):
    """Foot of an ear, the way to its tip, the direction across its cup and the one in which that opens."""
    axis = np.asarray(tip) - base
    f = np.array([0.62, 0.78, 0.0])
    f = unit(f - axis * float(f @ axis) / float(axis @ axis))
    return np.asarray(base), axis, unit(np.cross(axis, f)), f


class LionComb:
    def __init__(self, t, rig, surf):
        self.t, self.rig, self.k = t, rig, t.k
        self.surf = surf.earless()
        self.hoods = [Layer(t, HOOD, side) for side in (LEFT, RIGHT)]
        self.tiers = []  # where the locks ended up, for the painter
        self.ear = ear_frame(*(t.at(*EAR_CUP[q]) for q in ("base", "tip")))

    def free(self, line, side=1):
        return np.array([self.t.at(sx, sy, side * w) for sx, sy, w in line])

    def skin(self, p):
        """Weights of the skin below, but never of a foreleg: a lifted leg parts the hair instead of dragging it along."""
        return self.rig.cover(p)[0]

    def coat(self, p, breast=(0.06, -0.10)):
        """The same for hair that stands off: below the root of the neck it stays on the breast, or a lowered neck swings it
        into the skin, and on the crest it goes with the neck, away from the saddle. `breast` says from which height above that
        root down to which the breast takes over. Without it the hair goes with the head and slides over the tiers below."""
        out, high = self.skin(p), p[2] - self.rig.neck[0][1]
        neck, blades = ("Neck_01", "Neck_02", "Neck_03"), ("Scapula_L", "Scapula_R")
        for share, frm, to in (
            (smoothstep(*breast, high) if breast else FACE, neck, "Chest" if breast else "Head"),
            (0.65 * smoothstep(0.10, 0.35, high), ("Spine_04", "Spine_05", "Chest", *blades), "Neck_01"),
            (BLADE, blades, "Chest"),
        ):
            for bone in frm:
                out[to] = out.get(to, 0.0) + float(share) * out.get(bone, 0.0)
                out[bone] = out.get(bone, 0.0) * (1.0 - float(share))
        return out

    def tier(self, mesh, locks, *, cell, chain, over=2.2, under=1.8, ridge=2.2, groove=0.9, edge=6.0, width=7.0, brim=None, sink=3.0, rise=3.0, gap=2.0, free=0.2, start=0.40, gain=0.55, power=1.15, blunt=1.35, v=(0.02, 0.98), ts=ROWS, split=3, breast=(0.06, -0.10), wave=0.0, look=None, **more):
        """Neighbouring locks, each given by the way of its middle line over the hood from the root to the tip (place and share),
        where it begins to taper and how far its tip stands off. They begin `sink` below the hood and end `rise` above it. The
        table holds the right side and the locks in the middle; the tier runs over the middle of throat or crest as one piece.
        With `brim`, the half width of its first lock on the free side, it is a ring that ends under that lock. `cell` is the
        picture of its last lock, the others follow, so that neighbours lie side by side there. `wave` is how far all locks
        swing to both sides on their way, later and later around the hood; `look` goes to the painter."""
        k, out, last = self.k, [], self.hoods[0].count - 1
        starts = [lock[0][0][0] for lock in locks]
        right, left = [(1, n) for n in range(len(locks))], [(0, n) for n in reversed(range(len(locks))) if 0 < starts[n] < last]
        closes = brim is not None and starts[0] == 0
        if closes:
            left.append((0, 0))
        row = right + left if starts[-1] == last else left + right
        for i, (side, n) in enumerate(row):
            (way, belly, high), hood, path = locks[n], self.hoods[side], []
            deep = 2.5 if closes and i == len(row) - 1 else 0.0
            for x, (a, s) in zip(STEPS, curve([(WIDE * a, s) for a, s in way], STEPS)):
                a, near = a / WIDE, min(1.0, abs(a / WIDE) / 1.2, abs(last - a / WIDE) / 1.5)
                p = hood.point(a, s)
                p = p + unit(hood.point(min(last, a + 0.1), s) - hood.point(max(0.0, a - 0.1), s)) * wave * k * near * float(smoothstep(0.05, 0.35, x)) * math.sin(2 * math.pi * (s / 0.40 - 0.10 * a))
                up = -sink + (sink + rise) * float(smoothstep(0.0, 0.6, x)) + high * (max(0.0, x - 0.68) / 0.32) ** 1.7 - deep
                path.append((p + hood.normal(p) * up * k) * ((0, 1, 1) if starts[n] in (0, last) else (1, 1, 1)))
            a1 = way[-1][0]
            weight = self._flowing(path, chain(a1, "LR"[side]), start=start, full=1.0, gain=gain(a1) if callable(gain) else gain, reach=0.9, breast=breast)
            out.append(dict(points=path, width=(brim if brim is not None and i in (0, len(row) - 1) else width) * k, weight=weight, stamp=cell + len(locks) - 1 - n, flip=side == 0, v0=v[0], v1=v[1], belly=belly, power=power, blunt=blunt))
            if starts[n] in (0, last):
                out[-1]["bare"] = 0.9  # it lies on both of its neighbours, and its flanks move more than its middle
        facing = lambda p: self.hoods[int(p[0] > 0)].normal(p) if abs(p[0]) > 1e-4 else unit(self.hoods[0].normal(p) + self.hoods[1].normal(p))  # or the locks in the middle lean to the left
        laid = mesh.fleece(out, facing, ts=ts, split=split, ridge=ridge * k, groove=groove * k, over=over * k, under=under * k, edge=(brim or edge) * k, surf=self.surf, gap=gap * k, free=free, **{"comb": 0.6, "swell": 0.15, "tuck": 0.012, "rim": 0.0, "lining": UNDER, **more})
        mine = [dict(laid[row.index((1, n))], cell=cell + len(locks) - 1 - n, split=split, middle="first" if starts[n] == 0 else "last" if starts[n] == last else None) for n in range(len(locks))]
        self.tiers.append(dict(locks=mine, grid=GRID, **(look or {})))

    def _flowing(self, path, chain, breast, **hang):
        """Weights of a lock by its middle line alone, evened out along it: all corners of a row move as one, or a lock
        turns itself inside out where a foreleg is lifted. The free tips beside the breast go with the leg a little, so that they vanish in it."""
        steps = np.linspace(0.0, 1.0, 21)
        line, rows = curve(path, steps), {}
        beside = float(smoothstep(0.07, 0.14, abs(line[-1][0])))

        def below(p, t):
            leg = 0.4 * beside * float(smoothstep(0.35, 0.90, t))
            out = {bone: w * (1.0 - leg) for bone, w in self.coat(p, breast).items()}
            for bone, w in (self.rig.skin(p)[0] if leg > 0.0 else {}).items():
                out[bone] = out.get(bone, 0.0) + w * leg
            jaw = float(self.rig.jaw_share(p)[0])  # the beard goes with the lower jaw like the skin under it
            out = {bone: w * (1.0 - jaw) for bone, w in out.items()}
            out["Jaw"] = out.get("Jaw", 0.0) + jaw
            return out

        def fn(t, p):
            if t not in rows:
                out = {}
                for off, share in ((-0.16, 0.15), (-0.08, 0.22), (0.0, 0.26), (0.08, 0.22), (0.16, 0.15)):
                    x = min(1.0, max(0.0, t + off))
                    q = np.array([np.interp(x, steps, line[:, c]) for c in range(3)])
                    for bone, w in chain_weight(lambda r: below(r, x), chain, 2, **hang)(x, q).items():
                        out[bone] = out.get(bone, 0.0) + share * w
                rows[t] = out
            return rows[t]
        return fn

    def clear_ears(self, mesh, first):
        """Lays hair from the corner `first` on behind the ears where it would fill their cups."""
        a, axis, side, f, k = *self.ear, self.k
        long, wide, deep = np.linalg.norm(axis), EAR_CUP["width"] * k, EAR_CUP["depth"] * k
        for i in range(first, len(mesh.verts)):
            p = np.asarray(mesh.verts[i]) * ((-1.0 if mesh.verts[i][0] < 0 else 1.0), 1.0, 1.0)
            t, u, v = (p - a) @ axis / long**2, (p - a) @ side / wide, (p - a) @ f / deep
            if -0.15 < t < 1.08 and abs(u) < 1.12 and -1.15 < v < 2.5:
                p = p - f * (v + 1.15) * deep
                mesh.verts[i] = p * ((-1.0 if mesh.verts[i][0] < 0 else 1.0), 1.0, 1.0)

    def lining(self, mesh, hood, places, *, rim=0.80, foot=0.66, sink=5.0):
        """Closes the hollow between the rim of the hood and the neck, as seen from behind."""
        rows = [[], []]
        for a in places:
            p, q = hood.point(a, rim), hood.point(a, foot)
            p = p - hood.normal(p) * sink * self.k
            q = np.array(self.surf.skin.find_nearest(Vector(0.6 * p + 0.4 * q))[0][:])
            for row, r, held in zip(rows, (p, q), (self.coat, self.skin)):
                mesh.verts.append(r)
                mesh.proxy.append(unit(p - q))
                mesh.alpha.append(0.0)
                mesh.weights.append(held(r))
                row.append(len(mesh.verts) - 1)
        faces = []
        for i in range(len(places) - 1):
            f = (rows[0][i], rows[0][i + 1], rows[1][i + 1], rows[1][i])
            a, b, c = (mesh.verts[v] for v in f[:3])
            flow = hood.point(places[i], 1.0) - hood.point(places[i], foot)
            v0, v1 = (0.45 + 0.40 * abs((x / 4.0) % 2.0 - 1.0) for x in (i, i + 1))
            uv = tuple(mesh.uv(UNDER[1], u, v) for u, v in ((0.1, v0), (0.1, v1), (0.9, v1), (0.9, v0)))
            if float(np.cross(b - a, c - b) @ flow) < 0:
                f, uv = f[::-1], uv[::-1]
            faces.append((f, uv, False))
        mesh._add_sheet(faces, 0.5, turn=False)


STEPS = (0.0, 0.12, 0.25, 0.38, 0.50, 0.61, 0.71, 0.80, 0.88, 0.95, 1.0)
# Every lock: its way over the hood (place, share), where it begins to taper, how far its tip stands off. The ways are those of
# the hair drawn on the sheet, and the tips lie where it has some.
GOLD_CROWN = (  # a fan from the hairline over the forehead, whose tips stand up and lean outward
    (((0.05, 0.00), (0.10, 0.08), (0.18, 0.16), (0.28, 0.24)), 0.55, 2), (((0.32, 0.00), (0.44, 0.12), (0.60, 0.24), (0.80, 0.345)), 0.60, 2),
    (((0.78, 0.00), (0.92, 0.14), (1.08, 0.28), (1.28, 0.415)), 0.62, 3), (((1.24, 0.00), (1.38, 0.15), (1.58, 0.30), (1.80, 0.445)), 0.64, 8),
    (((1.70, 0.00), (1.84, 0.15), (2.02, 0.31), (2.35, 0.48)), 0.68, 4), (((2.20, 0.00), (2.18, 0.13), (2.30, 0.27), (2.75, 0.46)), 0.70, 2),
    (((2.72, 0.00), (2.66, 0.08), (2.72, 0.17), (2.98, 0.28)), 0.72, 2),
)
GOLD_RING = (  # below the ears, around the cheeks and under the chin
    (((3.05, 0.00), (3.30, 0.12), (3.75, 0.24), (4.30, 0.34), (4.75, 0.42)), 0.72, 2),
    (((3.75, 0.00), (3.95, 0.12), (4.45, 0.24), (5.05, 0.34), (5.45, 0.42)), 0.72, 2), (((4.80, 0.00), (4.95, 0.12), (5.35, 0.24), (5.95, 0.34), (6.40, 0.43)), 0.72, 3),
    (((5.85, 0.00), (5.95, 0.11), (6.25, 0.22), (6.95, 0.33), (7.60, 0.43)), 0.72, 3), (((6.90, 0.00), (7.05, 0.12), (7.45, 0.24), (8.00, 0.35), (8.45, 0.45)), 0.72, 3),
    (((8.10, 0.00), (8.30, 0.14), (8.65, 0.28), (9.05, 0.40), (9.25, 0.50)), 0.72, 3), (((10, 0.00), (10, 0.20), (10, 0.38), (10, 0.55)), 0.74, 8),
)
BROWN = (  # the first four leave the parting on the crest one behind the other and sweep outward
    (((0.05, 0.62), (0.15, 0.72), (0.45, 0.82), (0.90, 0.93)), 0.70, 2), (((0.05, 0.50), (0.20, 0.60), (0.60, 0.71), (1.30, 0.84)), 0.70, 2),
    (((0.05, 0.38), (0.25, 0.50), (0.80, 0.62), (1.65, 0.75)), 0.70, 3), (((0.30, 0.26), (0.50, 0.38), (1.10, 0.52), (2.05, 0.66)), 0.70, 4),
    (((2.60, 0.12), (2.35, 0.23), (2.40, 0.35), (2.95, 0.48)), 0.70, 6), (((3.10, 0.20), (2.75, 0.33), (2.75, 0.48), (3.20, 0.64)), 0.72, 8),
    (((3.50, 0.22), (3.20, 0.36), (3.20, 0.52), (3.35, 0.67), (3.60, 0.82)), 0.74, 9), (((4.05, 0.24), (4.20, 0.36), (4.50, 0.49), (4.60, 0.62), (4.65, 0.75)), 0.74, 2),
    (((4.75, 0.25), (4.95, 0.35), (5.45, 0.45), (5.80, 0.53), (6.05, 0.61)), 0.74, 2), (((5.50, 0.27), (5.90, 0.38), (6.45, 0.50), (6.80, 0.61), (6.95, 0.71)), 0.74, 2),
    (((6.50, 0.28), (7.05, 0.40), (7.60, 0.52), (7.85, 0.62), (7.95, 0.72)), 0.74, 3), (((7.80, 0.28), (8.25, 0.41), (8.65, 0.55), (8.95, 0.70)), 0.74, 4),
    (((10, 0.25), (10, 0.43), (10, 0.62), (10, 0.80)), 0.76, 9),
)
DARK_RIM = (  # the hem over withers, shoulders and breast; its tips bend back like claws
    (((0, 0.10), (0, 0.40), (0, 0.70), (0, 0.97)), 0.80, 2), (((0.45, 0.48), (0.90, 0.64), (1.02, 0.79), (0.85, 0.92), (0.48, 1.03)), 0.66, 4),
    (((1.25, 0.46), (1.72, 0.62), (1.88, 0.77), (1.66, 0.90), (1.20, 1.00)), 0.64, 4), (((2.05, 0.46), (2.40, 0.62), (2.46, 0.76), (2.32, 0.88), (1.98, 0.99)), 0.64, 4),
    (((2.85, 0.46), (2.98, 0.62), (2.98, 0.78), (3.12, 0.91), (2.98, 1.035)), 0.66, 4), (((3.60, 0.46), (3.72, 0.62), (3.78, 0.78), (4.02, 0.91), (4.00, 1.03)), 0.66, 4),
    (((4.35, 0.46), (4.55, 0.60), (4.88, 0.74), (5.10, 0.87), (4.98, 1.00)), 0.72, 4), (((5.20, 0.46), (5.52, 0.60), (5.90, 0.75), (6.15, 0.90), (6.05, 1.05)), 0.78, 4),
    (((6.10, 0.46), (6.56, 0.60), (6.98, 0.75), (7.22, 0.91), (7.20, 1.05)), 0.82, 4), (((7.15, 0.46), (7.60, 0.62), (7.98, 0.79), (8.20, 0.92), (8.22, 1.03)), 0.85, 4),
    (((8.50, 0.46), (8.75, 0.62), (9.00, 0.80), (9.12, 1.00)), 0.86, 4), (((10, 0.46), (10, 0.64), (10, 0.84), (10, 1.06)), 0.86, 5),
)


CREST = (  # tips that stand up over the forehead and along the parting: upper edge and lower edge, which end in the same tip, and the place of the hood whose colour they take on
    (((353.0, 314, 2.5), (350.6, 305.5, 3), (351.5, 297.5, 5), (353.0, 291.8, 7), (354.7, 287, 9.5)), ((355.5, 315, 4.5), (356.6, 306.5, 7.2), (356.6, 298.5, 8.5), (356, 293, 9.2)), 0.3),
    (((361, 290, 3.5), (368, 284.3, 8), (372.8, 279.6, 14), (375.6, 275.6, 19), (377.8, 271.8, 23.5)), ((367, 293.5, 15), (374, 286.5, 17.5), (376.6, 282, 18.5), (377.6, 277.5, 20.8)), None),
    (((378, 284, 3), (390, 279.2, 7), (401, 278.2, 13.5), (406.3, 276.2, 17.5), (410.5, 272.3, 21.5)), ((388, 289.5, 14.5), (400, 284.6, 16), (406, 281.6, 17.2), (408.8, 277.5, 19.2)), None),
    (((405, 283.2, 16), (415, 282.8, 25), (421, 283.6, 32), (425, 283.8, 37), (429, 283, 41.5)), ((408, 291, 28), (417, 288.6, 32), (421.5, 286.7, 35.5), (425.3, 285.2, 38.5)), None),
    (((424, 289.5, 4), (436, 293.5, 10), (446, 299.2, 17), (452.5, 299.8, 21.5), (457.5, 298, 25.5)), ((430, 301, 22), (441, 304.8, 23), (448.5, 305.2, 23.5), (453.2, 302.3, 24)), 0.7),
    (((450, 308, 5), (460, 318, 11), (467.5, 326.5, 16), (472.5, 328.8, 20), (477, 328, 23.5)), ((450, 323, 23), (461, 331.3, 24), (468.5, 332.3, 23.5), (473, 331, 23.3)), 0.7),
    (((466, 332.5, 5), (473, 337.5, 10), (477.5, 341.3, 14), (481.5, 343.2, 18)), ((466, 343.5, 22), (473, 344.8, 21), (477.5, 344.4, 19.5)), 0.7),
    (((474, 344, 5), (480.5, 348.5, 9.5), (484.5, 351.6, 13), (488.5, 353.2, 17)), ((473.5, 355, 22), (480.5, 356.4, 21), (484.5, 355.2, 19)), 0.7),
)
PARTING = (  # the one tip in the middle, between the second pair: both its edges; it leans to his left
    ((362, 293.0, 7), (366, 287.2, 8), (369.5, 282.6, 6), (372, 279.0, 1.5), (374.5, 275.2, -5.5)), ((362, 293.0, -7), (366, 287.4, -8.5), (369.5, 283.2, -9.5), (372, 279.8, -8)),
)
EAR_FUR = (  # light strands from the front edge of the ear into its cup: where each begins, and the hem of hollows and tips by turns
    ((378.8, 307.0, 22.5), (381.0, 308.0, 31.5)), ((377.4, 308.8, 23.0), (386.5, 308.8, 40.5)), ((376.3, 310.6, 23.5), (381.6, 310.8, 34.0)),
    ((375.5, 312.6, 24.2), (391.2, 313.4, 47.5)), ((375.0, 314.8, 24.8), (382.4, 315.0, 36.0)), ((374.8, 317.2, 25.5), (388.4, 317.4, 44.0)),
    ((375.1, 319.4, 26.3), (383.4, 318.8, 38.0)), ((375.8, 321.4, 27.0), (392.2, 321.8, 48.8)), ((377.1, 323.6, 27.8), (385.2, 322.6, 40.0)),
    ((378.4, 325.6, 28.5), (393.0, 326.6, 49.2)), ((379.8, 327.6, 29.3), (388.0, 327.0, 43.0)),
)
ELBOW = (  # locks behind the elbow, each over the next one: root, tip, half width, how far the tip bends out
    ((477.5, 486.0, 58.0), (490.6, 504.0, 59.5), 3.6, 2.8), ((473.2, 494.5, 54.5), (490.6, 510.0, 60.5), 4.6, 2.0), ((472.2, 501.0, 52.5), (490.6, 516.0, 61.5), 5.0, 1.6),
    ((472.0, 506.5, 52.0), (491.8, 522.8, 61.5), 5.4, 2.0), ((472.4, 511.5, 51.0), (486.8, 526.0, 57.5), 4.8, 1.4), ((473.0, 517.0, 48.5), (483.0, 531.0, 53.0), 4.2, 1.0),
)
TUFT = (  # end of the tail: upper edge, lower edge, half width across
    (707.5, 543.4, 707.5, 550.4, 3.4), (715.0, 536.8, 715.0, 556.5, 9.8), (722.5, 533.5, 723.0, 560.5, 13.2), (732.0, 530.0, 733.0, 562.6, 15.0),
    (742.0, 531.5, 744.0, 559.5, 13.5), (751.0, 532.6, 755.0, 551.0, 9.5), (758.0, 528.4, 762.0, 537.5, 5.0), (763.0, 520.5, 763.0, 520.5, 0.0),
)
FLICKS = (  # small tips that leave its surface: angle from the upper edge, begin and end of the way to the tip, how far they stand off, half width
    (0, 0.05, 0.32, 3.6, 4.6), (0, 0.38, 0.72, 5.0, 5.0), (180, 0.05, 0.34, 3.8, 4.8), (180, 0.44, 0.76, 4.8, 5.0), (180, 0.66, 0.93, 3.8, 4.0),
    (48, 0.26, 0.70, 5.2, 5.6), (-48, 0.32, 0.76, 5.2, 5.6), (100, 0.36, 0.80, 5.0, 5.6), (-100, 0.24, 0.68, 5.0, 5.6),
)


def tail_tuft(c, mesh, chains, *, rings=12, sides=14):
    """Flame at the end of the tail. Its whole side, from the upper to the lower edge, is one drawing, which its small tips share."""
    k, at, cell = c.k, c.t.at, TUFT_CELL
    rows = np.array([(*at((ox + ix) / 2, (oy + iy) / 2), *(0.5 * (at(ox, oy) - at(ix, iy))), half * k) for ox, oy, ix, iy, half in TUFT])
    chains.append(("TailDyn", "Tail_07", [tuple(p) for p in curve(rows[:, :3], (0.14, 0.52, 0.94))]))
    follow = chain_weight(lambda p: {"Tail_07": 1.0}, "TailDyn", 2, start=0.15, full=0.90, gain=0.40)  # more, and the flame curls up into a ball in the gallop
    share = np.linspace(0.0, 1.0, 101)
    fine = curve(rows, share)

    def on(t, angle, lift=0.0):
        """Point on the surface and the direction that looks away from it there."""
        row = np.array([np.interp(t, share, fine[:, j]) for j in range(7)])
        d, w, a, b = row[3:6], row[6], math.cos(angle), math.sin(angle)
        out = unit(d * a / max(1e-9, float(d @ d)) + np.array([b / max(1e-9, w), 0.0, 0.0]))
        return row[:3] + d * a + np.array([w * b, 0.0, 0.0]) + out * lift, out

    def put(t, angle, lift, alpha):
        p, out = on(t, angle, lift)
        mesh.verts.append(p)
        mesh.proxy.append(out)
        mesh.alpha.append(alpha)
        mesh.weights.append(follow(t, p))
        return len(mesh.verts) - 1

    def uv(t, angle):
        return mesh.uv(cell, abs((angle + math.pi) % (2 * math.pi) - math.pi) / math.pi, 0.02 + 0.96 * t)

    ts, turn = np.linspace(0.0, 1.0, rings) ** 0.9, [2 * math.pi * j / sides for j in range(sides)]
    body = [[put(t, a, 0.0, 0.0 if i == 0 else 0.82) for a in turn] for i, t in enumerate(ts[:-1])]
    tip, new = put(1.0, 0.0, 0.0, 0.82), []
    for i in range(rings - 1):
        for j in range(sides):
            j2, a, b = (j + 1) % sides, turn[j], turn[j] + 2 * math.pi / sides
            a, b = (a - 2 * math.pi, b - 2 * math.pi) if j >= sides // 2 else (a, b)
            if i < rings - 2:
                new.append(((body[i][j], body[i][j2], body[i + 1][j2], body[i + 1][j]), (uv(ts[i], a), uv(ts[i], b), uv(ts[i + 1], b), uv(ts[i + 1], a))))
            else:
                new.append(((body[i][j], body[i][j2], tip), (uv(ts[i], a), uv(ts[i], b), uv(1.0, 0.5 * (a + b)))))
    for j in range(1, sides - 1):
        new.append(((body[0][0], body[0][j + 1], body[0][j]), (uv(0.0, 0.5),) * 3))
    mesh._add_closed(new, 0.75)
    for angle, t0, t1, off, half in FLICKS:
        angle, steps, new = math.radians(angle), (0.0, 0.30, 0.58, 0.80, 1.0), []
        ring = []
        for i, x in enumerate(steps):
            t, lift = t0 + (t1 - t0) * x, (-2.6 + 3.2 * float(smoothstep(0.0, 0.3, x)) + off * x**1.7) * k
            middle, _ = on(t, angle)
            if x == 1.0:
                ring.append((t, angle, put(t, angle, lift, 0.55)))
                continue
            wide = half * (0.55 + 0.45 * float(smoothstep(0.0, 0.3, x))) * (1.0 - x**2.2) * k
            bow = wide / max(4.0 * k, float(np.linalg.norm(on(t, angle + 0.5)[0] - on(t, angle - 0.5)[0])))  # the angle that is as wide as that
            ring.append([(t, angle + q, put(t, angle + q, lift - (1.0 * k if q else -1.2 * k * (1.0 - x)), 0.55 if i and not q else 0.0)) for q in (-bow, 0.0, bow)])
        for a, b in zip(ring[:-1], ring[1:]):
            last = not isinstance(b, list)
            for m, n in ((0, 1), (1, 2), (2, 0)):
                corners = (a[m], a[n], b) if last else (a[m], a[n], b[n], b[m])
                new.append((tuple(q[2] for q in corners), tuple(uv(q[0], q[1]) if n else mesh.uv(UNDER[0], 0.5, 0.75) for q in corners)))
        new.append(((ring[0][0][2], ring[0][2][2], ring[0][1][2]), (uv(t0, angle),) * 3))
        mesh._add_closed(new, 0.75, [n % 3 == 2 and n < 12 for n in range(len(new))])
    mesh.locks += 1


def elbow_fur(c, mesh, side):
    """Dark locks that grow from the back of the elbow and hang over each other. A sheet below them closes the gaps that open
    between them when the leg reaches out. From the side they show the drawing."""
    k, first, new, below = c.k, len(mesh.verts), [], []

    def put(p, out, alpha, weights):
        mesh.verts.append(p)
        mesh.proxy.append(out)
        mesh.alpha.append(alpha)
        mesh.weights.append(dict(weights))
        return len(mesh.verts) - 1

    for root, tip, half, bend in ELBOW:
        foot, end = c.free((root, tip), side)
        foot, N = (np.array(q) for q in c.surf.skin.find_nearest(Vector(foot))[:2])
        weights, bow = c.rig.skin(foot)[0], 0.55 * foot + 0.45 * end + np.array((0.3 * side, 0.6, -0.8)) * bend * k
        base, last, line = len(mesh.verts), len(mesh.verts) + 10, []
        for t, wide, high in zip((0.0, 0.32, 0.60, 0.84, 1.0), (0.0, 0.85, 0.95, 0.42, 0.0), (-0.3, 1.2, 1.6, 0.9, 0.0)):
            p, flow = foot * (1 - t) ** 2 + bow * 2 * t * (1 - t) + end * t * t, (bow - foot) * (1 - t) + (end - bow) * t
            out = unit(N * (1 - t) + unit((0.90 * side, -0.35, 0.25)) * t)
            across = unit(np.cross(out, flow)) * half * wide * k * side
            for q in (p + across, p + out * high * k, p - across) if wide else (p + out * high * k,):
                put(q, out, 0.7 * min(1.0, 2.0 * t), weights)
            line.append((p - out * 0.3 * k, out, weights))
        new.append([((base, base + 1 + y, base + 1 + x), x == 2) for x, y in ((0, 1), (1, 2), (2, 0))])
        new[-1] += [((a + x, a + y, a + y + 3, a + x + 3) if a + 3 < last else (a + x, a + y, last), x == 2) for a in range(base + 1, last, 3) for x, y in ((0, 1), (1, 2), (2, 0))]
        below.append(line[:3])
    below = [[put(p, out, 0.0, weights) for p, out, weights in line] for line in below]
    window = _window(c, c.t.pixel(np.array(mesh.verts[first:])))
    at = _seen(c, mesh, FUR, window)
    for faces in new:
        mesh._add_closed([(f, tuple(at(v) for v in f)) for f, _ in faces], 0.7, [under for _, under in faces])
    sheet = [(a[i], b[i], b[i + 1], a[i + 1]) for a, b in zip(below[:-1], below[1:]) for i in (0, 1)]
    mesh._add_sheet([(f, tuple(at(v) for v in f), False) for f in sheet], 0.7)
    mesh.locks += len(ELBOW)
    return paint.ELBOW, window, None, 96.0


def _window(c, points):
    """The part of the side view that these points span, with a little room around it: a picture of its own in one cell."""
    q = np.asarray(points, float)
    return (*(q[:, :2].min(axis=0) - 1.5), *(q[:, :2].max(axis=0) + 1.5))


def _seen(c, mesh, cell, window):
    """Places in the picture of a cell that shows this part of the side view: everything there carries the drawing from the side."""
    x0, y0, x1, y1 = window
    return lambda i: (lambda q: mesh.uv(cell, (q[0] - x0) / (x1 - x0), (q[1] - y0) / (y1 - y0)))(c.t.pixel(mesh.verts[i][None])[0])


def crest(c, mesh):
    """Tips that stand up on both sides of the parting. Each is a flat lock that leans outward, with its root in the hair below,
    which it moves with."""
    k, near, windows = c.k, kdtree.KDTree(len(mesh.verts)), []
    for i, p in enumerate(mesh.verts):
        near.insert(Vector(p), i)
    near.balance()
    for n, (upper, lower, like) in enumerate(CREST):
        windows.append(("side", _window(c, upper + lower), like))
        at = _seen(c, mesh, HOOK + n, windows[-1][1])
        for side in (LEFT, RIGHT, 0) if n == 1 else (LEFT, RIGHT):
            high, low = (c.free(upper, side), np.vstack([c.free(lower, side), c.free(upper[-1:], side)])) if side else (c.free(PARTING[0]), c.free(PARTING[1] + PARTING[0][-1:]))
            middle, base, last = 0.5 * (high + low), len(mesh.verts), len(high) - 1
            out = unit((0.45 * side, 0.85, 0.25)) if n == 0 or not side else None
            held = [dict(mesh.weights[near.find(Vector(p))[1]]) if n else {"Head": 1.0} for p in middle[: last - 1]]
            for i in range(last + 1):
                N = out if out is not None else c.hoods[int(side > 0)].normal(middle[i])
                ridge = middle[i] + N * (3.0, 3.0, 2.6, 1.8, 0.0)[i + 4 - last] * k
                for p in (high[i], ridge, low[i]) if i < last else (high[i],):
                    mesh.verts.append(p)
                    mesh.proxy.append(N)
                    mesh.alpha.append((0.0, 0.4, 0.7)[min(i, 2)])
                    mesh.weights.append(dict(held[min(i, last - 2)]))
            new, under, like_it = [], [], base if side else base - 3 * last - 1  # the one in the middle has the drawing of its neighbour
            for i in range(last):
                for x, y in ((0, 1), (1, 2), (2, 0)):
                    a, b = base + 3 * i + x, base + 3 * i + y
                    f = (a, b, b + 3, a + 3) if i < last - 1 else (a, b, base + 3 * last)
                    new.append((f, tuple(at(like_it + v - base) for v in f)))
                    under.append(y == 0)
            mesh._add_closed(new + [((base, base + 2, base + 1), tuple(at(like_it + v) for v in (0, 2, 1)))], 0.7, under + [True], [False] * len(new) + [True])
    mesh.locks += 2 * len(CREST) + 1
    return windows


def ear_fur(c, mesh, side):
    """Light fur that grows from the front edge of the ear across its cup, as one piece whose hem ends in bent tips."""
    tag, k, rows = "LR"[side > 0], c.k, []
    root, hem = (c.free([row[j] for row in EAR_FUR], side) for j in (0, 1))
    window, N = _window(c, [q for row in EAR_FUR for q in row]), unit((0.5 * side, 0.85, 0.15))
    many = len(EAR_FUR)
    root, straight = (np.array([np.interp(np.arange(2 * many - 1) / 2.0, np.arange(many), p[:, j]) for j in range(3)]).T for p in (root, hem))
    hem = straight.copy()
    for i in range(2, 2 * many - 1, 4):  # a tip with its two hollows: its flanks lie closer together than straight ones, and it hangs a little
        a, b, tip = straight[i - 2], straight[i + 2], straight[i]
        middle = 0.5 * (0.5 * (a + b) + tip) + unit(b - a) * 0.5 * k
        for j in (i - 1, i + 1):
            hem[j] = middle + 0.55 * (straight[j] - 0.5 * (0.5 * (a + b) + tip))
    for points, alpha, x in ((root, 0.0, 0.1), (0.5 * (root + straight) + N * 2.4 * k, 0.0, 0.5), (hem, 0.0, 0.9)):
        rows.append(range(len(mesh.verts), len(mesh.verts) + len(points)))
        for p in points:
            mesh.verts.append(p)
            mesh.proxy.append(N)
            mesh.alpha.append(alpha)
            mesh.weights.append({"Head": 1.0 - x, f"Ear_{tag}": x})
    at, faces = _seen(c, mesh, EAR, window), []
    for a, b in zip(rows[:-1], rows[1:]):
        for i in range(len(hem) - 1):
            f = (a[i], a[i + 1], b[i + 1], b[i])
            faces.append((f, tuple(at(v) for v in f), False))
    mesh._add_sheet(faces, 0.7)
    mesh.locks += 1
    return window


LOOKS = {  # for the painter: which tier comes first, the shadow of the one above, the ink along free edges
    "crown": dict(order=0, under=0.0, ink=0.4),
    "ring": dict(order=1, under=4.0, ink=0.3),
    "amber": dict(order=2, under=8.0, ink=0.15),
    "dark": dict(order=3, under=10.0, ink=0.5),
}


def lion(c):
    mane, chains = HairMesh(*GRID), []
    mane.lit = 0.05
    line = lambda pts, side=1: [tuple(p) for p in c.free(pts, side)]
    chains.append(("ManeDynCrown", "Head", line(((392, 284, 0), (424, 288, 0), (452, 303, 0)))))
    chains.append(("ManeDynBrisket", "Chest", line(((384, 455, 0), (394, 485, 0), (411, 514, 0)))))
    for side, tag in ((LEFT, "L"), (RIGHT, "R")):
        chains.append((f"ManeDynCheek_{tag}", "Head", line(((394, 372, 50), (396, 402, 52), (390, 432, 44)), side)))
        chains.append((f"ManeDynSideA_{tag}", "Neck_03", line(((420, 350, 60), (432, 380, 70), (434, 412, 70)), side)))
        chains.append((f"ManeDynSideB_{tag}", "Neck_01", line(((446, 366, 66), (454, 390, 66), (458, 414, 61)), side)))
        chains.append((f"ManeDynSideC_{tag}", "Neck_01", line(((446, 308, 20), (466, 336, 24), (480, 366, 25)), side)))
    calm = lambda a: 0.30 if a < 3.2 else 0.55  # less wind in the locks before the saddle and her hands
    places = np.linspace(0.0, 8.8, 15)
    for hood in c.hoods:
        for part in (places[:9], places[11:]):  # the breast strap passes between them
            c.lining(mane, hood, part)
    first = len(mane.alpha)
    c.tier(mane, DARK_RIM, cell=DARK, chain=lambda a, tag: "ManeDynCrown" if a == 0 else f"ManeDynSideC_{tag}" if a < 2.0 else f"ManeDynSideB_{tag}" if a < 5.0 else "ManeDynBrisket", brim=10.0, sink=5.5, rise=1.0, gap=3.0, ts=HEM, split=5, gain=calm, bare=0.66, look=LOOKS["dark"])
    mane.alpha[first:] = [0.0] * (len(mane.alpha) - first)  # no ink line: it would cover these locks where the pounce shows them from inside
    c.tier(mane, BROWN, cell=AMBER, chain=lambda a, tag: f"ManeDynSideC_{tag}" if a < 2.0 else f"ManeDynSideA_{tag}" if a < 6.0 else "ManeDynBrisket", brim=7.5, rise=4.0, split=4, gain=calm, breast=(0.18, 0.0), bare=0.66, look=LOOKS["amber"])
    c.clear_ears(mane, first)
    c.tier(mane, GOLD_RING, cell=RING, chain=lambda a, tag: f"ManeDynCheek_{tag}" if a < 10 else "ManeDynBrisket", rise=5.0, gap=0.5, free=0.25, breast=None, split=4, bare=0.66, look=LOOKS["ring"])
    crown = len(mane.verts)
    c.tier(mane, GOLD_CROWN, cell=CROWN, chain=lambda a, tag: "ManeDynCrown", sink=1.0, rise=4.0, gap=0.5, edge=3.0, width=5.0, gain=0.25, split=4, bare=0.6, lining=(CROWN + 2, CROWN + 3, CROWN + 4), look=LOOKS["crown"])
    c.clear_ears(mane, crown)
    c.windows = {HOOK + n: what for n, what in enumerate(crest(c, mane))}
    for side in (LEFT, RIGHT):
        c.windows[EAR] = ("ear", ear_fur(c, mane, side))
        c.windows[FUR] = elbow_fur(c, mane, side)
    tail_tuft(c, mane, chains)
    return chains, {"Mount_Mane": mane}


def draw(path, c):
    """Picture of this hair, painted on the finished locks."""
    paint.paint(path, c, [(TUFT_CELL, paint.tuft(TUFT))] + [(cell, paint.under) for cell in UNDER] + [(cell, paint.seen(*what)) for cell, what in c.windows.items()])
