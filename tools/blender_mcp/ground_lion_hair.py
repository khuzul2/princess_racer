"""Mane, elbow tufts and tail tuft of the lion, after its approved sheet. Points are pixels of that sheet: side view, height
and distance from the middle.

The mane is one smooth hood around head and neck, given by lines along which its hair flows, from the hairline around the face
to the rim on withers, shoulders and breast. It is laid out as one large mantle of locks that only part at the rim. Over it lie
the golden ring around the face and a brown layer on the breast, and flames that stand off crown, crest and sides, where the
drawn outline has its curled tips. All of them share one picture, in which the right half of the hood is spread out, so that
the drawing runs on over every lock. Dark fur under the rim closes the mane behind, and light strands grow into the ears; these,
the fur behind the elbows, the tuft of the tail and the undersides of the locks have cells of their own in the picture's last row.
"""
import math

import numpy as np
from mathutils import Vector, kdtree
from mathutils.bvhtree import BVHTree

import ground_lion_hair_paint as paint
from ground_lion import EAR as EAR_CUP
from ground_hair import HairMesh, chain_weight, curve, smoothstep, unit

LEFT, RIGHT = -1, 1
GRID = (16, 4)  # columns and rows of cells in the picture; the hood takes up the first three rows
TUFT_CELL, EAR, UNDER, HOLLOW, FUR = 48, 49, (52, 53, 54), 55, (61, 62, 63)
LOW = 1.12  # share of the way to the rim at which the picture of the hood ends

HOOD = (  # from the parting on the crown (0) over the ear (3) and the cheek (6) down to the middle of the throat (10)
    ((353.5, 318.5, 0), (353.2, 305, 0), (366.5, 288.5, 0), (394, 284, 0), (419, 287.5, 0), (440, 299, 0), (458, 317, 0), (473, 341, 0), (484, 367, 0)),
    ((359, 316, 9.5), (362.5, 298.5, 15.5), (380, 284, 19), (406, 280.5, 22), (430, 289, 27), (450, 305.5, 31), (466, 329, 34), (477.5, 353, 35.5), (484.5, 378, 35)),
    ((367, 313, 19), (377, 297.5, 31), (394, 288, 36.5), (415, 291.5, 41), (434, 305.5, 47.5), (450.5, 325, 53.5), (463.5, 349, 56), (471, 375, 55), (475.5, 399, 51)),
    ((371, 315, 25), (383.5, 310, 35.5), (400, 313, 43.5), (416.5, 319.5, 52), (430.5, 334.5, 60.5), (441, 355, 67), (449, 378, 70), (455.5, 401, 67), (459.5, 420, 61)),
    ((375, 323, 32), (388, 333, 43), (402, 344, 52.5), (414.5, 357.5, 62), (424.5, 375, 69.5), (432, 394.5, 71.5), (436.5, 414, 70), (439, 431, 65.5), (440, 445, 58.5)),
    ((380, 336, 38), (392, 349, 47), (403, 366, 55.5), (411.5, 386, 62.5), (416.5, 406, 65), (420.5, 426, 63.5), (423.5, 446, 57), (427.5, 465, 49.5), (432, 485, 41)),
    ((380.5, 353, 39.5), (391, 368, 47.5), (398, 388, 53), (402, 409, 54.5), (405.5, 429, 52), (410, 449, 46.5), (416, 468, 40), (424, 488, 33), (434, 509, 25.5)),
    ((374, 371, 36.5), (383, 387, 43.5), (389, 406, 46), (392, 426, 44), (396.5, 446, 39.5), (403, 465, 33.5), (410.5, 483, 27), (418.5, 501, 20.5), (428, 518, 14)),
    ((366, 383.5, 27.5), (374, 400, 33), (379.5, 418, 33.5), (383, 437, 30), (388, 456, 25.5), (394.5, 474, 20.5), (402, 490, 15.5), (410, 506, 11), (420, 522, 8)),
    ((361, 392.5, 16), (364, 406, 19), (367.5, 421.5, 18.5), (371.5, 437, 15.5), (377, 453, 12.5), (384, 469, 10), (392.5, 484.5, 7.5), (402, 501, 5.5), (413, 520, 4)),
    ((356.5, 399.5, 0), (359, 412, 0), (362, 426, 0), (366, 440, 0), (372, 455, 0), (379.5, 470, 0), (388, 485, 0), (398.5, 503, 0), (411, 524, 0)),
)


FACE = 0.7  # how much the ring around the face follows the head instead of the neck
BLADE = 0.6  # how much of what the shoulder blades would move stays on the breast
ROWS = (0.0, 0.16, 0.31, 0.45, 0.58, 0.69, 0.79, 0.88, 0.95, 1.0)
LONG = (0.0, 0.07, 0.15, 0.24, 0.34, 0.45, 0.56, 0.67, 0.77, 0.85, 0.905, 0.943, 0.974, 1.0)  # for the mantle
WIDE = 0.12  # one place around the hood measured in shares of the way to its rim


def _held(loose):
    """Share of a spring that makes hair this loose for the wind (0 to 1), see `_ensure_mane_custom0_mesh` in mount_character.gd."""
    return 0.015 + 0.225 * (0.5 - math.sin(math.asin(1.0 - 2.0 * min(loose, 1.0)) / 3.0)) if loose > 0.0 else 0.0


class Layer:
    """Smooth surface through paths from the root to the tip, on one side of the mount."""

    def __init__(self, t, paths, side, *, across=41, down=25):
        self.t, self.count, self.key = t, len(paths), None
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

    def on(self, a, s, high=None):
        """The same for many places at once, `high` metres above the surface."""
        g = self.grid if high is None else np.concatenate([self.grid, self.normals.reshape(self.grid.shape)], axis=2)
        x, y = np.clip(a / (self.count - 1.0), 0, 1) * (g.shape[0] - 1), np.clip(s, 0, 1.15) * (g.shape[1] - 1)
        i, j = np.minimum(x.astype(int), g.shape[0] - 2), np.minimum(y.astype(int), g.shape[1] - 2)
        u, v = (x - i)[..., None], (y - j)[..., None]
        out = (g[i, j] * (1 - u) + g[i + 1, j] * u) * (1 - v) + (g[i, j + 1] * (1 - u) + g[i + 1, j + 1] * u) * v
        return out if high is None else out[..., :3] + out[..., 3:] * np.asarray(high)[..., None]

    def place(self, points):
        """Place and share of the surface nearest to each of these points."""
        p = np.asarray(points, float)
        if self.key is None:
            a, s = np.meshgrid(np.linspace(0.0, self.count - 1.0, 181), np.linspace(0.0, LOW, 133), indexing="ij")
            self.key = np.stack([a.ravel(), s.ravel()], axis=1), self.on(a, s).reshape(-1, 3)
        out = np.empty((len(p), 2))
        for i in range(0, len(p), 500):
            q = p[i : i + 500]
            key = self.key[0][np.argmin(((q[:, None] - self.key[1][None]) ** 2).sum(axis=2), axis=1)]
            a, s = (np.clip(key[:, None, j] + d.ravel(), 0.0, top) for j, d, top in zip((0, 1), np.meshgrid(np.linspace(-0.05, 0.05, 11), np.linspace(-0.008, 0.008, 9)), (self.count - 1.0, LOW)))
            best = np.argmin(((q[:, None] - self.on(a, s)) ** 2).sum(axis=2), axis=1)  # between the points of that grid
            out[i : i + 500] = np.stack([np.take_along_axis(x, best[:, None], 1)[:, 0] for x in (a, s)], axis=1)
        return out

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
        self.faces, self.hems = [], []  # those of the tiers, and where the free edges of their locks ended up, for the painter
        self.rim = [way for way, *_ in MANTLE[1:6]]  # the locks that end before the saddle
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
        foot, axis = self.ear[:2]
        q = np.abs(p) * (1, 0, 0) + np.asarray(p) * (0, 1, 1) - foot
        ear = smoothstep(56.0, 22.0, np.linalg.norm(q - axis * np.clip(float(q @ axis) / float(axis @ axis), 0.0, 1.0)) / self.k)
        for share, frm, to in (
            (smoothstep(*breast, high) if breast else FACE, neck, "Chest" if breast else "Head"),
            (0.65 * smoothstep(0.10, 0.35, high), ("Spine_04", "Spine_05", "Chest", *blades), "Neck_01"),
            (BLADE, blades, "Chest"),
            (ear, (*neck, "Chest"), "Head"),  # around the ears it keeps to the head, or they sink into it when he turns or lifts that
        ):
            for bone in frm:
                out[to] = out.get(to, 0.0) + float(share) * out.get(bone, 0.0)
                out[bone] = out.get(bone, 0.0) * (1.0 - float(share))
        return out

    def picture(self, points, level=False):
        """Where points on or near the hood lie in its picture; the left half shares that of the right one. With `level` a point
        that stands off the hood shows what lies behind it at the same height, so that the drawing runs on over its edges."""
        hood, p = self.hoods[1], np.abs(np.asarray(points, float) * (1, 0, 0)) + np.asarray(points, float) * (0, 1, 1)
        at = hood.place(p)
        if level:
            foot = hood.on(*at.T)
            out = hood.on(*at.T, 1.0) - foot
            wide = np.linalg.norm(out[:, :2], axis=1)
            at = hood.place(p - out * (1, 1, 0) * (((p - foot) * out).sum(axis=1) / np.maximum(wide, 0.45) ** 2)[:, None])
        return np.stack([0.003 + 0.994 * at[:, 0] / (hood.count - 1.0), 0.002 + 0.745 * at[:, 1] / LOW], axis=1)

    def tier(self, mesh, locks, *, chain, over=2.2, under=1.8, ridge=2.2, groove=0.9, edge=6.0, width=7.0, brim=None, sink=3.0, rise=3.0, grow=0.6, gap=2.0, free=0.2, start=0.40, gain=0.55, power=1.15, blunt=1.35, ts=ROWS, split=3, breast=(0.06, -0.10), hem=None, **more):
        """Neighbouring locks, each given by the way of its middle line over the hood from the root to the tip (place and share),
        where it begins to taper and how far its tip stands off. They begin `sink` below the hood and lie `rise` above it from
        the share `grow` of their way on. The table holds the right side and the locks in the middle; the tier runs over the
        middle of throat or crest as one piece. `brim` is the half width of its two outer locks where it ends on free sides, and how
        far it reaches beyond their middles there. `hem` tells the painter how strong the shadow below its free edges is and the line along them."""
        k, out, last = self.k, [], self.hoods[0].count - 1
        starts = [lock[0][0][0] for lock in locks]
        right, left = [(1, n) for n in range(len(locks))], [(0, n) for n in reversed(range(len(locks))) if 0 < starts[n] < last]
        closes = starts[0] == 0
        if closes:
            left.append((0, 0))
        row = right + left if starts[-1] == last else left + right
        for i, (side, n) in enumerate(row):
            (way, belly, high), hood, path = locks[n], self.hoods[side], []
            deep = 2.5 if closes and i == len(row) - 1 else 0.0
            for x, (a, s) in zip(STEPS, curve([(WIDE * a, s) for a, s in way], STEPS)):
                p = hood.point(a / WIDE, s)
                up = -sink + (sink + rise) * float(smoothstep(0.0, grow, x)) + high * (max(0.0, x - 0.68) / 0.32) ** (3.0 if starts[n] == last else 2.2) - deep
                path.append((p + hood.normal(p) * up * k) * ((0, 1, 1) if starts[n] in (0, last) else (1, 1, 1)))
            a1 = way[-1][0]
            weight = self._flowing(path, chain(a1, "LR"[side]), start=start, full=1.0, gain=gain(a1) if callable(gain) else gain, reach=0.9, breast=breast)
            out.append(dict(points=path, width=(brim if brim is not None and i in (0, len(row) - 1) else width) * k, weight=weight, stamp=0, v0=0.0, v1=1.0, belly=belly, power=power, blunt=blunt))
            if starts[n] in (0, last):
                out[-1]["bare"] = 0.9  # it lies on both of its neighbours, and its flanks move more than its middle
        facing = lambda p: self.hoods[int(p[0] > 0)].normal(p) if abs(p[0]) > 1e-4 else unit(self.hoods[0].normal(p) + self.hoods[1].normal(p))  # or the locks in the middle lean to the left
        first = len(mesh.faces)
        laid = mesh.fleece(out, facing, ts=ts, split=split, ridge=ridge * k, groove=groove * k, over=over * k, under=under * k, edge=(brim or edge) * k, surf=self.surf, gap=gap * k, free=free, **{"swell": 0.15, "tuck": 0.012, "rim": 0.0, "lining": UNDER, **more})
        self.faces.append(range(first, len(mesh.faces)))
        if hem:
            self.hems.append((*hem, [laid[row.index((1, n))]["rows"] for n in range(len(locks))]))

    def spread(self, mesh):
        """Gives all locks of the tiers their places in the picture of the hood."""
        at = self.picture(mesh.verts)
        for i in (i for faces in self.faces for i in faces):
            _, soft, under = mesh.uvs[i]
            if not under:
                mesh.uvs[i] = (tuple(tuple(at[v]) for v in mesh.faces[i]), soft, under)

    def flame(self, mesh, side, way, half, high, closed, sunk, chain, loose, near, hair):
        """A lock of its own on the hood: its root grows out of the hair below, with which it moves, and its tip curls away from
        it. `way` is that of its middle line in points of the sheet, `half` its half width and `high` the height of its back. It
        has an underside from the row `closed` on, where it stands off the `hair`. Before, its edges lie `sunk` pixels deep in
        that, or as drawn with 0. Its tip follows the wind with the spring `chain`."""
        k, hood, base, last = self.k, self.hoods[int(side >= 0)], len(mesh.verts), len(FLAME) - 1
        flat = (1, 1, 1) if side else (0, 1, 1)
        line = curve(self.free(way, side or 1), [row[0] for row in FLAME])
        ways = np.gradient(line, axis=0)
        root, rest = ({bone: w for bone, w in mesh.weights[near.find(Vector(line[i]))[1]].items() if "Dyn" not in bone} for i in (0, last - 3))
        for w in (root, rest):  # a corner has room for three of them beside the spring, and the middle of the neck lies between its ends
            middle = 0.5 * w.pop("Neck_02", 0.0)
            w["Neck_01"], w["Neck_03"] = w.get("Neck_01", 0.0) + middle, w.get("Neck_03", 0.0) + middle
        for i, (share, wide, low, back, under) in enumerate(FLAME):
            far, soft = float(smoothstep(0.0, FLAME[last - 3][0], share)), _held(loose * share)  # it bends evenly where head and neck move apart
            held = sorted(((bone, (1.0 - far) * root.get(bone, 0.0) + far * rest.get(bone, 0.0)) for bone in {**root, **rest}), key=lambda w: -w[1])[:3]
            held, whole = dict(held), sum(w for _, w in held)
            held = {bone: w / whole * (1.0 - soft) + (soft if bone == chain else 0.0) for bone, w in {chain: 0.0, **held}.items()}
            p, flow, out = line[i], unit(ways[i]), hood.normal(line[i]) * flat
            N = unit(out - flow * float(out @ flow))
            B = np.cross(flow, N) * half * wide * k
            above = lambda q: float((q - np.array(hair.find_nearest(Vector(q))[0])) @ N)
            deep = (sunk > 0) * float(smoothstep(FLAME[closed][0], 0.5 * FLAME[closed][0], share))
            edges = [q - N * max(0.0, above(q) + sunk * k) * deep for q in (p + B + N * low * k, p - B + N * low * k)]
            row = (edges[0], 0.5 * (edges[0] + edges[1]) + N * (back * high - low) * k, edges[1])
            if closed <= i < last:
                row += (p - N * (under * max(0.0, above(p)) + sunk * k * (i == closed)),)
            for q in row if i < last else (p,):
                mesh.verts.append(q)
                mesh.proxy.append(out)
                mesh.alpha.append(0.0 if "SideC" in chain else (0.0, 0.0, 0.0, 0.0, 0.0, 0.6, 0.8, 0.8)[i])  # those on the crest point at who rides behind him, who would see their line as dots
                mesh.weights.append(dict(held))
        at, rows = base, []
        for i in range(last):
            rows.append(range(at, at + (4 if i >= closed else 3)))
            at += len(rows[-1])
        new = []
        for a, b in zip(rows[:-1], rows[1:]):
            new += [((a[0], a[1], b[1], b[0]), False), ((a[1], a[2], b[2], b[1]), False)]
            if len(b) > 3:
                new += [(f, True) for f in ([(a[2], a[3], b[3], b[2]), (a[3], a[0], b[0], b[3])] if len(a) > 3 else [(a[2], b[3], b[2]), (a[0], b[0], b[3]), (a[2], a[0], b[3])])]
        a = rows[-1]
        new += [((a[i], a[j], at), i > 1) for i, j in ((0, 1), (1, 2), (2, 3), (3, 0))]
        for i in (q[3] for q in rows if len(q) > 3):
            mesh.proxy[i] = np.array((0.0, -0.3, 0.95))  # undersides take the light from above, or they turn mustard
        places = self.picture(mesh.verts[base:], level=True)
        way = 1 if mesh._looks_out([(f, None, False) for f, below in new if not below]) else -1
        mesh._add_sheet([(f[::way], tuple(tuple(places[v - base]) for v in f[::way]), False) for f, _ in new], 1.0, turn=False)
        mesh.locks += 1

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

    def clear_ears(self, mesh, first, last, down=False):
        """Lays hair from the corner `first` to `last` behind the ears, or below them, where it would fill their cups."""
        a, axis, side, f, k = *self.ear, self.k
        long, wide, deep = np.linalg.norm(axis), EAR_CUP["width"] * k, EAR_CUP["depth"] * k
        for i in range(first, last):
            p = np.asarray(mesh.verts[i]) * ((-1.0 if mesh.verts[i][0] < 0 else 1.0), 1.0, 1.0)
            t, u, v = (p - a) @ axis / long**2, (p - a) @ side / wide, (p - a) @ f / deep
            if -0.15 < t < 1.08 and abs(u) < 1.12 and -1.15 < v < 2.5:
                p = p - (axis * (t + 0.15) if down else f * (v + 1.15) * deep)
                mesh.verts[i] = p * ((-1.0 if mesh.verts[i][0] < 0 else 1.0), 1.0, 1.0)

    def lining(self, mesh, hood, places, near):
        """Closes the mane behind: dark fur under the tips of its rim and from there to the skin, as seen from the saddle."""
        rows, shares = [[], [], [], [], []], (0.68, 0.80, 0.92)
        for a in places:
            flow, deep = unit(hood.point(a, 0.95) - hood.point(a, 0.85)), 2.5 + 2.0 * (1.0 - float(smoothstep(0.3, 1.2, a)))  # the lock along the parting lies lower than its neighbours
            under = [hood.point(a, s) - hood.normal(hood.point(a, s)) * (deep + more) * self.k for s, more in zip(shares, (0.0, 0.5, 1.0))]
            q = np.array(self.surf.skin.find_nearest(Vector(0.8 * under[2] + 0.2 * under[0]))[0][:])
            held = [mesh.weights[near.find(Vector(p))[1]] for p in under]
            held.append({bone: 0.5 * (held[2].get(bone, 0.0) + w) for bone, w in {**dict.fromkeys(held[2], 0.0), **self.skin(q)}.items()})
            for row, c, out, w in zip(rows, (*under, 0.5 * (under[2] + q) + flow * 2.5 * self.k, q), (*(hood.normal(p) for p in under[:2]), unit(hood.normal(under[2]) + flow), flow, flow), (*held, self.skin(q))):
                mesh.verts.append(c)
                mesh.proxy.append(out)
                mesh.alpha.append(0.0)
                mesh.weights.append(dict(w))
                row.append(len(mesh.verts) - 1)
        across = [0.1 + 0.8 * abs((0.9 * a) % 2.0 - 1.0) for a in places]
        faces = [((m[i], m[i + 1], n[i + 1], n[i]), tuple(mesh.uv(HOLLOW, across[j], v) for j, v in ((i, v0), (i + 1, v0), (i + 1, v1), (i, v1))), False)
                 for m, n, v0, v1 in zip(rows[:-1], rows[1:], (0.97, 0.86, 0.75, 0.48), (0.86, 0.75, 0.48, 0.22)) for i in range(len(places) - 1)]
        mesh._add_sheet(faces, 0.8)


STEPS = (0.0, 0.12, 0.25, 0.38, 0.50, 0.61, 0.71, 0.80, 0.87, 0.92, 0.96, 1.0)
# Every lock: its way over the hood (place, share), where it begins to taper, how far its tip stands off. The ways are those of
# the hair drawn on the sheet, and the tips lie where it has some.
GOLD_RING = (  # below the ears, around the cheeks and under the chin
    (((3.05, 0.00), (3.30, 0.12), (3.75, 0.24), (4.30, 0.34), (4.75, 0.42)), 0.72, 2),
    (((3.75, 0.00), (3.95, 0.12), (4.45, 0.24), (5.05, 0.34), (5.45, 0.42)), 0.72, 2), (((4.80, 0.00), (4.95, 0.12), (5.35, 0.23), (5.85, 0.33), (6.20, 0.41)), 0.72, 3),
    (((5.85, 0.00), (5.92, 0.11), (6.18, 0.21), (6.64, 0.30), (7.02, 0.38)), 0.72, 3), (((6.90, 0.00), (7.02, 0.11), (7.26, 0.21), (7.58, 0.30), (7.84, 0.38)), 0.72, 3),
    (((8.10, 0.00), (8.26, 0.13), (8.50, 0.25), (8.74, 0.35), (8.86, 0.43)), 0.72, 3), (((10, 0.00), (10, 0.17), (10, 0.33), (10, 0.475)), 0.74, 7),
)
BROWN = (  # on the breast and below the shoulder
    (((4.75, 0.25), (4.95, 0.34), (5.36, 0.43), (5.68, 0.50), (5.92, 0.57)), 0.74, 2), (((5.50, 0.27), (5.85, 0.37), (6.30, 0.47), (6.66, 0.55), (6.86, 0.63)), 0.74, 2),
    (((6.50, 0.28), (6.95, 0.38), (7.36, 0.48), (7.62, 0.57), (7.74, 0.65)), 0.74, 3), (((7.80, 0.28), (8.14, 0.40), (8.42, 0.52), (8.62, 0.61), (8.70, 0.69)), 0.74, 4),
    (((10, 0.25), (10, 0.40), (10, 0.56), (10, 0.72)), 0.76, 8),
)
MANTLE = (  # from the hairline on the forehead, and below the ring from under it, to the rim over withers, shoulders and breast, whose tips bend back like claws
    (((0, 0.00), (0, 0.25), (0, 0.50), (0, 0.76), (0, 1.02)), 0.90, 3), (((0.55, 0.00), (0.72, 0.25), (0.88, 0.50), (0.98, 0.74), (0.94, 0.90), (0.78, 0.96), (0.50, 1.01)), 0.90, 5),
    (((1.25, 0.00), (1.46, 0.25), (1.66, 0.50), (1.80, 0.74), (1.78, 0.89), (1.58, 0.96), (1.24, 1.01)), 0.90, 5), (((2.05, 0.00), (2.20, 0.25), (2.38, 0.50), (2.50, 0.74), (2.50, 0.88), (2.33, 0.945), (2.02, 0.985)), 0.90, 5),
    (((2.85, 0.00), (2.95, 0.25), (3.02, 0.50), (3.10, 0.75), (3.14, 0.90), (2.98, 0.97), (2.66, 1.02)), 0.90, 5), (((3.60, 0.18), (3.68, 0.38), (3.76, 0.58), (3.88, 0.77), (3.98, 0.91), (3.84, 0.97), (3.54, 1.02)), 0.90, 5),
    (((4.35, 0.18), (4.50, 0.38), (4.68, 0.57), (4.88, 0.74), (5.00, 0.86), (4.98, 0.94), (4.74, 1.03)), 0.80, 4), (((5.20, 0.18), (5.38, 0.38), (5.58, 0.58), (5.76, 0.76), (5.88, 0.87), (5.86, 0.95), (5.62, 1.05)), 0.79, 4),
    (((6.10, 0.18), (6.34, 0.38), (6.56, 0.57), (6.74, 0.74), (6.85, 0.84), (6.84, 0.92), (6.62, 1.01)), 0.79, 4), (((7.15, 0.18), (7.36, 0.38), (7.56, 0.58), (7.72, 0.76), (7.81, 0.87), (7.79, 0.94), (7.60, 1.02)), 0.82, 4),
    (((8.50, 0.18), (8.64, 0.40), (8.80, 0.62), (8.94, 0.80), (9.00, 0.92), (8.98, 0.97), (8.90, 1.015)), 0.90, 4), (((10, 0.18), (10, 0.40), (10, 0.64), (10, 0.84), (10, 1.03)), 0.90, 4),
)
FLAME = (  # rows of a flame: how far along, half width, height of its edges in pixels and of its back over its middle line, and how far its underside goes down to the hair below
    (0.0, 0.10, -1.2, -0.3, None), (0.19, 0.64, -1.3, 0.4, None), (0.39, 0.95, -1.2, 0.9, None), (0.56, 1.0, -1.0, 1.0, 1.1), (0.70, 0.74, -0.7, 0.85, 1.0),
    (0.82, 0.44, -0.3, 0.55, 0.5), (0.92, 0.20, 0.0, 0.26, 0.15), (1.0, 0.0, 0.0, 0.0, None),
)
FLAMES = (  # which sides have it, the way of its middle line, half width, height of its back, the first row with an underside and how deep its edges lie in the hair before
    ((0,), ((353.4, 309, 0.3), (356.2, 298.5, 1.0), (362.5, 290.6, 1.3), (369.5, 285.2, 0.6), (374.2, 280.6, -1.6), (376.8, 275.6, -4.6), (377.4, 270.4, -8.6)), 7.5, 3.0, 4, 0),  # crown: a fan from the middle of the hairline
    ((1, -1), ((354.6, 315, 3.4), (353.0, 308, 4.4), (352.2, 301, 5.4), (352.6, 294.5, 6.0), (354.8, 287.8, 6.4)), 3.4, 2.0, 5, 0),
    ((1, -1), ((353.5, 306, 5), (361, 294, 8.5), (375, 285, 11), (389, 280.8, 13.5), (399, 279.6, 16.5), (406, 277.0, 20.0), (411, 272.4, 25.0)), 8.5, 3.0, 3, 2.0),
    ((1, -1), ((359, 303, 11), (367.5, 294, 18.5), (382, 284.5, 24), (398, 281.8, 29), (412, 283.6, 34), (421, 285.4, 38.5), (429, 283.2, 44.5)), 8.5, 3.0, 3, 2.0),
    ((1, -1), ((366.5, 303.5, 18), (377, 295.5, 28.5), (391, 289.5, 36), (402, 291, 42), (410, 295.2, 48), (417, 296.4, 55.5)), 6.5, 3.0, 4, 2.0),
    ((0,), ((359.5, 393, 0), (358.2, 403, 0), (355.6, 412, 0), (350.6, 419.6, 0)), 7.0, 3.0, 5, 2.0),  # throat
    ((1, -1), ((424, 285.0, 21.5), (433, 290, 22), (441.5, 295.8, 21.5), (448.5, 300.2, 21), (453.6, 300.9, 20.5), (458.6, 297.2, 20)), 7.5, 1.8, 4, 3.5),  # crest
    ((1, -1), ((446, 300.5, 23.5), (454.5, 309, 23), (461.5, 318.5, 22), (467, 326, 21.5), (472, 329.4, 21), (478, 326.8, 20.5)), 7.5, 1.8, 4, 3.5),
    ((1, -1), ((463.5, 321.5, 22), (470, 332.5, 21), (476.5, 342.5, 19.5), (481.5, 350, 18.2), (485.5, 353.6, 17.2), (491.5, 352.4, 16)), 7.0, 1.8, 4, 3.5),
    ((1, -1), ((417, 308, 48), (423, 319, 54), (428.5, 328.5, 59.5), (432.5, 334.4, 64.5), (435.5, 336.8, 69), (438.5, 336.2, 74)), 8.5, 4.6, 4, 2.0),  # sides
    ((1, -1), ((425, 339, 60.5), (430, 350, 65), (434.5, 360, 69), (438, 367.5, 72.4), (441, 371.9, 76), (444, 373.2, 81)), 9.0, 4.8, 4, 2.0),
    ((1, -1), ((429.5, 375, 69.5), (433, 388, 71.8), (435.5, 398, 72.9), (438, 406, 74.2), (440.5, 410.8, 76.6), (443, 412.4, 81)), 9.0, 4.4, 4, 2.0),
    ((1, -1), ((434, 405, 71), (436.5, 417, 70), (438, 428, 68), (438.5, 437, 67.2), (439, 442.5, 68.4), (440, 445.5, 71.5)), 8.5, 2.6, 5, 2.0),
)
EAR_FUR = (  # light strands from the front edge of the ear into its cup: where each begins, and the hem of hollows and tips by turns
    ((378.8, 307.0, 22.5), (381.0, 308.0, 31.5)), ((377.4, 308.8, 23.0), (386.5, 308.8, 40.5)), ((376.3, 310.6, 23.5), (381.6, 310.8, 34.0)),
    ((375.5, 312.6, 24.2), (391.2, 313.4, 47.5)), ((375.0, 314.8, 24.8), (382.4, 315.0, 36.0)), ((374.8, 317.2, 25.5), (388.4, 317.4, 44.0)),
    ((375.1, 319.4, 26.3), (383.4, 318.8, 38.0)), ((375.8, 321.4, 27.0), (392.2, 321.8, 48.8)), ((377.1, 323.6, 27.8), (385.2, 322.6, 40.0)),
    ((378.4, 325.6, 28.5), (393.0, 326.6, 49.2)), ((379.8, 327.6, 29.3), (388.0, 327.0, 43.0)),
)
ELBOW = (  # fur behind the elbow from the top down: half width of its locks and their ways from the outer side of the leg back to the tips
    (3.0, (477.2, 490.5), (479.4, 495.2, 55.6), (482.8, 499.4, 55.4), (487.2, 502.6, 57.0), (492.6, 505.0, 58.6)),
    (2.8, (474.8, 498.0), (477.2, 502.0, 53.6), (481.0, 505.2, 54.8), (485.2, 507.6, 56.6), (489.6, 509.6, 57.8)),
    (3.1, (473.2, 504.0), (476.2, 508.4, 52.8), (480.8, 511.6, 54.6), (486.4, 513.4, 56.8), (492.6, 513.6, 58.8)),
    (3.2, (472.8, 509.6), (475.8, 514.0, 52.0), (480.6, 517.4, 53.8), (486.2, 520.2, 56.2), (491.8, 522.8, 58.4)),
    (2.6, (472.8, 514.6), (475.4, 518.6, 50.8), (479.0, 521.6, 52.4), (482.6, 523.8, 54.0), (486.4, 525.6, 55.4)),
    (2.9, (473.0, 519.2), (475.0, 522.6, 49.4), (477.8, 525.6, 50.4), (480.4, 527.8, 51.6), (483.0, 530.4, 52.6)),
    (2.2, (473.2, 523.6), (474.4, 526.2, 47.8), (475.4, 528.6, 47.6), (476.2, 531.8, 47.8)),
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
            edge = (1.0 + 2.4 * float(smoothstep(0.62, 0.25, x))) * k  # its edges stay below the surface until they rise clear of it: skimming it they would show as a row of dots
            ring.append([(t, angle + q, put(t, angle + q, lift - (edge if q else -1.2 * k * (1.0 - x)), 0.55 if i and not q else 0.0)) for q in (-bow, 0.0, bow)])
        for a, b in zip(ring[:-1], ring[1:]):
            last = not isinstance(b, list)
            for m, n in ((0, 1), (1, 2), (2, 0)):  # the underside has the colours of the surface too: a dark one shows from behind as a dotted line
                corners = (a[m], a[n], b) if last else (a[m], a[n], b[n], b[m])
                new.append((tuple(q[2] for q in corners), tuple(uv(q[0], q[1]) for q in corners)))
        new.append(((ring[0][0][2], ring[0][2][2], ring[0][1][2]), (uv(t0, angle),) * 3))
        mesh._add_closed(new, 0.75, [n % 3 == 2 and n < 12 for n in range(len(new))])
    mesh.locks += 1


def elbow_fur(c, mesh, side):
    """Dark fur behind the elbow: locks side by side that sweep back from the outer side of the leg, each over the next one below
    it, and end in uneven tips. Their hem moves as one, their roots with the skin."""
    k, ways, locks = c.k, [], []
    outward = unit((0.90 * side, -0.36, 0.24))
    for _, (x, y), *way in ELBOW:
        root = np.array(c.surf.skin.ray_cast(Vector(c.t.at(x, y, 100.0 * side)), Vector((-side, 0.0, 0.0)))[0])
        ways.append(np.vstack([root - outward * 1.4 * k, c.free(way, side)]))
    held = [c.rig.skin(way[0])[0] for way in ways]
    whole = {bone: sum(w.get(bone, 0.0) for w in held) / len(held) for bone in sorted({bone for w in held for bone in w})}
    for i, (way, own) in enumerate(zip(ways, held)):
        weight = lambda t, _p, own=own: {bone: (1.0 - 0.6 * t) * own.get(bone, 0.0) + 0.6 * t * w for bone, w in whole.items()}
        locks.append(dict(points=way, width=ELBOW[i][0] * k, weight=weight, stamp=FUR[i % len(FUR)], v0=0.0, v1=1.0, belly=0.50, power=1.25, blunt=1.2, flip=i % 2))
    mesh.fleece(locks, lambda _p: outward, ts=(0.0, 0.34, 0.66, 0.84, 1.0), split=2, ridge=1.5 * k, groove=0.5 * k, over=0.9 * k, under=0.8 * k, edge=2.6 * k, bare=0.5, lining=UNDER, comb=0.5, rim=0.5)


def _window(c, points):
    """The part of the side view that these points span, with a little room around it: a picture of its own in one cell."""
    q = np.asarray(points, float)
    return (*(q[:, :2].min(axis=0) - 1.5), *(q[:, :2].max(axis=0) + 1.5))


def _seen(c, mesh, cell, window):
    """Places in the picture of a cell that shows this part of the side view: everything there carries the drawing from the side."""
    x0, y0, x1, y1 = window
    return lambda i: (lambda q: mesh.uv(cell, (q[0] - x0) / (x1 - x0), (q[1] - y0) / (y1 - y0)))(c.t.pixel(mesh.verts[i][None])[0])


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


def lion(c):
    mane, chains = HairMesh(*GRID), []
    mane.lit = 0.05
    line = lambda pts, side=1: [tuple(p) for p in c.free(pts, side)]
    chains.append(("ManeDynCrown", "Head", line(((392, 284, 0), (424, 288, 0), (452, 303, 0)))))
    chains.append(("ManeDynCheekMid", "Chest", line(((384, 455, 0), (394, 485, 0), (411, 514, 0)))))
    for side, tag in ((LEFT, "L"), (RIGHT, "R")):
        chains.append((f"ManeDynCheek_{tag}", "Head", line(((394, 372, 50), (396, 402, 52), (390, 432, 44)), side)))
        chains.append((f"ManeDynSideA_{tag}", "Neck_03", line(((420, 350, 60), (432, 380, 70), (434, 412, 70)), side)))
        chains.append((f"ManeDynSideB_{tag}", "Neck_01", line(((446, 366, 66), (454, 390, 66), (458, 414, 61)), side)))
        chains.append((f"ManeDynSideC_{tag}", "Neck_01", line(((446, 308, 20), (466, 336, 24), (480, 366, 25)), side)))
    meet = lambda a, width: math.exp(-(((a - 5.4) / width) ** 2))  # locks beside each other that hang on different springs are pulled wide where these swing apart
    calm = lambda a: 0.30 if a < 3.2 else 0.55 - 0.34 * meet(a, 1.6)  # less wind in the locks before the saddle and her hands
    hem = lambda a: 0.075 + 0.225 * float(smoothstep(3.0, 4.6, a)) + 0.25 * float(smoothstep(6.0, 8.0, a)) - 0.17 * meet(a, 1.2)  # still less beside her hands and reins, and in the hem over the shoulders, which would stand off like cloth
    beard = lambda a: 0.55 - 0.33 * float(smoothstep(6.0, 9.0, a))  # and below the chin, where it would press the golden tips into the breast
    first = len(mane.verts)
    c.tier(mane, MANTLE, chain=lambda a, tag: "ManeDynCrown" if a == 0 else f"ManeDynSideC_{tag}" if a < 2.0 else f"ManeDynSideB_{tag}" if a < 5.0 else "ManeDynCheekMid", sink=2.0, rise=0.4, grow=0.10, ridge=1.2, groove=0.6, over=1.6, under=1.4, ts=LONG, split=8, gain=hem, bare=0.80)

    def corners(first):
        """Finds the nearest corner of the hair that was laid from this one on."""
        tree = kdtree.KDTree(len(mane.verts) - first)
        for i in range(first, len(mane.verts)):
            tree.insert(Vector(mane.verts[i]), i)
        tree.balance()
        return tree

    near = corners(first)
    places = np.linspace(0.0, 8.8, 19)
    for hood in c.hoods:
        for part in (places[:12], places[14:]):  # the breast strap passes between them
            c.lining(mane, hood, part, near)
    c.tier(mane, BROWN, chain=lambda a, tag: "ManeDynCheekMid", brim=7.5, split=4, gain=calm, breast=(0.18, 0.0), bare=0.66, hem=(12.0, 0.5))
    ring = len(mane.verts)
    c.tier(mane, GOLD_RING, chain=lambda a, tag: f"ManeDynCheek_{tag}" if a < 10 else "ManeDynCheekMid", rise=5.0, sink=1.2, gap=0.5, free=0.25, gain=beard, breast=None, split=4, bare=0.66, hem=(12.0, 0.6))
    flames, hair, chin = len(mane.verts), BVHTree.FromPolygons([Vector(v) for v in mane.verts], mane.faces), corners(ring)
    for sides, *what in FLAMES:
        for side in sides:
            tip, tag = what[0][-1], "LR"[side > 0]
            chain, loose = ("ManeDynCrown_02", 0.07 if tip[2] > 50 else 0.09) if tip[0] < 430 and tip[1] < 300 else ("ManeDynCheekMid_02", 0.3) if side == 0 else (f"ManeDynSideC_{tag}_02", 0.11) if tip[2] < 30 else (f"ManeDynSideA_{tag}_02", 0.55)
            c.flame(mane, side, *what, chain, loose, chin if "Cheek" in chain else near, hair)  # the one on the throat makes room for the lower jaw like the ring that it lies on
    c.spread(mane)
    c.clear_ears(mane, 0, ring)
    c.clear_ears(mane, ring, flames, down=True)
    c.clear_ears(mane, flames, len(mane.verts))
    c.windows = {}
    for side in (LEFT, RIGHT):
        c.windows[EAR] = ("ear", ear_fur(c, mane, side))
        elbow_fur(c, mane, side)
    tail_tuft(c, mane, chains)
    return chains, {"Mount_Mane": mane}


def draw(path, c):
    """Picture of this hair, painted on the finished locks."""
    paint.paint(path, c, [(TUFT_CELL, paint.tuft(TUFT))] + [(cell, paint.under) for cell in UNDER] + [(HOLLOW, paint.hollow)] + [(cell, paint.wisp) for cell in FUR] + [(cell, paint.seen(*what)) for cell, what in c.windows.items()], GRID, LOW)
