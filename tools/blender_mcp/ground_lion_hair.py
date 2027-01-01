"""Mane, elbow tufts and tail tuft of the lion, after its approved sheet. Points are pixels of that sheet: side view, height
and distance from the middle.

The mane is one smooth hood around the neck, given by lines along which its hair flows, from the hairline around the face to
the rim on withers, shoulders and chest. Three tiers of locks lie on it like shingles: a golden one with the crown and the
ring around the face, a brown and a dark one. The locks of a tier hang together at first and end in tips of their own.
"""
import math

import numpy as np
from mathutils import Vector, kdtree

from ground_hair import DEEP, OVER, TAIL, UNDER, HairMesh, _save, chain_weight, curve, smoothstep, unit

LEFT, RIGHT = -1, 1
CROWN, RING, AMBER = (0, 1, 14), (2, 3, 4), (9, 10, 15)

HOOD = (  # from the parting on the crown (0) over the ear (3) and the cheek (6) down to the middle of the throat (10)
    ((354, 318, 0), (357, 299, 0), (372, 285, 0), (398, 281, 0), (424, 286, 0), (448, 299, 0), (467, 324, 0), (479, 348, 0), (485, 368, 0)),
    ((360, 315, 10), (367, 294, 18), (385, 283, 23), (409, 281, 25), (432, 290, 29), (452, 308, 32), (468, 335, 34), (479, 359, 35), (486, 382, 35)),
    ((367, 312, 19), (379, 297, 31), (396, 293, 34), (416, 298, 35), (434, 310, 42), (449, 330, 49), (461, 356, 52), (469, 380, 52), (474, 401, 50)),
    ((371, 315, 25), (384, 312, 35), (400, 315, 42), (416, 323, 50), (430, 338, 57), (441, 360, 63), (449, 382, 64), (456, 404, 62), (459, 421, 58)),
    ((375, 323, 32), (388, 333, 42), (402, 344, 50), (414, 358, 58), (424, 377, 65), (432, 397, 68), (437, 418, 68), (439, 433, 65), (439, 446, 61)),
    ((380, 336, 38), (392, 349, 46), (403, 366, 53), (411, 386, 58), (416, 407, 62), (420, 428, 62), (423, 448, 59), (425, 466, 52), (427, 483, 43)),
    ((380.5, 353, 39.5), (391, 368, 47), (398, 388, 52), (402, 410, 54), (405, 431, 53), (409, 452, 49), (414, 471, 43), (419, 488, 36), (424, 503, 29)),
    ((373, 371, 36.5), (382, 387, 44), (388, 407, 47), (390, 428, 46), (394, 449, 42), (400, 470, 37), (407, 490, 30), (414, 507, 23), (422, 522, 15)),
    ((365, 383.5, 27.5), (373, 401, 34), (378, 421, 35), (380, 443, 31), (384, 465, 27), (390, 486, 22), (397, 504, 17), (404, 518, 12), (412, 530, 8)),
    ((359.5, 392.5, 16), (361, 409, 20), (363, 428, 19), (366, 447, 16), (371, 466, 13), (378, 486, 11), (387, 505, 8), (397, 521, 6), (410, 535, 4)),
    ((354.5, 399.5, 0), (354, 416, 0), (356, 433, 0), (361, 451, 0), (367, 469, 0), (375, 489, 0), (385, 507, 0), (396, 523, 0), (410, 538, 0)),
)


FACE = 0.7  # how much the ring around the face follows the head instead of the neck
BLADE = 0.6  # how much of what the shoulder blades would move stays on the breast
ROWS = (0.0, 0.17, 0.34, 0.50, 0.62, 0.74, 0.85, 0.94, 1.0)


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
        x, y = np.clip(a / (self.count - 1.0), 0, 1) * (g.shape[0] - 1), np.clip(s, 0, 1) * (g.shape[1] - 1)
        i, j = min(int(x), g.shape[0] - 2), min(int(y), g.shape[1] - 2)
        u, v = x - i, y - j
        return (g[i, j] * (1 - u) + g[i + 1, j] * u) * (1 - v) + (g[i, j + 1] * (1 - u) + g[i + 1, j + 1] * u) * v

    def normal(self, p):
        out = np.zeros(3)
        for _, i, d in self.tree.find_n(Vector(p), 6):
            out += self.normals[i] / (d + 0.004)
        return unit(out)


class LionComb:
    def __init__(self, t, rig, surf):
        self.t, self.rig, self.k = t, rig, t.k
        self.surf = surf.earless()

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

    def tier(self, mesh, hoods, locks, *, cells, chain, over=2.2, under=1.8, ridge=5.0, groove=2.4, edge=6.0, width=7.0, brim=None, sink=3.0, rise=3.0, flick=4.0, gap=2.0, free=0.2, start=0.40, gain=0.55, power=1.15, blunt=1.35, ease=1.4, v=(0.02, 0.98), ts=ROWS, split=3, breast=(0.06, -0.10), **more):
        """Neighbouring locks (place and share of the way to the rim at the root, the same at the tip, how far the lock bows to
        the crown, how far it swings to both sides, how far its tip flicks back to the crown, where it begins to taper, how far
        the tip stands off). They begin `sink` below the hood and end `rise` above it. The table holds the right side and the
        locks in the middle; the tier runs over the middle of throat or crest as one piece. With `brim`, the half width of its
        first lock on the free side, it is a ring that ends under that lock."""
        k, out = self.k, []
        last = hoods[0].count - 1
        row = [(1, lock) for lock in locks]
        other = [(0, lock) for lock in reversed(locks) if 0 < lock[0] < last]
        closes = brim is not None and locks[0][0] == 0
        if closes:
            other.append((0, locks[0]))
        for i, (side, (a0, s0, a1, s1, bow, swing, hook, belly, curl)) in enumerate(row + other if locks[-1][0] == last else other + row):
            hood, path, deep = hoods[side], [], 2.5 if closes and i == len(row) + len(other) - 1 else 0.0
            for x in (0.0, 0.12, 0.25, 0.38, 0.50, 0.62, 0.75, 0.88, 1.0):
                end = max(0.0, x - 0.62) / 0.38
                p = hood.point(a0 + (a1 - a0) * x**ease - bow * math.sin(math.pi * x) + swing * math.sin(2 * math.pi * x) - hook * end**2, s0 + (s1 - s0) * x)
                up = -sink + (sink + rise) * float(smoothstep(0.0, 0.7, x)) + (flick + curl) * end**1.5 - deep
                path.append((p + hood.normal(p) * up * k) * ((0, 1, 1) if a0 in (0, last) else (1, 1, 1)))
            weight = self._flowing(path, chain(a1, "LR"[side]), start=start, full=1.0, gain=gain(a1) if callable(gain) else gain, reach=0.9, breast=breast)
            stamp = cells(a1) if callable(cells) else cells
            out.append(dict(points=path, width=(brim if brim is not None and i in (0, len(row) + len(other) - 1) else width) * k, weight=weight, stamp=stamp[i % len(stamp)], v0=v[0], v1=v[1], belly=belly, power=power, blunt=blunt))
        facing = lambda p: hoods[int(p[0] > 0)].normal(p) if abs(p[0]) > 1e-4 else unit(hoods[0].normal(p) + hoods[1].normal(p))  # or the locks in the middle lean to the left
        mesh.fleece(out, facing, ts=ts, split=split, ridge=ridge * k, groove=groove * k, over=over * k, under=under * k, edge=(brim or edge) * k, surf=self.surf, gap=gap * k, free=free, **{"comb": 0.6, "swell": 0.15, "tuck": 0.002, **more})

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
            uv = tuple(mesh.uv(DEEP[1], u, v) for u, v in ((0.1, v0), (0.1, v1), (0.9, v1), (0.9, v0)))
            if float(np.cross(b - a, c - b) @ flow) < 0:
                f, uv = f[::-1], uv[::-1]
            faces.append((f, uv, False))
        mesh._add_sheet(faces, 0.5, turn=False)


GOLD_CROWN = (  # root: place, share; tip: place, share; bow, swing, hook of the tip, belly, how far the tip stands off
    (0.12, 0.00, 0.34, 0.55, 0.00, 0.00, 0.10, 0.66, 0), (0.42, 0.00, 0.72, 0.27, 0.00, 0.00, 0.00, 0.60, 6), (0.80, 0.00, 1.15, 0.53, 0.00, 0.06, 0.25, 0.64, 5), (1.25, 0.00, 1.75, 0.63, 0.05, 0.08, 0.30, 0.64, 5),
    (1.85, 0.00, 2.35, 0.53, 0.05, 0.08, 0.25, 0.62, 4), (2.45, 0.00, 2.90, 0.61, 0.08, 0.08, 0.20, 0.60, 2))
GOLD_RING = (
    (3.80, 0.00, 4.25, 0.38, 0.10, 0.08, 0.15, 0.58, 0), (4.60, 0.00, 5.35, 0.47, 0.15, 0.14, 0.25, 0.62, 1), (5.50, 0.00, 6.60, 0.42, 0.15, 0.14, 0.25, 0.58, 0), (6.45, 0.00, 7.70, 0.43, 0.20, 0.16, 0.20, 0.62, 0),
    (7.50, 0.00, 8.75, 0.39, 0.20, 0.12, 0.05, 0.60, 0), (8.65, 0.00, 9.50, 0.45, 0.10, 0.05, 0.00, 0.62, 0), (10, 0.00, 10, 0.50, 0.00, 0.00, 0.00, 0.62, 0))
BROWN = (
    (0.30, 0.42, 0.80, 0.90, 0.00, 0.04, 0.25, 0.64, 1), (0.35, 0.28, 1.60, 0.74, 0.00, 0.10, 0.35, 0.64, -3), (0.55, 0.17, 2.35, 0.84, 0.00, 0.14, 0.35, 0.66, -1), (1.45, 0.15, 3.05, 0.77, 0.08, 0.16, 0.35, 0.64, 2),
    (2.40, 0.18, 3.80, 0.86, 0.10, 0.18, 0.35, 0.64, 6), (3.35, 0.20, 4.65, 0.72, 0.15, 0.18, 0.30, 0.62, 6), (4.35, 0.20, 5.50, 0.64, 0.20, 0.18, 0.25, 0.64, 4), (5.40, 0.20, 6.55, 0.52, 0.25, 0.16, 0.15, 0.62, 1),
    (6.65, 0.20, 7.80, 0.54, 0.20, 0.10, 0.05, 0.62, 0), (8.15, 0.20, 9.00, 0.58, 0.10, 0.05, 0.00, 0.64, 0), (10, 0.20, 10, 0.64, 0.00, 0.00, 0.00, 0.64, 0))
DARK = (
    (0, 0.34, 0, 0.94, 0.00, 0.00, 0.00, 0.78, -3), (0.45, 0.54, 0.95, 1.04, 0.00, 0.02, 0.20, 0.76, 1), (0.55, 0.40, 1.80, 0.86, 0.00, 0.08, 0.30, 0.76, -2), (1.25, 0.34, 2.65, 0.95, 0.05, 0.12, 0.30, 0.76, -1),
    (2.25, 0.34, 3.50, 0.98, 0.10, 0.14, 0.30, 0.74, 3), (3.25, 0.34, 4.40, 1.02, 0.15, 0.14, 0.25, 0.72, 3), (4.30, 0.34, 5.35, 0.95, 0.20, 0.14, 0.15, 0.72, 2), (5.45, 0.34, 6.45, 1.00, 0.20, 0.12, 0.10, 0.74, 1),
    (6.70, 0.34, 7.70, 0.94, 0.20, 0.08, 0.05, 0.74, 0), (8.10, 0.34, 8.95, 0.99, 0.10, 0.04, 0.00, 0.76, 0), (10, 0.34, 10, 1.00, 0.00, 0.00, 0.00, 0.76, 0))


CREST = (  # small tips that break the outline of the crest: place and share of root and tip, how far the tip stands off, half width, cell
    (0.50, 0.25, 0.55, 0.43, 16.0, 5.6, 2), (0.80, 0.39, 0.95, 0.56, 18.0, 6.0, 0), (0.45, 0.53, 0.60, 0.69, 17.0, 6.0, 5),
    (0.70, 0.64, 0.80, 0.76, 11.0, 5.8, 6), (0.50, 0.74, 0.62, 0.86, 12.0, 5.2, 7),
)
EAR_TUFTS = (  # from the front edge of the ear into its cup
    (4.6, ((374, 312, 27), (381, 308, 35), (388, 307, 42), (393, 308, 49))),
    (5.0, ((375, 318, 30), (382, 315, 37), (389, 316, 43), (394, 318, 50))),
    (4.6, ((377, 325, 33), (384, 323, 39), (390, 325, 44), (394, 328, 49))),
)
ELBOW = (  # tuft behind the elbow: where its strands leave the leg, and its jagged hem of hollows and tips by turns
    ((478.5, 486.5, 55.0), (480.0, 488.0, 55.0)), ((479.0, 491.0, 51.5), (493.0, 504.8, 50.5)),
    ((478.5, 494.0, 50.0), (487.0, 504.0, 51.0)), ((478.0, 497.0, 48.5), (491.0, 509.0, 48.5)),
    ((477.5, 500.0, 47.5), (487.4, 510.8, 49.0)), ((477.0, 503.0, 46.5), (490.4, 514.0, 47.0)),
    ((476.3, 506.0, 46.0), (485.8, 513.6, 48.0)), ((475.8, 509.0, 45.0), (492.4, 524.0, 46.0)),
    ((475.2, 512.0, 45.0), (484.4, 519.6, 47.0)), ((475.0, 515.0, 44.0), (486.0, 526.2, 44.5)),
    ((474.8, 518.0, 43.0), (481.6, 523.6, 45.5)), ((474.6, 521.0, 42.5), (483.6, 532.6, 43.5)),
    ((474.6, 524.0, 41.5), (478.6, 527.2, 43.5)), ((474.6, 527.5, 40.5), (477.6, 537.0, 41.5)),
    ((474.4, 531.0, 40.0), (475.0, 533.0, 41.5)),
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
    k, at, cell = c.k, c.t.at, TAIL[0]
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
            ring.append([(t, angle + q, put(t, angle + q, lift - (1.0 * k if q else -1.2 * k * (1.0 - x)), 0.0 if i == 0 or (q and i < 2) else 0.55)) for q in (-bow, 0.0, bow)])
        for a, b in zip(ring[:-1], ring[1:]):
            last = not isinstance(b, list)
            for m, n in ((0, 1), (1, 2), (2, 0)):
                corners = (a[m], a[n], b) if last else (a[m], a[n], b[n], b[m])
                new.append((tuple(q[2] for q in corners), tuple(uv(q[0], q[1]) if n else mesh.uv(DEEP[0], 0.5, 0.75) for q in corners)))
        new.append(((ring[0][0][2], ring[0][2][2], ring[0][1][2]), (uv(t0, angle),) * 3))
        mesh._add_closed(new, 0.75, [n % 3 == 2 and n < 12 for n in range(len(new))])
    mesh.locks += 1


def elbow_tuft(c, mesh, side):
    """Fur that stands off behind the elbow as one mass with a jagged hem."""
    root, hem = (c.free([row[j] for row in ELBOW], side) for j in (0, 1))
    far = c.free([(x - 1.0, y + 3.0, w - 12.0) for (x, y, w), _ in ELBOW], side)  # where its inner side meets the leg
    held = [c.rig.skin(p)[0] for p in root]
    rows = []
    for points, out, alpha in ((root, (0.90, -0.30, 0.30), 0.0), (0.5 * (root + hem) + np.array([side * 2.6, 0.0, 0.0]) * c.k, (0.95, -0.25, 0.20), 0.0), (hem, (0.60, -0.75, -0.20), 0.82), (far, (-0.50, -0.80, -0.10), 0.0)):
        rows.append([])
        for i, p in enumerate(points):
            mesh.verts.append(p)
            mesh.proxy.append(unit((side * out[0], *out[1:])))
            mesh.alpha.append(alpha)
            near, mixed = held[max(0, i - 2) : i + 3], {}  # neighbouring strands move alike
            for one in near:
                for bone, w in one.items():
                    mixed[bone] = mixed.get(bone, 0.0) + w / len(near)
            mesh.weights.append(mixed)
            rows[-1].append(len(mesh.verts) - 1)
    faces = []
    for i in range(len(ELBOW) - 1):
        u0, u1, cell = 0.06 + 0.88 * (i % 7) / 7.0, 0.06 + 0.88 * (i % 7 + 1) / 7.0, DEEP[i // 7]
        v = lambda row, j: (0.30, 0.62, 0.98 if j % 2 else 0.84, 0.50)[row]
        for a, b, under in ((0, 1, False), (1, 2, False), (2, 3, True)):
            f = (rows[a][i], rows[a][i + 1], rows[b][i + 1], rows[b][i])
            uv = tuple(mesh.uv(cell, u, v(row, j)) for u, row, j in ((u0, a, i), (u1, a, i + 1), (u1, b, i + 1), (u0, b, i)))
            faces.append((f, uv, False) if not under else (f, uv, True))
    mesh._add_sheet(faces, 0.7)
    mesh.locks += 1


def crest(c, mesh, hoods):
    """Tips along the crest, with their roots in the tiers below, whose movement they share. The two sides differ a little."""
    below, count = kdtree.KDTree(len(mesh.verts)), len(mesh.verts)
    for i, p in enumerate(mesh.verts):
        below.insert(Vector(p), i)
    below.balance()
    for side in (0, 1):
        for a0, s0, a1, s1, high, half, cell in CREST:
            path = []
            for x in (0.0, 0.25, 0.5, 0.75, 1.0):
                p = hoods[side].point(a0 + (a1 - a0) * x**1.5, s0 + (s1 - s0) * x + 0.025 * (1 - side))
                path.append(p + hoods[side].normal(p) * (high - 1.5 * (1 - side)) * x**1.4 * c.k)
            held, near = {}, [(i, 1.0 / (d + 0.01)) for _, i, d in below.find_n(Vector(path[2]), 8) if i < count]
            for i, share in near:
                for bone, w in mesh.weights[i].items():
                    held[bone] = held.get(bone, 0.0) + w * share / sum(q for _, q in near)
            mesh.lock(path, half * c.k, 7.0 * c.k, hoods[side].normal, lambda t, p: dict(held), rings=5, root=0.80, belly=0.30, power=1.25, blunt=1.1, stamp=cell, flip=side == 0, bare=0.45, lining=DEEP[1], soft=0.7, v0=0.12, v1=0.98)


def lion(c):
    mane, chains = HairMesh(), []
    line = lambda pts, side=1: [tuple(p) for p in c.free(pts, side)]
    chains.append(("ManeDynCrown", "Head", line(((392, 280, 0), (425, 283, 0), (456, 297, 0)))))
    chains.append(("ManeDynBrisket", "Chest", line(((388, 462, 0), (392, 494, 0), (406, 528, 0)))))
    for side, tag in ((LEFT, "L"), (RIGHT, "R")):
        chains.append((f"ManeDynCheek_{tag}", "Head", line(((392, 372, 52), (394, 402, 54), (384, 434, 42)), side)))
        chains.append((f"ManeDynSideA_{tag}", "Neck_03", line(((420, 350, 60), (432, 380, 72), (434, 412, 74)), side)))
        chains.append((f"ManeDynSideB_{tag}", "Neck_01", line(((446, 366, 66), (456, 390, 66), (462, 416, 62)), side)))
        chains.append((f"ManeDynSideC_{tag}", "Neck_01", line(((450, 306, 18), (470, 335, 20), (484, 368, 21)), side)))
    hoods = [Layer(c.t, HOOD, side) for side in (LEFT, RIGHT)]
    calm = lambda a: 0.30 if a < 3.2 else 0.55  # less wind in the locks before the saddle and her hands
    places = np.linspace(0.0, 8.8, 15)
    for hood in hoods:
        for part in (places[:9], places[11:]):  # the breast strap passes between them
            c.lining(mane, hood, part)
    first = len(mane.alpha)
    c.tier(mane, hoods, DARK, cells=lambda a: UNDER if a < 3.0 else DEEP, chain=lambda a, tag: "ManeDynCrown" if a == 0 else f"ManeDynSideC_{tag}" if a < 2.0 else f"ManeDynSideB_{tag}" if a < 5.0 else "ManeDynBrisket", brim=10.0, sink=5.5, rise=1.0, gap=3.0, split=4, gain=calm)
    mane.alpha[first:] = [0.0] * (len(mane.alpha) - first)  # no ink line: it would cover these locks where the pounce shows them from inside
    c.tier(mane, hoods, BROWN, cells=lambda a: AMBER if 2.0 < a < 5.0 else UNDER, chain=lambda a, tag: f"ManeDynSideC_{tag}" if a < 2.0 else f"ManeDynSideA_{tag}" if a < 6.0 else "ManeDynBrisket", brim=7.5, rise=4.0, gain=calm, breast=(0.18, 0.0))
    c.tier(mane, hoods, GOLD_RING, cells=lambda a: AMBER if a > 8.0 else RING, chain=lambda a, tag: f"ManeDynCheek_{tag}" if a < 10 else "ManeDynBrisket", rise=5.0, gap=0.5, free=0.25, breast=None)
    c.tier(mane, hoods, GOLD_CROWN, cells=CROWN, chain=lambda a, tag: "ManeDynCrown", sink=1.0, rise=3.0, flick=3.0, gap=0.5, edge=3.0, width=5.0, lining=RING, split=4)
    crest(c, mane, hoods)
    for side, tag in ((LEFT, "L"), (RIGHT, "R")):
        small = dict(rings=6, sides=3, root=0.75, belly=0.35, power=1.35, soft=0.7, v0=0.06, v1=0.94, bends=0.4)
        for i, (width, path) in enumerate(EAR_TUFTS):
            mane.lock(c.free(path, side), width * c.k, 1.8 * c.k, lambda p: unit((0.45 * side, 0.85, 0.15)), lambda x, p: {"Head": 1.0 - 0.9 * x, f"Ear_{tag}": 0.9 * x}, stamp=OVER[i + 1], flip=side > 0, **small)
        elbow_tuft(c, mane, side)
    tail_tuft(c, mane, chains)
    return chains, {"Mount_Mane": mane}


def paint(path, size=1024):
    """Picture of the hair in the cells of `ground_hair`: gold for the crown, whose roots lie in the shade, and for the ring,
    whose roots have the colour of the face, orange-brown for the middle tier, dark brown for the lowest and the tuft. Long soft
    strands of light and shade run along every lock, its tip darkens and the side under its neighbour lies in the shade.
    Red is the tone, green the light above it, blue the shade and ink below it."""
    rng = np.random.default_rng(23)
    w, h = size // 8, size // 2
    img = np.zeros((size, size, 3))
    v = np.repeat((np.arange(h)[:, None] + 0.5) / h, w, axis=1)
    u = np.repeat(np.clip(((np.arange(w)[None, :] + 0.5) / w - 0.02) / 0.96, 0.0, 1.0), h, axis=0)

    def stroke(x, at, top, end, half, soft):
        """Strand that swells from a thin beginning and thins out again."""
        s = np.clip((v - top) / (end - top), 0.0, 1.0)
        wide = half * np.sin(math.pi * s) ** 0.7 + 1e-5
        return np.where((s > 0.0) & (s < 1.0), (1.0 - smoothstep(wide * (1.0 - soft), wide * (1.0 + soft), np.abs(x - at))) * np.sin(math.pi * s) ** 0.5, 0.0)

    TONES = (  # tone by the share of the way from the root to the tip, how strong the light and the shade are
        (CROWN, ((0.0, 0.22), (0.10, 0.32), (0.28, 0.47), (0.60, 0.51), (0.84, 0.44), (1.0, 0.34)), 0.30, 0.42),
        (RING, ((0.0, 0.44), (0.14, 0.48), (0.34, 0.60), (0.62, 0.60), (0.84, 0.47), (1.0, 0.34)), 0.30, 0.42),
        (AMBER, ((0.0, 0.20), (0.16, 0.26), (0.36, 0.37), (0.55, 0.43), (0.72, 0.41), (0.88, 0.33), (1.0, 0.26)), 0.28, 0.42),
        (UNDER, ((0.0, 0.21), (0.30, 0.28), (0.55, 0.35), (0.75, 0.33), (0.90, 0.27), (1.0, 0.23)), 0.22, 0.42),
        (DEEP, ((0.0, 0.18), (0.35, 0.21), (0.65, 0.25), (0.85, 0.21), (1.0, 0.16)), 0.12, 0.42),
    )
    def tuft():
        """The tuft of the tail from its upper edge (u = 0) to its lower one: orange-brown above, whose strands fan out from the
        root, running out into the dark brown below and at the tip."""
        flow = u + 0.030 * np.sin(2 * math.pi * (0.9 * v + 0.15))
        fringe = np.interp(flow, np.linspace(0, 1, 24), rng.uniform(-0.05, 0.05, 24))
        edge = np.interp(v, (0.0, 0.15, 0.45, 0.75, 1.0), (0.46, 0.53, 0.60, 0.53, 0.20))
        below = smoothstep(-0.11, 0.13, flow - edge + 0.10 * np.sin(2 * math.pi * 7.0 * flow) * smoothstep(0.0, 0.5, v) * 0.5 + fringe)
        t = np.interp(v, (0.0, 0.12, 0.40, 0.75, 1.0), (0.37, 0.36, 0.41, 0.38, 0.30)) * (1.0 - below) + np.interp(v, (0.0, 0.5, 1.0), (0.25, 0.20, 0.22)) * below
        begin = 0.075 + 0.05 * np.interp(u, np.linspace(0, 1, 30), rng.uniform(-1.0, 1.0, 30))  # it grows out of the coat with single strands
        coat = smoothstep(begin + 0.05, begin - 0.03, v) * (1.0 - smoothstep(0.50, 0.85, u))
        t = t * (1.0 - coat) + 0.50 * coat
        lit, dark = np.zeros_like(v), np.zeros_like(v)
        for at, top, end, half, much in ((0.44, 0.10, 0.86, 0.060, 1.0), (0.30, 0.16, 0.74, 0.045, 0.75), (0.16, 0.20, 0.66, 0.040, 0.55), (0.52, 0.06, 0.50, 0.028, 0.6)):
            lit = np.maximum(lit, much * stroke(flow, at, top, end, half, 0.9))
        for at, top, end, half, much in ((0.23, 0.02, 0.50, 0.014, 0.85), (0.37, 0.01, 0.62, 0.016, 0.9), (0.09, 0.04, 0.42, 0.012, 0.6), (0.49, 0.03, 0.70, 0.016, 0.9), (0.57, 0.05, 0.80, 0.018, 0.8), (0.31, 0.48, 0.92, 0.010, 0.5),
                                         (0.70, 0.08, 0.72, 0.022, 0.8), (0.80, 0.20, 0.90, 0.020, 0.7), (0.90, 0.06, 0.62, 0.020, 0.7)):
            dark = np.maximum(dark, 0.55 * much * stroke(flow, at, top, end, half, 0.7))
        for at, top, end, half in ((0.64, 0.14, 0.74, 0.020), (0.75, 0.26, 0.84, 0.024), (0.86, 0.14, 0.70, 0.022)):
            t += 0.045 * stroke(flow, at, top, end, half, 0.9)
        dark = np.maximum(dark, 0.30 * smoothstep(0.60, 0.95, u) * smoothstep(0.0, 0.3, v))
        return t, 0.15 * lit * (1.0 - coat), dark * (1.0 - 0.6 * coat)

    for cell in range(16):
        r, c = cell // 8, cell % 8
        if cell == TAIL[0]:
            t, lit, dark = tuft()
            img[r * h : (r + 1) * h, c * w : (c + 1) * w] = np.stack([t, t + (1.0 - t) * lit, t * (1.0 - dark)], axis=2)
            continue
        cells, tones, light, shade = next((row for row in TONES if cell in row[0]), TONES[1])
        a, b = rng.uniform(0, 1, 2)
        flow = u - 0.050 * np.sin(2 * math.pi * (0.75 * v + a)) - 0.015 * np.sin(2 * math.pi * (1.7 * v + b))  # all strands of a lock wave together
        t = np.interp(np.clip(v + 0.08 * (flow - 0.5), 0, 1), *zip(*tones))
        low = smoothstep(0.35, 1.0, flow)  # toward the side that lies under the neighbour
        ends = 1.0 - smoothstep(0.62, 0.98, v)
        dark = 0.75 * low * (0.35 + 0.65 * ends) if cells != DEEP else 0.45 * np.abs(2.0 * flow - 1.0) ** 2.0 * (0.4 + 0.6 * ends)
        if cells in (UNDER, DEEP):  # the shadow of the tier above ends in strands
            fringe = np.interp(flow, np.linspace(0, 1, 10), rng.uniform(-0.10, 0.10, 10))
            dark = np.maximum(dark, 1.0 - smoothstep(0.28, 0.56, v + fringe))
            dark = np.maximum(dark, (0.50 if cells == DEEP else 0.15) * smoothstep(0.50, 0.95, v))
        dark, lit = dark * shade, np.zeros_like(t)
        for i in range(5):  # broad soft strands, lighter and darker by turns
            at, top = (i + 0.5) / 5 + rng.uniform(-0.05, 0.05), rng.uniform(-0.10, 0.25)
            one = stroke(flow + rng.uniform(-0.05, 0.05) * (v - 0.5), at, top, top + rng.uniform(0.60, 0.95), rng.uniform(0.070, 0.120), 0.9)
            if i % 2 == cell % 2:
                lit = np.maximum(lit, one * rng.uniform(0.55, 1.0) * (1.0 - 0.7 * low))
            else:
                dark = np.maximum(dark, one * rng.uniform(0.45, 0.85) * shade)
        for i in range(4):  # fine strands beside them
            top = rng.uniform(-0.05, 0.45)
            one = stroke(flow + rng.uniform(-0.08, 0.08) * (v - 0.5), rng.uniform(0.05, 0.95), top, top + rng.uniform(0.35, 0.60), rng.uniform(0.012, 0.024), 0.85)
            if i % 2:
                lit = np.maximum(lit, 0.60 * one * (1.0 - 0.6 * low))
            else:
                dark = np.maximum(dark, 0.30 * one)
        for i in range(2):  # drawn lines
            top = rng.uniform(0.05, 0.35)
            dark = np.maximum(dark, 0.55 * stroke(flow + rng.uniform(-0.10, 0.10) * (v - 0.5), (i + 1.0) / 3.0 + rng.uniform(-0.08, 0.08), top, top + rng.uniform(0.50, 0.70), 0.015, 0.6))
        root = smoothstep(0.0, 0.14, v) if cells == RING else 1.0  # the locks grow out of the face without an edge
        if cells == DEEP:
            dark = np.maximum(dark, 0.50 * (1.0 - smoothstep(0.010, 0.038, np.minimum(u, 1.0 - u))))
        else:
            dark = np.maximum(dark, 0.85 * (1.0 - smoothstep(0.012, 0.040, u)) * root)
            dark = np.maximum(dark, 0.55 * (1.0 - smoothstep(0.010, 0.034, 1.0 - u)) * smoothstep(0.45, 0.70, v))
        lit = lit * (1.0 - 0.8 * np.clip(dark, 0, 1)) * root
        t = np.clip(t + 0.08 * lit, 0.12, 0.90)
        img[r * h : (r + 1) * h, c * w : (c + 1) * w] = np.stack([t, t + (1.0 - t) * np.clip(light * lit, 0, 1), t * (1.0 - np.clip(dark, 0, 0.96))], axis=2)
    _save(img, path)
