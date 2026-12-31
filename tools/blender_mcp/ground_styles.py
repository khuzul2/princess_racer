"""Hair designs of the ground mounts, after the approved Gate A sheets 1 (pony), 6 (horse), 7 (unicorn) and 8 (kirin).

Every lock is a line drawn on the side view of the sheet, in its pixels: `sx` runs from head to tail, `sy` down, `w` is
the distance from the middle, positive on the drawn left side. `Comb` lays these lines on the body, `ground_hair.py`
makes the locks. A design returns its spring chains and its hair meshes by name.
"""
import math

import numpy as np

import ground_ruff
import ground_wing
from ground_hair import DEEP, OVER, SCROLL, TAIL, UNDER, HairMesh, chain_weight, curve, smoothstep, unit

LEFT, RIGHT = -1, 1


class Comb:
    """Lays drawn lines on the resting body of one mount."""

    def __init__(self, t, rig, surf):
        self.t, self.rig, self.surf, self.k = t, rig, surf.earless(), t.k
        ys = np.linspace(t.at(490, 0)[1], t.at(346, 0)[1], 32)
        zs = [surf.top(y) for y in ys]
        good = [(y, z) for y, z in zip(ys, zs) if z is not None]
        self.ys, self.zs = np.array([g[0] for g in good]), np.array([g[1] for g in good])

    # ---- places --------------------------------------------------------------------------------------

    def crest(self, sx):
        """Row of the crest of the neck in column `sx`."""
        return float(self.t.pixel(np.array([0.0, *self._crest(self.t.at(sx, 0)[1])]))[0][1])

    def _crest(self, y):
        return y, float(np.interp(y, self.ys, self.zs))

    def out(self, p):
        """Outward direction on the neck, away from a line below its crest."""
        return unit((p[0], 0.0, p[2] - self._crest(p[1])[1] + 34 * self.k))

    def head(self, p, wrap=0.9):
        """Outward direction on the forehead. With a larger `wrap` it turns to the side sooner."""
        c = self.t.head.p(372.0, 296.0)
        return unit((p[0] * wrap, p[1] - c[1], p[2] - c[2]))

    def free(self, line):
        """Path of points (sx, sy, w) that do not lie on the body."""
        return [self.t.at(sx, sy, -w) for sx, sy, w in line]

    def drape(self, side, line, near=2.4, far=6.0, cross=2.0, roots=True, flick=0.0, height=0.0):
        """Path of a lock that leaves the crest of the neck and falls along (sx, sy) on one side.

        near, far  distance from the neck at the crest and at the tip     cross  how far the root lies beyond the middle, or
                   short of it if negative
        flick      how much further the tip swings away from the neck     height  how far the crest of the lock is lowered
        """
        k, q = self.k, np.array([self.t.at(sx, sy) for sx, sy in line])
        x = [self.surf.side(y, z, side) for _, y, z in q]
        for i in range(1, len(x)):  # the curtain hangs; it does not follow hollows under the jaw or the shoulder
            x[i] = max(x[i], 0.985 * x[i - 1])
        s = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(q[:, 1:], axis=0), axis=1))])
        s /= s[-1]
        pts = [np.array([side * (a + (near + (far - near) * f + flick * max(0.0, f - 0.62) ** 1.5 * 4.27) * k), y, z]) for a, f, (_, y, z) in zip(x, s, q)]
        if roots:
            y, z = self._crest(q[0][1] + 2.0 * k)
            pts.insert(0, np.array([-side * max(cross, -0.5) * k, y, z - (4.5 if cross > 0 else 8.0) * k]))
            top = pts[1]  # the drawing shows the outer side of the lock, `height` above this line
            pts[1] = np.array([side * max(0.4, -cross) * k, top[1], max(self._crest(top[1])[1] + 2.0 * k, top[2] - height * k)])
        else:
            pts.insert(0, pts[0] - self.out(pts[0]) * 6.0 * k)
        return pts

    def beside(self, line, d, stretch=1.0):
        """The same lock `d` pixels further down the crest, with a longer or shorter fall."""
        x0, y0 = line[0]
        dy = self.crest(x0 + d) - self.crest(x0)
        n = len(line) - 1
        return tuple((x + d, y0 + dy + (y - y0) * (1.0 + (stretch - 1.0) * i / n)) for i, (x, y) in enumerate(line))

    # ---- weights -------------------------------------------------------------------------------------

    def skin(self, p):
        """Weights of the skin of trunk and neck nearby."""
        return self.rig.cover(p)[0]

    def side_chains(self, lines):
        """Spring chains of two joints on both sides, lying on the drawn lines."""
        chains = []
        for side, tag in ((LEFT, "L"), (RIGHT, "R")):
            for key, line in zip("ABC", lines):
                path = self.drape(side, line, 3.0, 6.0)
                w = self.skin(path[1])
                parent = max((n for n in w if not n.startswith("Scapula")), key=w.get)
                chains.append((f"ManeDynSide{key}_{tag}", parent, [tuple(p) for p in curve(path[1:], (0.10, 0.48, 0.90))]))
        self.columns = [line[0][0] for line in lines]
        return chains

    def hang(self, side, sx, **kw):
        """Weights of a lock that leaves the crest in column `sx`: skin at the root, then the nearest chain."""
        i = int(np.argmin([abs(sx - c) for c in self.columns]))
        return chain_weight(self.skin, f"ManeDynSide{'ABC'[i]}_{'L' if side < 0 else 'R'}", 2, **kw)

    # ---- parts ---------------------------------------------------------------------------------------

    def cap(self, mesh, sx0, sx1, reach, *, lift=2.0, crown=0.0, count=9, columns=7):
        """Closed dark cap that hides the skin between the locks; `reach` pairs a column with its length down each side.
        In the middle it stands `crown` higher and fills the space under the locks that arch over the crest."""
        k, rows = self.k, []
        rx, rl = np.array(reach, float).T
        for sx in np.linspace(sx0, sx1, count):
            y, zc = self._crest(self.t.at(sx, 0)[1])
            r, row = float(np.interp(sx, rx, rl)) * k, []
            for a in np.linspace(-1.0, 1.0, columns):
                side = LEFT if a < 0 else RIGHT
                z = zc - r * abs(a) ** 1.25
                p = np.array([side * (0.0 if abs(a) < 1e-6 else self.surf.side(y, z - 0.002, side)), y, z])
                full = min(1.0, r / (12.0 * k)) * crown * (1.0 - min(1.0, 1.4 * abs(a)))
                row.append(p + self.out(p) * (-2.4 if abs(a) > 0.99 else lift + full) * k)
            rows.append(row)
        mesh.shell(rows, self.out, lambda t, p: self.skin(p))

    def mane(self, mesh, side, tiers, **look):
        """Locks of one side. tiers: rows of (kind, half width, line, settings), where kind is a key of KINDS. `both` among
        the settings holds for the lock on the other side too, `look` for all locks."""
        k = self.k
        for i, (kind, width, line, *more) in enumerate(tiers):
            o = dict(KINDS[kind], **look)
            o.update(more[0] if more else {})
            o.update(o.pop("both", {}))
            path = self.drape(side, line, o["near"], o["far"], o["cross"], o["roots"], o["flick"], o["height"] + (5.0 if side > 0 else 0.0))
            calm = 1.0 - 0.45 * float(smoothstep(432, 456, line[0][0]))  # the rider's hands are at the withers
            w = self.hang(side, line[0][0], start=o["start"], full=o["full"], gain=o["gain"] * calm, reach=o["reach"])
            mesh.lock(path, width * k, o["height"] * k, self.out, w, sides=o["sides"], rings=o["rings"], bends=0.75, stamp=o.get("stamp", o["cells"][(3 * i + (side > 0)) % len(o["cells"])]),
                      v0=o["v"][0], v1=o["v"][1], root=o["root"], belly=o["belly"], power=o["power"], blunt=o.get("blunt", 1.0), cup=o["cup"], dome=o["dome"],
                      tile=side * o["tile"], flip=side > 0, surf=self.surf, gap=o["gap"] * k, free=o["free"], soft=o["soft"])

    def other(self, tiers, leave, behind):
        """The locks of the other side: moved down the crest, of other lengths, without the rows `leave`."""
        out = []
        for i, (kind, width, line, *more) in enumerate(tiers):
            if i not in leave:
                moved = self.beside(line, 5.0 if line[0][0] < behind else 2.0, (0.92, 1.05, 0.96, 0.90)[i % 4])
                out.append((kind, width * (1.06 if i % 2 else 0.96), moved, dict(flick=(6, 0, 4)[i % 3], both=more[0].get("both", {}) if more else {})))
        return out

    def forelock(self, mesh, locks):
        """Locks on the forehead: half width, line of (sx, sy, w), cell, twist and, for broad ones that also fill the side
        view, how far they turn to the side. The wind moves them less than the mane, or they would fold up; the last one,
        on top of the head, lies still."""
        for i, (width, line, stamp, twist, *wrap) in enumerate(locks):
            weight = chain_weight(lambda p: {"Head": 1.0}, "ManeDynCrown", 2, start=0.20, gain=0.46 if i < len(locks) - 1 else 0.10)
            mesh.lock(self.free(line), width * self.k, 3.8 * self.k, lambda p, wrap=wrap: self.head(p, *wrap), weight, sides=3, rings=12, bends=0.5, stamp=OVER[stamp], v0=0.08, v1=0.90, root=0.55, belly=0.46, power=1.9,
                      cup=0.10, twist=twist, surf=self.surf, gap=1.0 * self.k, free=0.2, soft=0.80)

    def ridge(self, mesh, line, width, stamp=OVER[2], last=True):
        """Lock that lies on the crest and closes the mane toward the withers. The tip of the last one comes down to the skin."""
        path = self.free(line)
        for i, p in enumerate(path if last else ()):
            f = i / (len(path) - 1)
            low = self._crest(p[1])[1] + 2.0 * self.k
            path[i] = np.array([p[0], p[1], p[2] + (min(p[2], low) - p[2]) * float(smoothstep(0.35, 1.0, f))])
        mesh.lock(path, width * self.k, 3.6 * self.k, self.out, lambda t, p: self.skin(p), rings=9, sides=3, stamp=stamp, v0=0.05, v1=0.60, root=0.55, belly=0.42, power=1.9,
                  cup=0.30, surf=self.surf, gap=0.5 * self.k, free=0.0, soft=0.80)

    def tail(self, mesh, chains, core, core_size, locks, *, joints=5, base=0.12, look=None):
        """Tail: one thick bundle along `core` and drawn locks around it, both lines of (sx, sy, w)."""
        k, look = self.k, dict(LOOK, **(look or {}))
        path = np.array(self.free([(x, y, 0.0) for x, y in core]))
        fine = curve(path, np.linspace(0, 1, 80))
        low = min((np.array(self.free(line)) for _, line, *_ in locks), key=lambda q: q[-1][2])[-1]
        whole = curve(np.vstack([path, low]), np.linspace(0, 1, 100))  # to the lowest tip: colour and light go by height
        chains.append(("TailDyn", "Tail_01", [tuple(p) for p in curve(path, np.linspace(base, 0.97, joints + 1))]))

        def around(p):
            i = int(np.argmin(np.linalg.norm(fine - p, axis=1)))
            j = min(max(i, 1), 78)
            T = unit(fine[j + 1] - fine[j - 1])
            d = p - fine[i]
            return unit(d - T * float(d @ T) + unit(np.cross((-1.0, 0.0, 0.0), T)) * 0.004)

        def dock(p):
            a = float(smoothstep(0.0, 1.0, np.clip((path[0][1] - p[1]) / (14 * k), 0, 1)))
            return {"Pelvis": 1.0 - a, "Tail_01": a}

        def weight(t, p):
            """Along the bundle, not along the lock: neighbours bend together."""
            i = int(np.argmin(np.linalg.norm(fine - p, axis=1)))
            return follow(i / 79.0, p)

        follow = chain_weight(dock, "TailDyn", joints, start=base, full=0.50, gain=0.97)
        wide, high = core_size
        outer = lambda p: unit(np.cross((-1.0, 0.0, 0.0), unit(fine[min(79, int(np.argmin(np.linalg.norm(fine - p, axis=1))) + 1)] - fine[max(0, int(np.argmin(np.linalg.norm(fine - p, axis=1))) - 1)])))
        mesh.lock(path, wide * k, high * k, outer, weight, ts=(0, 0.08, 0.18, 0.30, 0.44, 0.60, 0.78, 1.0), sides=6, stamp=DEEP[0], root=0.46, belly=0.62, power=1.6, bury=2, soft=0.8, v0=0.04, v1=0.70)
        for i, (width, line, *more) in enumerate(locks):
            o = dict(look, **(more[0] if more else {}))
            path = np.array(self.free(line))
            mean = unit(sum(around(q) for q in curve(path, np.linspace(0.25, 0.7, 8))))

            def facing(p, mean=mean):
                """Away from the bundle; below it, where that direction is not defined, as further up."""
                e = float(smoothstep(0.62, 0.90, int(np.argmin(np.linalg.norm(fine - p, axis=1))) / 79.0))
                return unit(around(p) * (1.0 - e) + mean * e)

            inner = np.mean([q[1] - fine[int(np.argmin(np.linalg.norm(fine - q, axis=1)))][1] for q in curve(path, np.linspace(0.2, 0.8, 12))]) > 5.0 * k
            mesh.lock(path, width * k, o["height"] * k, facing, weight, rings=o["rings"], bends=0.65, sides=o["sides"], stamp=o.get("stamp", (DEEP if inner else TAIL)[i % 3]), v0=o["v"][0], v1=o["v"][1], flip=path[len(path) // 2][0] > 0,
                      root=o["root"], belly=o["belly"], power=o["power"], cup=o["cup"], soft=o["soft"], place=lambda p: int(np.argmin(np.linalg.norm(whole - p, axis=1))) / 99.0)


KINDS = {
    # broad locks that cross the crest and overlap like tiles
    "over": dict(near=5.0, far=13.0, flick=0.0, cross=5.0, roots=True, start=0.20, full=0.95, gain=0.86, reach=0.85, sides=3, rings=16, height=4.2, v=(0.04, 0.66), root=0.62,
                 belly=0.46, power=1.75, cup=0.16, dome=0.40, tile=0.32, gap=4.0, free=0.25, soft=0.80, cells=OVER),
    # long locks below them that make the lower edge of the curtain
    "under": dict(near=2.4, far=11.0, flick=0.0, cross=0.0, roots=False, start=0.10, full=0.90, gain=0.94, reach=1.0, sides=3, rings=12, height=4.0, v=(0.10, 0.99), root=0.66,
                  belly=0.40, power=1.70, cup=0.10, dome=None, tile=0.12, gap=1.0, free=0.14, soft=0.80, cells=UNDER),
}
LOOK = dict(height=5.6, rings=18, sides=3, v=(0.04, 0.99), root=0.46, belly=0.52, power=1.9, cup=0.14, soft=0.80)


# --------------------------------------------------------------------------------------------------
# Pony: one tier of plump scallops from the poll to the withers, forelock parted in the middle, S-shaped plume tail, chest fur
# --------------------------------------------------------------------------------------------------

PONY_MANE = (
    ("under", 7.0, ((404, 294), (409, 311), (415.5, 322), (423.5, 329), (432, 328.3)), dict(flick=3)),
    ("under", 3.8, ((426, 316), (426.5, 330), (427.5, 339), (431.5, 347))),
    ("under", 5.4, ((447, 331), (447.5, 345), (449, 357), (453.5, 368))),
    ("over", 5.6, ((365, 263.5), (375, 262), (383, 268.5), (387.3, 280), (386.4, 291), (390, 304.5)), dict(both=dict(cross=-3.2, root=0.45))),
    ("over", 10.2, ((377, 258.5), (390, 264), (398, 277), (398.5, 291), (402, 303), (408.5, 309.5), (417, 309.5)), dict(flick=4)),
    ("over", 9.8, ((391, 263), (405, 269.5), (413.5, 282), (414, 297), (414, 310), (420, 322), (431, 327.5))),
    ("over", 9.6, ((410, 270.5), (424, 281.5), (431, 295), (430.5, 309), (427.5, 319.5), (431, 328.5))),
    ("over", 9.4, ((426, 282.5), (439, 296), (446, 311), (444.5, 327), (441.5, 340), (443.5, 351), (440, 358), (433.5, 361)), dict(flick=4)),
    ("over", 8.2, ((440, 297), (452, 313), (457.5, 328), (455.5, 341), (450.5, 352), (450.5, 360), (454, 368)), dict(height=3.8)),
    ("over", 6.4, ((453, 316), (462.5, 331), (466, 343), (462.5, 354), (458, 362), (457, 369)), dict(height=3.4)),
)
PONY_CHAINS = (((383, 262), (395, 276), (399, 291), (404, 304), (412, 313)), ((412, 273), (427, 290), (430, 308), (428, 322), (431, 336)), ((440, 298), (452, 318), (451, 336), (446, 351), (447, 364)))
PONY_TAIL = ((630, 386), (650, 378), (664, 383), (676, 394), (684, 411), (686, 430), (683, 450), (679, 470), (677, 490), (681, 510), (688, 530))
PONY_LOCKS = (
    (8.0, ((631, 380, 2), (652, 370.5, 6), (670, 374, 10), (685, 386, 13), (695, 403, 16), (699, 422, 18), (698, 444, 18), (695.5, 462, 20), (698, 475, 25), (705, 484.5, 31), (715, 487, 35))),
    (8.8, ((632, 381, -3), (655, 373, -9), (674, 379, -15), (688, 393, -20), (696, 413, -22), (697, 438, -21), (694, 460, -20), (692.5, 484, -23), (695.5, 505, -25), (704, 519.5, -22), (713, 523, -17), (719.5, 518, -13))),
    (9.0, ((632, 382, 0), (656, 371, 1), (675, 377, 3), (690, 392, 6), (699, 411, 7), (701.5, 433, 5), (700, 453, 0), (697.5, 470, -4), (697.5, 486, -5), (700, 503, -2), (703, 520, 3))),
    (12.0, ((633, 384, 0), (657, 377, 4), (672, 384, 7), (684, 398, 9), (691, 418, 10), (691, 442, 11), (687, 466, 12), (685, 490, 11), (688, 513, 7), (695, 532, 1), (696, 548, -4), (690, 559, -5), (680, 565.5, -2))),
    (9.0, ((633, 386, 3), (656, 380, 10), (670, 389, 15), (680, 404, 18), (684, 424, 20), (681.5, 444, 20), (676, 462, 20), (673.5, 478, 22), (677, 491, 27), (688, 500, 31))),
    (8.4, ((635, 389, -2), (655, 386, -5), (666, 395, -8), (673, 411, -10), (673, 432, -11), (669, 454, -12), (665, 476, -12), (664, 497, -12), (668, 515, -12), (676, 528, -12), (679.5, 540, -12), (674, 549, -12))),
    (7.2, ((636, 391, 3), (654, 391, 7), (663, 403, 10), (668, 420, 12), (667, 440, 12), (662, 460, 11), (658, 480, 10), (657, 500, 6), (661, 516, 2), (667, 526, -1))),
    (9.2, ((634, 388, -4), (657, 381, -10), (672, 390, -15), (682, 405, -18), (686, 427, -18), (683, 450, -17), (679, 472, -14), (679, 495, -13), (684, 515, -15), (689, 532, -17), (689, 547, -14))),
    (8.0, ((633, 385, -1), (657, 375, -4), (674, 382, -8), (688, 396, -11), (695, 416, -12), (696, 438, -11), (693, 460, -9), (690, 482, -9), (693, 502, -11), (699, 518, -14), (703, 536, -11))),
)


def pony(c):
    k, mane = c.k, HairMesh()
    chains = c.side_chains(PONY_CHAINS)
    c.cap(mane, 464, 372, ((372, 7), (382, 18), (403, 34), (436, 30), (454, 13), (464, 0.8)), crown=7.0, count=11)
    c.mane(mane, LEFT, PONY_MANE)
    c.mane(mane, RIGHT, c.other(PONY_MANE, (1,), 420))
    c.ridge(mane, ((441, 299, 1), (452, 314, 2), (461, 328, 1), (467.5, 341.5, 0), (470.5, 350, 0)), 6.4)

    chains.append(("ManeDynCrown", "Head", [tuple(p) for p in c.free(((354, 263, 0), (334, 270, 0), (320, 288, 0)))]))
    c.forelock(mane, (
        (7.6, ((357, 262, 4), (348, 262.5, 11), (339, 267.5, 20), (332.5, 275, 28), (329, 283, 35), (327, 289.5, 41), (324.5, 291.5, 47)), 0, 0.3),
        (9.6, ((357, 263, 3), (347, 263.5, 8), (336, 268.5, 14), (327.5, 277, 19.5), (322, 287, 23.5), (318.5, 298, 25), (318, 310, 24)), 2, 0.1, 1.4),
        (7.6, ((356, 262, 1), (345, 262, 4), (333.5, 266.5, 8), (324, 274.5, 12), (317.5, 284, 15.5), (312.5, 290.5, 18.5), (305.5, 291.5, 20)), 0, 0.2),
        (8.2, ((358, 267, 4), (350, 269, 13), (344, 275, 20), (340, 283, 25), (335.5, 291.5, 28), (329, 298.5, 29)), 4, 0.0, 2.4),
        (7.6, ((357, 262, -4), (348, 262.5, -11), (339, 267.5, -20), (332.5, 275, -28), (329, 283, -35), (327, 289.5, -41), (324.5, 291.5, -47)), 3, -0.3),
        (9.6, ((357, 263, -3), (347, 263.5, -8), (336, 268.5, -14), (327.5, 277, -19.5), (322, 287, -24), (319, 298.5, -26), (319.5, 312, -25)), 1, -0.1, 1.4),
        (7.6, ((356, 262, -1), (345, 262, -4), (333.5, 266.5, -8), (324.5, 275, -12), (319, 285, -15), (315.5, 292.5, -17), (309.5, 295, -18)), 1, -0.2),
        (8.2, ((358, 267, -4), (350, 269, -13), (344, 275, -20), (340, 283, -25), (335.5, 291.5, -28), (330, 300, -29)), 0, 0.0, 2.4),
        (9.4, ((384, 268, 0), (374, 262, 0), (364, 259, 0), (354, 259.5, 0), (345, 263, 0)), 4, 0.0),
    ))
    c.tail(mane, chains, PONY_TAIL, (14.0, 15.0), PONY_LOCKS)
    return chains, {"Mount_Mane": mane, "Mount_FurCollar": ground_ruff.build(c, chains), "Mount_Fetlocks": ground_wing.build(c)}


# --------------------------------------------------------------------------------------------------
# Horse: dark wavy mane in two tiers, forelock parted over the star, high plume tail. No fetlock hair, no chest fur
# --------------------------------------------------------------------------------------------------

HORSE_MANE = (
    ("under", 6.6, ((415, 290), (424, 307), (429, 320), (429.5, 331), (422.5, 339.5)), dict(flick=5)),
    ("under", 6.0, ((426, 303), (433, 321), (435, 337), (438.5, 349), (444, 357.5))),
    ("under", 8.4, ((436, 309), (445, 327), (449.5, 344), (450, 357), (442, 369.5)), dict(flick=6)),
    ("under", 8.2, ((449, 323), (458, 341), (463, 356), (463, 371.5)), dict(flick=2)),
    ("under", 6.2, ((461, 336), (469, 350), (474, 361), (475, 371))),
    ("over", 6.6, ((371, 254), (383, 253), (391.5, 262), (394.5, 275), (395.5, 287), (399.5, 296), (406, 301.5)), dict(both=dict(cross=-3.2, root=0.45))),
    ("over", 11.0, ((386, 250), (399, 260), (407, 275), (411.5, 290), (417.5, 303), (418.5, 314), (411, 322)), dict(flick=5)),
    ("over", 11.0, ((399, 254.5), (412, 262), (421, 275), (426, 290), (431.5, 302), (438.5, 308.5), (447, 310.5)), dict(flick=3)),
    ("over", 10.6, ((414, 257.5), (427, 268.5), (436, 283), (440.5, 299), (443.5, 315), (448.5, 329), (455, 337.5))),
    ("over", 10.2, ((428, 267), (441, 279.5), (449.5, 295), (453.5, 311), (456, 325), (460, 336), (466, 342)), dict(flick=4)),
    ("over", 8.8, ((441, 278), (453, 291.5), (461, 307), (464, 323), (465, 338), (467, 350), (472.5, 358)), dict(height=3.8)),
    ("over", 7.6, ((454, 290.5), (466, 305), (473, 321), (475, 337), (474.5, 351), (477, 363)), dict(height=3.4)),
    ("over", 6.2, ((467, 311), (477, 325), (482, 338), (482, 347), (484.5, 354)), dict(height=3.2)),
)
HORSE_CHAINS = (((390, 250), (405, 270), (412, 292), (419, 312), (419, 330)), ((421, 262), (437, 284), (443, 308), (447, 330), (449, 350)), ((449, 285), (463, 308), (466, 330), (468, 352)))
HORSE_TAIL = ((646, 389), (674, 382), (692, 386), (705, 397), (712, 413), (714, 432), (712, 452), (709, 472), (707, 492), (709, 512), (715, 532))
HORSE_LOCKS = (
    (9.0, ((645, 386, 2), (668, 378, 5), (690, 377, 9), (706, 381, 13), (718, 392, 16), (726, 409, 18), (728, 430, 19), (726, 452, 18), (725, 472, 20), (729, 487, 27), (737, 496, 32), (748, 499, 34))),
    (8.8, ((646, 387, -3), (670, 379, -9), (692, 379, -14), (709, 387, -18), (720, 402, -21), (725, 422, -21), (724, 444, -20), (722, 466, -19), (724, 486, -24), (731, 506, -27), (738, 524, -23), (741, 542, -20), (735, 561, -18))),
    (9.0, ((647, 386, 0), (672, 376, 1), (692, 375, 3), (709, 382, 5), (722, 396, 6), (729, 414, 6), (731, 434, 4), (729, 456, 0), (727, 476, -4), (727, 494, -2), (732, 510, 4))),
    (12.0, ((648, 389, 0), (674, 384, 4), (692, 386, 6), (706, 396, 8), (714, 412, 9), (716, 434, 10), (714, 456, 10), (712, 478, 9), (712, 500, 8), (717, 522, 3), (723, 544, -5), (724, 563, -11), (718, 578, -14), (708, 589, -16))),
    (9.2, ((649, 390, 4), (672, 386, 10), (688, 390, 15), (700, 401, 18), (708, 417, 20), (709, 438, 20), (706, 460, 18), (702, 482, 19), (701, 502, 24), (705, 520, 28), (710, 536, 26), (710, 550, 20), (703, 562, 14))),
    (8.6, ((650, 392, -2), (672, 390, -5), (686, 396, -8), (696, 407, -10), (701, 424, -11), (701, 444, -12), (697, 464, -12), (692, 484, -12), (691, 504, -12), (695, 520, -12), (702, 538, -11))),
    (7.6, ((650, 392, 3), (673, 390, 7), (687, 396, 10), (697, 408, 12), (702, 426, 12), (701, 446, 12), (697, 466, 11), (693, 486, 10), (692, 506, 6), (698, 525, 1))),
    (9.4, ((649, 390, -4), (672, 386, -10), (689, 390, -15), (702, 401, -18), (711, 417, -19), (713, 438, -18), (711, 460, -16), (707, 482, -14), (707, 504, -15), (712, 526, -17), (717, 546, -18), (715, 563, -14))),
    (8.2, ((647, 387, -1), (672, 378, -4), (692, 378, -8), (709, 387, -11), (720, 403, -13), (726, 423, -13), (726, 446, -11), (723, 468, -9), (721, 490, -9), (724, 510, -12), (730, 528, -15), (731, 547, -13))),
)


def horse(c):
    k, mane = c.k, HairMesh()
    chains = c.side_chains(HORSE_CHAINS)
    c.cap(mane, 476, 366, ((366, 6), (376, 9), (388, 20), (410, 36), (448, 30), (466, 12), (476, 0.8)), crown=6.0, count=11)
    c.mane(mane, LEFT, HORSE_MANE)
    c.mane(mane, RIGHT, c.other(HORSE_MANE, (1, 12), 425))
    c.ridge(mane, ((451, 292, 1), (465, 308, 2), (476, 325, 1), (485, 340, 0), (491, 349, 0)), 6.6)

    chains.append(("ManeDynCrown", "Head", [tuple(p) for p in c.free(((360, 250, 0), (340, 262, 0), (328, 280, 0)))]))
    c.forelock(mane, (
        (8.0, ((363, 246.5, 4), (354, 248, 10), (345, 253, 17), (337.5, 259, 24), (331, 264.5, 30), (325.5, 267, 35), (321, 265, 39)), 0, 0.3),
        (10.6, ((364, 247, 3), (355, 249, 8), (346, 255, 14.5), (339, 263, 21), (333.5, 272, 26), (329.5, 282, 29), (328.5, 292.5, 29.5)), 2, 0.1, 1.4),
        (8.0, ((363, 247, 1), (353.5, 248, 4), (345, 253.5, 8), (339, 261, 13), (335, 269.5, 18), (333, 277, 22)), 0, 0.2),
        (8.4, ((364, 251, 4), (355, 256, 13), (347.5, 262, 19), (341, 269, 24), (336, 277, 27), (332, 286, 28)), 4, 0.0, 2.4),
        (8.0, ((363, 246.5, -4), (354, 248, -10), (345, 253, -18), (337, 259.5, -25), (330.5, 264, -32), (325, 266, -37), (320.5, 263.5, -41)), 3, -0.3),
        (10.6, ((364, 247, -3), (355, 249, -8), (346, 255, -15.5), (338.5, 263.5, -22), (332.5, 273, -27), (328.5, 284, -29.5), (328.5, 295, -28.5)), 1, -0.1, 1.4),
        (8.0, ((363, 247, -1), (353.5, 248, -4), (345, 253.5, -8), (338.5, 261.5, -13), (334.5, 270.5, -18), (332, 279, -21)), 1, -0.2),
        (8.4, ((364, 251, -4), (355, 256, -13), (347, 262, -19.5), (340.5, 270, -24.5), (335, 278.5, -27.5), (331, 288, -28)), 0, 0.0, 2.4),
        (9.0, ((398, 259, 0), (385, 252, 0), (372, 248, 0), (361, 247, 0), (352, 250, 0)), 4, 0.0),
    ))
    c.tail(mane, chains, HORSE_TAIL, (14.0, 15.0), HORSE_LOCKS)
    return chains, {"Mount_Mane": mane}


# --------------------------------------------------------------------------------------------------
# Unicorn: orchid mane in two tiers with pink tips, twin ribbons beside the horn, cascade tail, wings at the fetlocks
# --------------------------------------------------------------------------------------------------

UNICORN_MANE = (
    ("under", 4.6, ((390, 288), (399, 308), (401, 324), (403, 337), (411, 349.5))),
    ("under", 8.0, ((402, 298), (411, 320), (418, 340), (419, 355), (414, 366), (405, 370.5)), dict(flick=7)),
    ("under", 6.2, ((413, 310), (423, 335), (428, 354), (430, 370), (423, 382.5))),
    ("under", 8.8, ((424, 318), (435, 342), (441, 362), (440, 381), (444, 395), (452, 400.5)), dict(flick=5)),
    ("under", 6.6, ((437, 332), (446, 352), (450, 370), (453, 383), (460, 390.5))),
    ("over", 6.8, ((361, 269), (368, 266), (377, 266.5), (383.5, 273), (386, 285), (386.5, 298), (392, 312.5)), dict(both=dict(cross=-3.2, root=0.40))),
    ("over", 11.4, ((381, 262.5), (393, 268.5), (400, 281), (401.5, 296), (404, 310), (411, 319), (420, 321.5)), dict(flick=5)),
    ("over", 11.2, ((395, 267.5), (408, 276.5), (416, 291), (418.5, 308), (422, 324), (430, 336.5), (441, 342))),
    ("over", 10.4, ((411, 276.5), (424, 287.5), (431.5, 303), (434, 320), (437.5, 335), (445, 346), (454, 350)), dict(flick=5)),
    ("over", 9.2, ((426, 289), (438, 302), (444.5, 318), (446.5, 335), (449, 349), (454, 358), (461, 362))),
    ("over", 7.8, ((441, 306), (451, 321), (456, 337), (457, 353), (458, 367), (464, 377))),
    ("over", 6.2, ((452, 324), (460.5, 337), (464.5, 350), (465, 360), (468, 368))),
)
UNICORN_CHAINS = (((384, 262), (398, 282), (402, 305), (410, 330), (416, 352)), ((413, 278), (428, 300), (434, 328), (438, 358), (441, 384)), ((440, 306), (453, 326), (457, 348), (456, 370)))
UNICORN_TAIL = ((626, 389), (648, 380), (662, 384), (674, 395), (681, 411), (683, 430), (681, 450), (677, 470), (674, 490), (677, 508), (683, 528))
UNICORN_LOCKS = (
    (8.8, ((627, 384, 2), (650, 372.5, 6), (668, 374.5, 10), (684, 386, 13), (695, 402, 16), (699, 422, 18), (698, 444, 18), (696, 464, 20), (700, 478, 26), (708, 486, 33), (718, 487, 38))),
    (8.4, ((629, 385, -3), (654, 375, -9), (672, 380, -15), (686, 394, -20), (694, 414, -22), (695, 440, -21), (692, 462, -20), (693, 482, -25), (701, 500, -27), (712, 516, -22), (718, 532, -15), (713, 546, -22))),
    (9.0, ((631, 384, 0), (656, 372, 1), (674, 378, 3), (688, 392, 6), (697, 410, 7), (700, 432, 5), (699, 452, 0), (697, 472, -4), (695, 488, 0), (693, 503, 9))),
    (11.6, ((631, 388, 0), (656, 380, 4), (670, 386, 7), (682, 400, 9), (688, 420, 10), (686, 445, 11), (683, 470, 12), (682, 492, 11), (687, 515, 7), (693, 538, 0), (692, 560, -4), (695, 575, -1), (705, 584, 8))),
    (9.0, ((632, 390, 4), (656, 383, 10), (670, 392, 15), (679, 408, 18), (682, 430, 19), (678, 452, 18), (673, 474, 20), (670, 494, 26), (673, 514, 30), (682, 531, 25), (688, 544, 15), (685, 553, 11), (676, 555, 12))),
    (8.4, ((633, 392, -2), (654, 392, -5), (663, 401, -8), (669, 415, -10), (669, 435, -11), (665, 455, -12), (660, 474, -12), (658, 494, -12), (661, 510, -12), (668, 521, -12), (679, 529, -12))),
    (7.4, ((633, 392, 3), (655, 391, 7), (665, 401, 10), (671, 416, 12), (671, 437, 12), (667, 458, 11), (662, 478, 10), (659, 497, 6), (660, 512, 2), (667, 525, -2))),
    (9.0, ((632, 389, -4), (656, 382, -10), (671, 390, -15), (681, 405, -18), (685, 427, -18), (682, 450, -17), (677, 472, -14), (676, 495, -13), (682, 516, -15), (688, 533, -17), (689, 549, -14))),
    (7.8, ((631, 386, -1), (656, 375.5, -4), (673, 382, -8), (687, 396, -11), (694, 415, -12), (695, 437, -11), (692, 458, -9), (689, 480, -9), (692, 500, -11), (699, 516, -14), (703, 534, -11))),
)


def unicorn(c):
    k, mane = c.k, HairMesh()
    chains = c.side_chains(UNICORN_CHAINS)
    c.cap(mane, 460, 377, ((377, 7), (385, 20), (405, 34), (436, 28), (451, 11), (460, 0.8)), crown=6.0, count=11)
    c.mane(mane, LEFT, UNICORN_MANE)
    c.mane(mane, RIGHT, c.other(UNICORN_MANE, (2, 11), 420))
    c.ridge(mane, ((436, 304, 1), (447, 317, 2), (456, 331, 1), (463.5, 344, 0), (468, 351, 0)), 6.4)

    # Twin ribbons, parted by the horn
    chains.append(("ManeDynCrown", "Head", [tuple(p) for p in c.free(((349, 264, 0), (330, 278, 0), (318, 298, 0)))]))
    c.forelock(mane, (
        (9.5, ((356, 266, 3), (348, 266, 9), (342, 271.5, 15), (340.5, 280, 21), (343, 290, 26), (349, 300, 31), (353.5, 311, 34)), 0, 0.3),
        (9.0, ((354, 264, -3), (345, 266, -9), (337.5, 272, -15), (330, 281, -22), (322, 290, -30), (314, 296.5, -37), (306, 296, -43)), 3, -0.3),
        (5.5, ((349, 268, 7), (342, 277, 13), (340, 287, 18), (343, 295, 23), (347, 299.5, 26)), 0, 0.2),
        (5.5, ((349, 267, -8), (338, 275, -15), (328, 286, -22), (320.5, 296, -28), (316.5, 305, -31), (318, 313, -31)), 1, -0.2),
        (9.4, ((372, 267, 0), (362, 263.5, 0), (352, 263.5, 0), (344, 267.5, 0), (338, 273.5, 0)), 1, 0.0),
    ))
    c.tail(mane, chains, UNICORN_TAIL, (14.0, 15.0), UNICORN_LOCKS)
    return chains, {"Mount_Mane": mane, "Mount_Fetlocks": ground_wing.build(c)}


# --------------------------------------------------------------------------------------------------
# Kirin: cloud mane with flames that curl up from the crest, one scroll between the antlers, two rows of ivory chest fur
# --------------------------------------------------------------------------------------------------

KIRIN_MANE = (
    ("under", 5.6, ((428, 312), (437, 328), (441, 342), (438, 352), (442, 361))),
    ("over", 7.6, ((371, 268), (381, 267.5), (392, 272.5), (400.5, 283), (403, 295), (399.5, 306), (397.8, 314), (400.5, 319.5), (405, 321)), dict(flick=3, both=dict(cross=-3.0, root=0.5, v=(0.20, 0.72)))),
    ("over", 9.8, ((398, 276), (408, 282.5), (414.5, 291), (417.5, 302), (417.5, 313.5)), dict(stamp=SCROLL, v=(0.04, 0.98), belly=0.74, power=2.0, blunt=0.5, near=12.0, far=17.0)),
    ("over", 8.0, ((410, 284), (421, 299), (430, 314), (432, 326), (427.5, 337), (424.8, 345), (426.5, 350.5), (431.5, 352.5)), dict(flick=3)),
    ("over", 7.0, ((423, 293), (435, 308), (443.5, 324), (447, 338), (446, 349), (441, 357.5), (434.5, 360.5)), dict(flick=3, near=3.0)),
    ("over", 7.6, ((436, 304), (446, 320), (451.5, 335), (453.5, 346), (458, 354), (466.5, 355.5)), dict(flick=2, near=2.0)),
)
KIRIN_CHAINS = (((385, 266), (397, 282), (403, 300), (408, 318), (414, 334)), ((408, 278), (425, 300), (430, 320), (429, 336), (432, 350)), ((429, 300), (443, 319), (448, 336), (450, 352)))
KIRIN_FLAMES = (  # half width, line of (sx, sy, w) that sweeps back from the crest and curls up
    (5.6, ((380, 271, 3), (392, 273.5, 5), (402, 275, 7), (410, 274, 8), (414.2, 270, 9), (413.2, 265.5, 9))),
    (10.4, ((390, 276, 4), (405, 282, 8), (419, 290, 11), (431, 296, 13), (440, 296.3, 14), (445.8, 291.5, 14), (445.6, 285.5, 14), (442, 281.5, 14))),
    (10.4, ((408, 288, 5), (423, 298.5, 8), (436, 312, 11), (446, 323.5, 13), (454.5, 326.3, 14), (461.2, 321.5, 14), (461.6, 315, 14), (457.5, 310.5, 14))),
    (8.6, ((426, 304, 5), (440, 318.5, 8), (451, 334, 10), (458.5, 345, 11), (464.3, 348.4, 11), (469, 345.4, 11), (468.4, 341.5, 11))),
)
KIRIN_TAIL = ((618, 394), (645, 382), (660, 385), (672, 396), (679, 411), (682, 429), (681, 448), (678, 466), (676, 484), (679, 502), (685, 520))
KIRIN_LOCKS = (
    (9.6, ((619, 390, 2), (646, 373, 6), (664, 369.5, 9), (680, 375, 12), (692, 385, 13), (703, 392, 13), (711.5, 390, 12), (715, 382, 11)), dict(rings=14)),
    (11.0, ((620, 390, -3), (650, 376, -6), (672, 379, -10), (688, 390, -13), (697, 406, -14), (701, 424, -14), (703, 440, -15), (710, 451, -18), (718.5, 451.5, -20), (723, 443, -21))),
    (11.2, ((620, 390, 3), (650, 378, 9), (672, 382, 14), (686, 394, 17), (693, 411, 19), (696, 430, 20), (696, 450, 20), (698, 468, 22), (705, 483, 27), (715.5, 487, 30), (723, 477, 31))),
    (14.5, ((621, 394, 0), (650, 382, 3), (668, 386, 6), (680, 399, 8), (685, 418, 9), (685, 440, 9), (682, 462, 8), (682, 484, 6), (687, 505, 2), (695, 524, -2), (698, 540, -4), (694, 552, -2), (683, 557, 2))),
    (11.4, ((620, 391, 0), (650, 373, 1), (674, 377, 1), (688, 390, 0), (695, 408, -2), (697, 428, -4), (695, 450, -4), (693, 472, -2), (697, 492, 1), (706, 508, 3), (711, 522, 3), (704, 537, 2))),
    (7.6, ((622, 396, 1), (647, 389, 2), (661, 395, 4), (669, 408, 5), (671.5, 423, 6), (668, 434, 6), (660.5, 433.5, 6), (659, 425, 6)), dict(rings=14)),
    (10.0, ((622, 397, -2), (649, 389, -5), (664, 397, -8), (671, 413, -10), (670, 433, -12), (664, 453, -13), (658, 471, -12), (656, 489, -11), (659, 504, -9), (670, 512, -7))),
    (11.6, ((622, 395, 5), (653, 385, 11), (668, 394, 16), (677, 409, 19), (679, 430, 21), (674, 452, 22), (669, 474, 22), (669, 494, 22), (675, 513, 20), (684, 524, 16), (684, 535, 12), (674.5, 540, 9))),
    (10.8, ((622, 395, -5), (653, 385, -11), (669, 394, -16), (678, 410, -18), (681, 431, -18), (678, 453, -17), (675, 474, -16), (676, 494, -18), (683, 512, -21), (691, 527, -20), (695, 543, -16))),
)
KIRIN_RUFF = (  # half width, root and tip as (degrees around the neck from its front, sy), share of the fur's depth, outward swing of the tip
    # lower row
    (9.0, (84, 396), (78, 416), 0.80, 7), (9.0, (64, 398), (58, 425), 0.76, 7), (8.8, (46, 402), (40, 433), 0.74, 6), (8.6, (29, 406), (24, 440), 0.76, 5), (8.4, (14, 408), (9, 445), 0.80, 3),
    (8.8, (0, 408), (0, 451), 0.86, 0),
    # tufts that point up beside the throat, then the upper row
    (6.4, (78, 390), (86, 366), 0.80, 4),
    (8.6, (88, 379), (98, 405), 1.45, 11), (8.8, (68, 380), (71, 413), 1.18, 8), (8.6, (49, 382), (46, 417), 1.06, 6), (8.6, (32, 383), (26, 421), 1.04, 4), (8.6, (16, 383), (10, 426), 1.06, 3), (9.2, (0, 382), (0, 432), 1.12, 0),
)


def kirin(c):
    k, mane = c.k, HairMesh()
    chains = c.side_chains(KIRIN_CHAINS)
    c.cap(mane, 459, 374, ((374, 7), (384, 18), (405, 30), (434, 25), (449, 10), (459, 0.8)), crown=5.0, count=10)
    c.mane(mane, LEFT, KIRIN_MANE, rings=14)
    c.mane(mane, RIGHT, c.other(KIRIN_MANE, (0,), 420), rings=13)
    c.ridge(mane, ((378, 266, 0), (396, 270, 0), (412, 281, 0), (426, 293, 0), (438, 307, 0)), 7.0, last=False)
    c.ridge(mane, ((428, 297, 0), (440, 311, 0), (452, 327, 0), (464, 345, 0), (473, 358, 0)), 6.4)
    for side in (LEFT, RIGHT):
        for i, (width, line) in enumerate(KIRIN_FLAMES):
            line = [(sx + (side > 0) * 1.5, sy, -side * w) for sx, sy, w in line]
            w = c.hang(side, line[1][0], start=0.30, full=1.0, gain=0.45, reach=0.6)
            mane.lock(c.free(line), width * k, 4.6 * k, lambda p, side=side: unit((side, 0.0, 0.45)), w, rings=15 if i else 12, bends=0.75, sides=3, stamp=TAIL[(i + (side > 0)) % 3], v0=0.05, v1=0.92, root=0.80,
                      belly=0.15, power=1.9, cup=0.20, tile=-side * 0.15, flip=side > 0, surf=c.surf, gap=(9.0, 8.5, 8.0, 5.0)[i] * k, free=0.15, soft=0.80)

    # Cloud scroll between the antlers
    chains.append(("ManeDynCrown", "Head", [tuple(p) for p in c.free(((356, 269, 0), (338, 270, 0), (328, 288, 0)))]))
    c.forelock(mane, (
        (11.0, ((367, 269, 2), (355, 266.5, 2), (344, 268, 0), (335.5, 273.5, -3), (330, 281.5, -5), (327.5, 290, -4), (324.5, 297.5, -1), (320, 299.5, 1), (316, 293.5, 1)), 2, 0.1),
        (9.0, ((366, 271, 5), (355, 270, 9), (345, 273, 12), (337, 279, 12), (331.5, 287, 9.5), (328, 295, 5)), 0, 0.0, 2.2),
        (9.0, ((366, 271, -5), (355, 270, -9), (345, 273, -13), (337, 279.5, -14.5), (331.5, 288, -12), (328, 296, -8)), 0, 0.0, 2.2),
        (7.0, ((362, 268, 0), (352, 267, 3), (343, 270.5, 7), (336.5, 277.5, 7.5), (333, 286, 4)), 1, 0.0),
        (4.0, ((360, 268, -2), (352, 264.5, -3), (346, 262.5, -5), (343, 259.5, -6.5), (343.5, 256.5, -6.5)), 3, 0.0),
    ))
    c.tail(mane, chains, KIRIN_TAIL, (13.5, 14.5), KIRIN_LOCKS, look=dict(belly=0.35, power=1.8, root=0.50, rings=15))

    # Chest fur
    ruff, chest = HairMesh(cols=4), []
    for sy in (392, 415, 440):
        z = c.t.at(0, sy)[2]
        chest.append((0.0, c.surf.front(0.0, z) + 5 * k, z))
    chains.append(("ManeDynBrisket", "Chest", chest))
    hang = chain_weight(c.skin, "ManeDynBrisket", 2, start=0.25, gain=0.28)
    axis = c.t.at(414, 400)[1]

    def outward(p):
        return unit((p[0], p[1] - axis, 0.0))

    for i, (width, root, tip, deep, swing) in enumerate(KIRIN_RUFF):
        for side in (LEFT, RIGHT) if root[0] else (LEFT,):
            path = []
            for f, share, out in ((0.0, -0.30, 0.0), (0.30, 0.62, -0.25), (0.64, 1.0, -0.20), (1.0, 1.25, 1.0)):
                turn, sy = (root[j] + (tip[j] - root[j]) * f for j in (0, 1))
                turn += swing * out
                way = np.array([side * math.sin(math.radians(turn)), math.cos(math.radians(turn)), 0.0])
                skin = c.surf._ray(np.array([0.0, axis, c.t.at(0, sy)[2]]) + way, -way)
                path.append(skin + way * (3.0 + 7.0 * max(0.0, way[1])) * share * (deep if share > 0 else 1.0) * k)
            cell = 3 + (i + (side > 0)) % 4 if root[1] > 392 else (i + (side > 0)) % 3  # the lower row lies in the shade of the upper one
            ruff.lock(path, width * k, 3.4 * k, outward, hang, ts=(0, 0.24, 0.50, 0.76, 1.0), sides=3, stamp=cell, v0=0.02, v1=0.98, root=0.50, belly=0.34, power=1.45,
                      cup=0.20, twist=side * 0.10, bury=2, surf=c.surf, gap=0.6 * k, free=0.25, soft=0.8)
    return chains, {"Mount_Mane": mane, "Mount_FurCollar": ruff, "Mount_Fetlocks": ground_wing.build(c)}
