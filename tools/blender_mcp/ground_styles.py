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

    def drape(self, side, line, near=2.4, far=6.0, cross=2.0, roots=True, flick=0.0, height=0.0, roll=0.0, tuck=0.0, dive=None):
        """Path of a lock that leaves the crest of the neck and falls along (sx, sy) on one side.

        near, far  distance from the neck at the crest and at the tip     cross  how far the root lies beyond the middle, or
                   short of it if negative
        flick      how much further the tip swings away from the neck     height  how far the crest of the lock is lowered
        roll       how far the lock reaches down the other side, so that the crest carries one thick roll of hair
        tuck       the same for the side whose locks come out from under that roll
        dive       how deep the root lies below the crest
        """
        k, q = self.k, np.array([self.t.at(sx, sy) for sx, sy in line])
        x = [self.surf.side(y, z, side) for _, y, z in q]
        for i in range(1, len(x)):  # the hair hangs; it does not follow hollows under the jaw or the shoulder
            x[i] = max(x[i], 0.985 * x[i - 1])
        s = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(q[:, 1:], axis=0), axis=1))])
        s /= s[-1]
        pts = [np.array([side * (a + (near + (far - near) * f + flick * max(0.0, f - 0.62) ** 1.5 * 4.27) * k), y, z]) for a, f, (_, y, z) in zip(x, s, q)]
        if roots:
            y, z = self._crest(q[0][1] + 2.0 * k)
            pts.insert(0, np.array([-side * max(cross, -0.5) * k, y, z - (dive or (4.5 if cross > 0 else 8.0)) * k]))
            top = pts[1]  # the drawing shows the outer side of the lock, `height` above this line
            pts[1] = np.array([side * max(0.4, -cross) * k, top[1], max(self._crest(top[1])[1] + 2.0 * k, top[2] - height * k)])
            if tuck:  # out from under the roll of the other side, and down at once
                fine = curve(q, np.linspace(0, 1, 80))
                deep = np.array([self._crest(p[1])[1] - p[2] for p in fine]) / k
                j = int(np.argmax(deep > min(tuck, 0.45 * float(deep.max()))))
                y1 = fine[j][1]
                y0 = y1 + 0.45 * (q[0][1] - y1)
                pts = [np.array([side * 0.5 * k, y0, self._crest(y0)[1] + 1.0 * k])]
                for f, low, up in ((0.35, 0.22, 0.8), (0.70, 0.55, 1.8)):
                    y = y0 + (y1 - y0) * f
                    z = self._crest(y)[1] - low * deep[j] * k
                    pts.append(np.array([side * (self.surf.side(y, z, side) + up * k), y, z]))
                hang = [np.array([side * (a + (near + (far - near) * f + flick * max(0.0, f - 0.62) ** 1.5 * 4.27) * k), y, z]) for a, f, (_, y, z) in zip(x, s, q)]
                pts += [p for p in hang if self._crest(p[1])[1] - p[2] > deep[j] * k]
            if roll:  # a wide round arch: over a narrow one the locks would bend like roof tiles
                roll *= 1.0 - 0.6 * float(smoothstep(436, 456, line[0][0]))  # toward the withers it closes
                over = min(max(2.0 * k, pts[1][2] - self._crest(pts[1][1])[1]), 9.0 * k)
                fine = curve(q, np.linspace(0, 1, 80))
                j = int(np.argmax([self._crest(p[1])[1] - p[2] > 9.0 * k for p in fine]))
                y0, y1 = q[0][1] + 5.0 * k, fine[j][1]
                down = [p for p in pts[2:] if self._crest(p[1])[1] - p[2] > 13.0 * k]
                join = side * (self.surf.side(y1, fine[j][2], side) + near * k)
                pts = []
                for f, across, high in ((0.0, -1.0, -6.0 * k), (0.18, -0.84, 0.0), (0.38, -0.40, 0.90 * over), (0.60, 0.22, 1.05 * over), (0.80, 0.72, 0.35 * over)):
                    y = y0 + (y1 - y0) * f
                    pts.append(np.array([side * across * roll * k if across < 0.5 else 0.72 * join, y, self._crest(y)[1] + high]))
                pts += [np.array([join, y1, fine[j][2]])] + down
        else:
            pts.insert(0, pts[0] - self.out(pts[0]) * 6.0 * k)
        return pts

    def beside(self, line, d, stretch=1.0):
        """The same lock `d` pixels further down the crest, with a longer or shorter fall."""
        x0, y0 = line[0]
        dy = self.crest(x0 + d) - self.crest(x0)
        n = len(line) - 1
        return tuple((x + d, y0 + dy + (y - y0) * (1.0 + (stretch - 1.0) * i / n), *wide) for i, (x, y, *wide) in enumerate(line))

    def outline(self, places, line, at):
        """Half width of a lock as callable(p), from its drawn line, whose points end in the half width there; before the first
        one that does, the width stays the same. `places` are the points that `at` compares p with."""
        s, q = np.linspace(0, 1, 120), np.asarray(places, float)
        fine = curve(np.column_stack([q, np.zeros((len(q), 3 - q.shape[1]))]), s)[:, :q.shape[1]]
        far = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])
        given = [(f, p[-1]) for f, p in zip(far / far[-1], line) if len(p) == len(line[-1])]
        wide = np.interp(s, *np.array(given).T) * self.k
        return lambda p: float(wide[int(np.argmin(np.sum((fine - at(p)) ** 2, axis=1)))])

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
        In the middle it stands `crown` higher, one height or pairs of column and height, and fills the space under the
        locks that arch over the crest."""
        k, rows = self.k, []
        rx, rl = np.array(reach, float).T
        cx, ch = np.array(crown, float).T if np.ndim(crown) else (np.zeros(1), np.full(1, crown))
        for sx in np.linspace(sx0, sx1, count):
            y, zc = self._crest(self.t.at(sx, 0)[1])
            r, row = float(np.interp(sx, rx, rl)) * k, []
            for a in np.linspace(-1.0, 1.0, columns):
                side = LEFT if a < 0 else RIGHT
                z = zc - r * abs(a) ** 1.25
                p = np.array([side * (0.0 if abs(a) < 1e-6 else self.surf.side(y, z - 0.002, side)), y, z])
                full = (min(1.0, r / (12.0 * k)) if len(cx) == 1 else 1.0) * float(np.interp(sx, cx, ch)) * (1.0 - min(1.0, 1.4 * abs(a)))
                row.append(p + self.out(p) * (-2.4 if abs(a) > 0.99 else lift + full) * k)
            rows.append(row)
        mesh.shell(rows, self.out, lambda t, p: self.skin(p))

    def mane(self, mesh, side, tiers, **look):
        """Locks of one side. tiers: rows of (kind, half width, line, settings), where kind is a key of KINDS. `both` among
        the settings holds for the lock on the other side too, `look` for all locks. With `mass` the broad locks grow out of
        one closed sheet that lies over the crest; where the points of their lines have a third number, it is the half
        width there. `curl` is a rolled-up lock on top of one: picture, height, how many of its points stand on a wall, and
        points (sx, sy, half width) counted from the fourth point of the lock's line."""
        k = self.k
        look = dict(look)
        mass = MASS if look.pop("mass", False) else {}
        joined, curls = [], []
        for i, (kind, width, line, *more) in enumerate(tiers):
            o = dict(KINDS[kind], **dict(mass.get(kind, {}), **(look.get(kind) or {})))
            o.update({n: x for n, x in look.items() if n not in KINDS})
            o.update(more[0] if more else {})
            o.update(o.pop("both", {}))
            drawn, line = line, tuple(p[:2] for p in line)
            half = self.outline(line, drawn, lambda p: self.t.pixel(np.asarray(p, float))[0][:2]) if len(drawn[-1]) > 2 else None
            path = self.drape(side, line, o["near"], o["far"], o["cross"], o["roots"], o["flick"], o["height"] + (5.0 if side > 0 else 0.0), o.get("roll", 0.0), o.get("tuck", 0.0), o.get("dive"))
            calm = 1.0 - 0.45 * float(smoothstep(432, 456, line[0][0]))  # the rider's hands are at the withers
            w = self.hang(side, line[0][0], start=o["start"], full=o["full"], gain=o["gain"] * calm, reach=o["reach"])
            stamp, (v0, v1), ts = o.get("stamp", o["cells"][(3 * i + (side > 0)) % len(o["cells"])]), o["v"], o.get("ts")
            if o.get("curl"):
                curls.append((o["curl"], line[3]))
            if o.get("fleece"):
                joined.append((dict(points=path, width=width * k, weight=w, stamp=stamp, v0=v0, v1=v1, belly=o["belly"], power=o["power"], blunt=o.get("blunt", 1.0), **(dict(half=half) if half else {})), o["fleece"], kind))
                continue
            mesh.lock(path, width * k, o["height"] * k, self.out, w, sides=o["sides"], rings=o["rings"], bends=0.75, stamp=stamp,
                      v0=v0, v1=v1, root=o["root"], belly=o["belly"], power=o["power"], blunt=o.get("blunt", 1.0), cup=o["cup"], dome=o["dome"],
                      tile=side * o["tile"], flip=side > 0, surf=self.surf, gap=o["gap"] * k, free=o["free"], soft=o["soft"], bare=o.get("bare", 0.0), ts=ts)
        for kind in ("under", "over"):
            group = [q for q in joined if q[2] == kind]
            if group:
                o = {n: x * k if n in ("ridge", "groove", "over", "under", "edge", "gap") else x for n, x in group[0][1].items()}
                mesh.fleece([lock for lock, *_ in group], self.out, surf=self.surf, **dict(dict(fold=(5.0 * k, 4.0 * k)), **o))
        for (stamp, height, rim, points), (sx, sy) in curls:
            on = [(y, z) for _, y, z in (self.t.at(sx + dx, sy + dy) for dx, dy, _ in points)]
            mesh.ribbon([(side * (self.surf.side(y, z, side) + 12.0 * k), y, z) for y, z in on], [w * k for *_, w in points], self.out, side=side, height=height * k, rim=rim,
                        stamp=stamp, v0=0.16, v1=0.80, lap=0.5 * k, sink=1.0 * k)

    def other(self, tiers, leave, behind, longer=1.0, sway=(6, 4)):
        """The locks of the other side: moved down the crest, of other lengths, without the rows `leave`. `longer` stretches the
        broad ones, `sway` is how far two of three tips swing out."""
        out = []
        for i, (kind, width, line, *more) in enumerate(tiers):
            if i not in leave:
                moved = self.beside(line, 5.0 if line[0][0] < behind else 2.0, (0.92, 1.05, 0.96, 0.90)[i % 4] * (longer if kind == "over" else 1.0))
                out.append((kind, width * (1.06 if i % 2 else 0.96), moved, dict(flick=(sway[0], 0, sway[1])[i % 3], both=more[0].get("both", {}) if more else {})))
        return out

    def forelock(self, mesh, locks, still=True):
        """Locks on the forehead: half width, line of (sx, sy, w), cell, twist and, for broad ones that also fill the side
        view, how far they turn to the side. The wind moves them less than the mane, or they would fold up; the last one,
        on top of the head, lies `still`."""
        for i, (width, line, stamp, twist, *wrap) in enumerate(locks):
            weight = chain_weight(lambda p: {"Head": 1.0}, "ManeDynCrown", 2, start=0.20, gain=0.46 if i < len(locks) - 1 or not still else 0.10)
            mesh.lock(self.free(line), width * self.k, 3.8 * self.k, lambda p, wrap=wrap: self.head(p, *wrap), weight, sides=3, rings=12, bends=0.5, stamp=OVER[stamp], v0=0.08, v1=0.90, root=0.55, belly=0.46, power=1.9,
                      cup=0.10, twist=twist, surf=self.surf, gap=1.0 * self.k, free=0.2, soft=0.80)

    def fringe(self, mesh, locks, *, v=(0.06, 0.76), wrap=0.8, belly=0.46, power=1.6, gain=0.65, **sheet):
        """One half of a parted forelock: a closed sheet that falls from the parting and ends in the tips of its locks. Each lock
        is half width, line of (sx, sy, w), with the half width as fourth number where it is drawn, cell and settings, ordered
        from the parting outward. `wrap` is one number or a pair for the drawn far and near side."""
        k, group = self.k, []
        for width, line, stamp, *more in locks:
            o = dict(dict(belly=belly, power=power), **(more[0] if more else {}))
            points = np.array(self.free([p[:3] for p in line]))
            half = dict(half=self.outline(points, line, lambda p: p)) if len(line[-1]) > 3 else {}
            group.append(dict(half, points=points, width=width * k, weight=chain_weight(lambda p: {"Head": 1.0}, "ManeDynCrown", 2, start=0.20, gain=gain), stamp=OVER[stamp], v0=v[0], v1=v[1], belly=o["belly"], power=o["power"], blunt=1.0))
        o = {n: x * k if n in ("ridge", "groove", "over", "under", "edge", "gap") else x for n, x in dict(FRINGE, **sheet).items()}
        turn = (lambda p: wrap) if np.ndim(wrap) == 0 else (lambda p: float(np.interp(-p[0] / k, (-4.0, 6.0), wrap)))
        mesh.fleece(group, lambda p: self.head(p, turn(p)), surf=self.surf, fold=(3.0 * k, 3.0 * k), **o)

    def ridge(self, mesh, line, width, stamp=OVER[2], last=True, cup=0.30):
        """Lock that lies on the crest and closes the mane toward the withers. The tip of the last one comes down to the skin."""
        path = self.free(line)
        for i, p in enumerate(path if last else ()):
            f = i / (len(path) - 1)
            low = self._crest(p[1])[1] + 2.0 * self.k
            path[i] = np.array([p[0], p[1], p[2] + (min(p[2], low) - p[2]) * float(smoothstep(0.35, 1.0, f))])
        mesh.lock(path, width * self.k, 3.6 * self.k, self.out, lambda t, p: self.skin(p), rings=9, sides=3, stamp=stamp, v0=0.05, v1=0.60, root=0.55, belly=0.42, power=1.9,
                  cup=cup, surf=self.surf, gap=0.5 * self.k, free=0.0, soft=0.80)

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

    def plume(self, mesh, chains, rows, locks, *, joints=5, base=0.12, look=None, **bundle):
        """Tail as the sheets draw it: one closed bundle, and locks that lie on it and leave it with their tips.

        rows    outer edge (sx, sy), inner edge (sx, sy), half width, shift to the drawn left side; the last one is the tip
        locks   half width, place around the bundle in degrees (0 behind, 90 on the drawn left side), the shares of the
                bundle's length between which the lock lies on it, and the line of (sx, sy, w) that it takes from there
        """
        k, look = self.k, dict(LOOK, **(look or {}))
        shape = []
        for ox, oy, ix, iy, half, shift in rows:
            shape.append((*self.t.at((ox + ix) / 2, (oy + iy) / 2, -shift), *(0.5 * (self.t.at(ox, oy) - self.t.at(ix, iy))), half * k))
        shape = np.array(shape)
        fine = curve(shape[:, :3], np.linspace(0, 1, 100))
        chains.append(("TailDyn", "Tail_01", [tuple(p) for p in curve(shape[:, :3], np.linspace(base, 0.94, joints + 1))]))

        def near(p):
            return int(np.argmin(np.linalg.norm(fine - p, axis=1)))

        def dock(p):
            a = float(smoothstep(0.0, 1.0, np.clip((fine[0][1] - p[1]) / (14 * k), 0, 1)))
            return {"Pelvis": 1.0 - a, "Tail_01": a}

        follow = chain_weight(dock, "TailDyn", joints, start=base, full=0.50, gain=0.97)

        def weight(t, p):
            """Along the bundle, not along the lock: neighbours bend together."""
            return follow(near(p) / 99.0, p)

        def place(p):
            return near(p) / 99.0

        on = mesh.plume(shape, weight, place, **bundle)
        for i, (width, around, t0, t1, line, *more) in enumerate(locks):
            o = dict(look, **(more[0] if more else {}))
            a = -math.radians(around)
            lie = [on(t0 + (t1 - t0) * f, a, up * k) for f, up in ((0.0, -3.5), (0.16, 0.2), (0.55, 0.8), (1.0, 1.0))]
            path = np.array(lie + self.free(line))

            def facing(p, a=a):
                """Away from the bundle where the lock lies on it, and the same direction further on."""
                t = min(near(p) / 99.0, t1)
                return unit(on(t, a, 0.01) - on(t, a))

            s = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
            mesh.lock(path, width * k, o["height"] * k, facing, weight, rings=o["rings"], bends=0.70, sides=3, stamp=o.get("stamp", TAIL[i % 3]), v0=o["v"][0], v1=o["v"][1], flip=around < 0,
                      root=o["root"], belly=o["belly"], power=o["power"], blunt=o.get("blunt", 1.0), cup=o["cup"], soft=o["soft"], place=place if o.get("place", True) else None, bare=o.get("bare", s[3] / s[-1]), bury=2, lining=o.get("lining", DEEP[i % 3]))
        return on


KINDS = {
    # broad locks that cross the crest and overlap like tiles
    "over": dict(near=5.0, far=13.0, flick=0.0, cross=5.0, roots=True, start=0.20, full=0.95, gain=0.86, reach=0.85, sides=3, rings=16, height=4.2, v=(0.04, 0.66), root=0.62,
                 belly=0.46, power=1.75, cup=0.16, dome=0.40, tile=0.32, gap=4.0, free=0.25, soft=0.80, cells=OVER),
    # long locks below them that make the lower edge of the mane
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


FLEECE = dict(ts=(0, 0.045, 0.09, 0.135, 0.18, 0.235, 0.30, 0.38, 0.47, 0.56, 0.65, 0.73, 0.81, 0.88, 0.945, 1), split=8, ridge=3.0, groove=0.8, over=1.2, under=3.0, edge=6.0, gap=1.5, free=0.30, bare=0.45)
TUCK = dict(FLEECE, ts=(0, 0.09, 0.19, 0.29, 0.39, 0.49, 0.58, 0.67, 0.76, 0.84, 0.92, 1), split=5, free=0.20)
LOWER = dict(FLEECE, ts=(0, 0.11, 0.22, 0.33, 0.44, 0.55, 0.65, 0.74, 0.82, 0.89, 0.95, 1), split=4, ridge=2.6, edge=5.0, free=0.10, fold=None)
FRINGE = dict(ts=(0, 0.09, 0.19, 0.30, 0.41, 0.52, 0.62, 0.72, 0.81, 0.89, 0.95, 1), split=6, ridge=2.6, groove=0.5, over=0.8, under=1.8, edge=6.0, gap=0.8, free=0.30, spread=0.30, bare=0.45)
MASS = {  # settings of the locks of a mane that lies as one closed mass, for the tiers of `KINDS`. The broad ones hang together in one sheet
    "over": dict(far=9.0, fleece=FLEECE, belly=0.50, power=1.6),
    "under": dict(far=8.0, fleece=LOWER, belly=0.44, power=1.5),
}
TUCKED = dict(fleece=TUCK, belly=0.50, power=1.6)  # broad locks that come out from under the sheet of the other side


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
    return chains, {"Mount_Mane": mane, "Mount_FurCollar": ground_ruff.build(c, chains, "mount_pony"), "Mount_Fetlocks": ground_wing.build(c)}


# --------------------------------------------------------------------------------------------------
# Horse: dark wavy mane in two tiers, forelock parted over the star, high plume tail. No fetlock hair, no chest fur
# --------------------------------------------------------------------------------------------------

HORSE_MANE = (
    ("under", 7.8, ((415, 290), (424, 307), (429.5, 320), (430, 331), (422.5, 339.5)), dict(flick=5)),
    ("under", 7.4, ((426, 303), (433, 321), (434.5, 337), (437.5, 349), (443.5, 357.5))),
    ("under", 9.8, ((436, 309), (445, 327), (450.5, 344), (451, 357), (442, 369.5)), dict(flick=6)),
    ("under", 9.4, ((449, 323), (457.5, 341), (462.5, 356), (463, 371.5)), dict(flick=2)),
    ("under", 7.2, ((461, 336), (469, 350), (474, 361), (475, 371))),
    ("over", 7.2, ((371, 254), (383, 253), (391.5, 262), (394.5, 275), (394.5, 287), (397.5, 295), (404.5, 301)), dict(both=dict(cross=-3.2, dive=3.0, root=0.45, belly=0.42, power=1.35, roll=0.0, tuck=0.0, fleece=None, rings=11, dome=0.20, gap=1.5, free=0.42, tile=0.08))),
    ("over", 12.6, ((385, 250), (398, 259.5), (406.5, 275), (411.5, 290), (417.5, 303), (418.5, 314), (410.5, 322)), dict(flick=5)),
    ("over", 12.4, ((398, 254.5), (411, 261.5), (420, 275), (424.5, 290), (429.5, 302), (436.5, 309), (447, 310.5)), dict(flick=3)),
    ("over", 12.0, ((413, 257.5), (426, 268), (435, 283), (439, 299), (441.5, 315), (446.5, 329), (456, 338.5))),
    ("over", 11.8, ((427, 266.5), (440, 279), (448.5, 295), (452, 311), (454, 325), (458, 336), (466, 343)), dict(flick=4)),
    ("over", 10.4, ((440, 277.5), (452, 291), (460, 307), (463, 323), (464, 338), (466, 350), (472.5, 359)), dict(height=3.8)),
    ("over", 8.8, ((453, 290), (465, 304.5), (472, 321), (474, 337), (473.5, 351), (477, 364)), dict(height=3.4)),
    ("over", 7.0, ((466, 310.5), (476, 325), (481, 340), (481, 355), (478, 368)), dict(height=3.2)),
)
HORSE_CHAINS = (((390, 250), (405, 270), (412, 292), (419, 312), (419, 330)), ((421, 262), (437, 284), (443, 308), (447, 330), (449, 350)), ((449, 285), (463, 308), (466, 330), (468, 352)))
HORSE_TAIL = (  # outer edge, inner edge, half width, shift
    (640, 380, 652, 394, 8, 0), (661, 374, 668, 392, 10, 0), (683, 371.5, 684, 394.5, 13, 0), (703, 377, 692.5, 404, 17, 0), (719, 389.5, 697, 417, 21, 0), (729, 406, 698, 431, 23, 0),
    (734, 427, 696, 445, 22.8, 0), (734.5, 449, 692, 460, 22, 0), (732, 470, 687.5, 478, 20.5, 0), (731, 489, 686.5, 496, 22.5, 0), (732.5, 505, 690, 513, 24, 1), (735.5, 519, 697, 527, 22, 1.5),
    (736.5, 532, 704, 539, 18, 3), (734.5, 546, 709.5, 551, 14.5, 4.5), (731, 560, 713, 563, 12, 5), (726, 572, 714.5, 575, 8.5, 3.5), (719, 582, 714, 583, 4.5, -4), (708, 589, 708, 589, 0, -14),
)
HORSE_LOCKS = (  # half width, place around the bundle, where it lies on it, its line from there
    (8.0, 32, 0.06, 0.47, ((734.5, 462, 20), (734, 477, 24), (738, 490.5, 30), (747.5, 499, 34))),
    (9.4, -36, 0.20, 0.52, ((732.5, 482, -21), (734.5, 497, -27), (739, 513, -28.5), (742, 530, -26), (741, 546, -20), (735.5, 561, -13))),
    (7.6, 152, 0.12, 0.52, ((686.5, 497, 13), (688.5, 512, 15), (693.5, 526, 13), (701.5, 537.5, 8))),
    (7.8, 160, 0.30, 0.64, ((698, 520, 12), (704.5, 534, 14), (709, 547, 11), (704.5, 561, 7))),
    (10.0, 86, 0.04, 0.46, ((710, 484, 23), (711, 500, 27), (714, 516, 28), (720, 532, 26), (726, 546, 21))),
    (9.6, 96, 0.24, 0.58, ((703, 514, 21), (706, 533, 20), (711, 551, 18), (716, 569, 14), (715, 583, 9))),
    (9.6, -96, 0.12, 0.50, ((711, 488, -25), (709, 505, -28), (713, 521, -26), (721, 534, -18))),
    (8.6, -84, 0.30, 0.62, ((718, 528, -18), (722, 544, -12), (724, 560, -9), (728, 573, -11), (733.5, 580, -17))),
)


HORSE_FORELOCK = (  # half width, line, cell, from the parting outward: the first lies on the forehead, the last one flicks out
    (6.0, ((356, 250, 0.5), (351, 256, 4), (346, 264, 10), (340.5, 271, 17.5), (335, 278, 25), (330.5, 285, 31), (328, 292, 34)), 1),
    (7.0, ((370, 248.5, 0.5), (358, 246.5, 4.5), (349, 250.5, 11), (342, 257, 18.5), (337, 265, 25.5), (333.5, 274, 31), (331, 283.5, 34), (327.5, 294, 35)), 2),
    (6.0, ((390, 259, 0.5), (375, 247.5, 3.5), (362, 243.5, 9), (352, 245, 16), (344, 250, 23), (337, 257, 29.5), (331, 263.5, 34.5), (325.5, 266.5, 38), (320.5, 265.5, 41)), 0),
)


def horse(c):
    k, mane = c.k, HairMesh()
    chains = c.side_chains(HORSE_CHAINS)
    c.cap(mane, 476, 366, ((366, 8), (376, 18), (388, 30), (410, 40), (448, 34), (466, 17), (476, 0.8)), crown=1.0, count=11)
    c.mane(mane, LEFT, HORSE_MANE, mass=True, over=dict(roll=12.5))
    c.mane(mane, RIGHT, c.other(HORSE_MANE, (1,), 425, 1.16, (4, 2)), mass=True, over=dict(TUCKED, tuck=15.0))
    c.ridge(mane, ((461, 319, 0), (469, 331.5, 0), (476, 342, 0), (482, 349.5, 0), (486.5, 354.5, 0)), 8.0, cup=0.9)

    chains.append(("ManeDynCrown", "Head", [tuple(p) for p in c.free(((360, 250, 0), (340, 262, 0), (328, 280, 0)))]))
    for side in (LEFT, RIGHT):
        c.fringe(mane, [(width, [(sx, sy, -side * w) for sx, sy, w in line], stamp + (side > 0), *more) for width, line, stamp, *more in HORSE_FORELOCK])
        c.forelock(mane, ((2.8, ((373, 248, 0), (367, 244.5, -3.0 * side), (362, 241, -6.5 * side), (358.5, 240, -10.5 * side)), 3, 0.0),))
    c.plume(mane, chains, HORSE_TAIL, HORSE_LOCKS, ridges=6, rings=19, look=dict(rings=15, height=4.0, belly=0.55, power=1.7, root=0.30))
    return chains, {"Mount_Mane": mane}


# --------------------------------------------------------------------------------------------------
# Unicorn: orchid mane in two tiers with pink tips, twin ribbons beside the horn, cascade tail, wings at the fetlocks
# --------------------------------------------------------------------------------------------------

UNICORN_MANE = (
    ("under", 6.0, ((390, 288), (398, 308), (400.5, 324), (403, 337), (411, 349.5))),
    ("under", 9.4, ((402, 298), (411, 320), (418, 340), (420, 355), (416, 365), (406, 370.5)), dict(flick=7)),
    ("under", 7.6, ((413, 310), (423, 335), (429, 354), (431.5, 369), (423, 382.5))),
    ("under", 10.2, ((424, 318), (435, 342), (441, 362), (440.5, 381), (444, 394), (452, 400.5)), dict(flick=5)),
    ("under", 7.8, ((437, 332), (446, 352), (450, 370), (453, 383), (460, 390.5))),
    ("over", 7.4, ((361, 269), (368, 266), (377, 266.5), (383.5, 273), (386, 285), (386.5, 298), (393, 313.5)), dict(both=dict(cross=-3.2, dive=3.0, root=0.40, belly=0.42, power=1.35, roll=0.0, tuck=0.0, fleece=None, rings=11, dome=0.20, gap=1.5, free=0.42, tile=0.08))),
    ("over", 13.0, ((379, 262), (391, 268), (399, 281), (400, 296), (402.5, 309), (409, 318), (419, 321.5)), dict(flick=5)),
    ("over", 12.6, ((394, 267), (407, 276.5), (415.5, 291), (418, 308), (421.5, 324), (429, 336), (440, 342))),
    ("over", 12.0, ((410, 275.5), (423, 287), (431, 303), (433.5, 320), (437, 335), (444.5, 346), (454, 350)), dict(flick=5)),
    ("over", 11.0, ((425, 288), (437, 301), (444, 318), (446, 335), (448.5, 349), (454, 358.5), (462, 362))),
    ("over", 9.4, ((440, 305), (450, 320), (455.5, 337), (456.5, 353), (458, 367), (465, 377))),
    ("over", 5.6, ((451, 321.5), (458, 335), (461.4, 348), (462.6, 358.5), (465, 367))),
)
UNICORN_CHAINS = (((384, 262), (398, 282), (402, 305), (410, 330), (416, 352)), ((413, 278), (428, 300), (434, 328), (438, 358), (441, 384)), ((440, 306), (453, 326), (457, 348), (456, 370)))
UNICORN_TAIL = (  # outer edge, inner edge, half width, shift
    (622, 384, 634, 396, 8, 0), (640, 372.5, 646, 392.5, 10, 0), (657, 369, 657, 399, 13, 0), (673, 374, 663.5, 411, 17, 0), (686, 386, 666, 425, 20.5, 0), (696, 401.5, 665.5, 438, 23, 0),
    (702.5, 419, 662, 450, 24, 0), (704, 437, 658.5, 462, 23.5, 0), (703, 455, 656, 474, 22, 0), (700.5, 472, 655.5, 487, 21.5, 1), (699, 490, 658, 500, 23.5, 2), (702, 508, 666, 513, 24, 3.5),
    (708, 524, 677, 526, 22, 3), (710, 538, 687, 540, 17, 3), (706.5, 552, 692.5, 554, 13, 1), (701, 564, 691.5, 565, 9, -2.4), (698, 574, 691.5, 575, 5.3, -1.3), (705, 583.5, 705, 583.5, 0, 6),
)
UNICORN_LOCKS = (  # half width, place around the bundle, where it lies on it, its line from there
    (8.0, 30, 0.06, 0.47, ((701, 464, 21), (702, 475, 24.5), (706, 485, 29.5), (714.5, 490.5, 35))),
    (9.0, -38, 0.20, 0.51, ((701, 478, -24.5), (703, 491, -29), (709, 505, -30), (716, 520, -26.5), (719.5, 533, -22), (714.5, 546, -19))),
    (7.4, 150, 0.10, 0.50, ((653.5, 492, 17), (656, 507, 21), (663.5, 520, 22), (676, 528, 17))),
    (7.6, 158, 0.30, 0.62, ((669, 514, 13), (678.5, 527, 14), (684.5, 540, 11), (683.5, 549.5, 7), (677.5, 554, 5))),
    (10.0, 84, 0.04, 0.44, ((680, 472, 23), (682, 488, 29), (686, 503, 33), (691, 517, 33), (696, 531, 28), (697, 543, 21))),
    (9.4, 98, 0.24, 0.58, ((675, 502, 21), (680, 520, 21), (687, 538, 15), (693, 554, 8), (699, 566, 7), (704, 570, 9))),
    (9.4, -98, 0.12, 0.50, ((679, 478, -26), (678, 494, -29), (684, 508, -27), (692, 519, -21))),
    (8.4, -86, 0.30, 0.62, ((688, 517, -18), (693, 531, -13.5), (696, 544, -14), (700, 552, -18), (706, 556.5, -25))),
)


UNICORN_FORELOCK = {  # half width, line, cell, from the horn outward: twin ribbons, one hangs beside the temple, one flicks out
    LEFT: (
        (6.0, ((360, 262.5, 0.5), (350.5, 263.5, 5), (343.5, 269.5, 11.5), (338.5, 278.5, 18), (338, 288.5, 24.5), (342.5, 297.5, 29), (349, 304.5, 31.5)), 0),
        (6.5, ((384, 271, 0.5), (371, 263.5, 3.5), (357.5, 263, 9), (349.5, 267.5, 17), (347, 276, 24.5), (348, 286.5, 30.5), (352, 297, 34.5), (355, 306, 36.5), (354, 313, 35.5)), 4)),
    RIGHT: (
        (6.0, ((360, 262.5, 0.5), (350, 264, 5), (342, 270.5, 11.5), (335, 279.5, 18.5), (330, 289, 24.5), (325, 298.5, 28.5), (320, 307, 30.5), (316.5, 313, 30)), 3),
        (6.5, ((384, 271, 0.5), (371, 263.5, 3.5), (356.5, 263, 9.5), (344.5, 268, 19), (335.5, 276.5, 28), (326.5, 286, 35.5), (317.5, 293.5, 41.5), (310.5, 296.5, 45), (305, 295, 47.5)), 1)),
}


def unicorn(c):
    k, mane = c.k, HairMesh()
    chains = c.side_chains(UNICORN_CHAINS)
    c.cap(mane, 460, 349, ((349, 4), (374, 4), (385, 24), (405, 38), (436, 33), (451, 16), (460, 0.8)), crown=((350, 7.0), (374, 5.5), (388, 1.0)), count=13)
    c.mane(mane, LEFT, UNICORN_MANE, mass=True, over=dict(roll=12.5))
    c.mane(mane, RIGHT, c.other(UNICORN_MANE, (2,), 420, 1.16, (2, 1)), mass=True, over=dict(TUCKED, tuck=15.0))
    c.ridge(mane, ((446, 328, 0), (452.5, 338.5, 0), (458.5, 347, 0), (463, 352.5, 0), (466.5, 356.5, 0)), 7.4, cup=0.9)

    # Twin ribbons, parted by the horn
    chains.append(("ManeDynCrown", "Head", [tuple(p) for p in c.free(((349, 264, 0), (330, 278, 0), (318, 298, 0)))]))
    for side, locks in UNICORN_FORELOCK.items():
        c.fringe(mane, [(width, [(sx, sy, -side * w) for sx, sy, w in line], stamp) for width, line, stamp in locks])
    c.plume(mane, chains, UNICORN_TAIL, UNICORN_LOCKS, ridges=6, rings=19, look=dict(rings=15, height=4.0, belly=0.55, power=1.7, root=0.30))
    return chains, {"Mount_Mane": mane, "Mount_Fetlocks": ground_wing.build(c)}


# --------------------------------------------------------------------------------------------------
# Kirin: cloud mane with flames that curl up from the crest, one scroll between the antlers, two rows of ivory chest fur
# --------------------------------------------------------------------------------------------------

KIRIN_CURL = (OVER[0], 2.6, 10, (  # rolled-up lock that comes from the crest, runs around once and ends in the middle
    (-9.0, -20.0, 1.2), (-3.0, -14.5, 2.4), (2.6, -8.6, 3.1), (5.6, -2.0, 3.3), (5.4, 3.8, 3.3), (2.2, 7.8, 3.2), (-2.4, 8.4, 3.1), (-6.0, 5.6, 2.9), (-6.9, 1.2, 2.6),
    (-4.8, -2.7, 2.3), (-1.0, -3.7, 2.0), (1.7, -1.6, 1.7), (1.6, 1.4, 1.4), (-0.6, 2.6, 1.0), (-2.0, 1.0, 0.3)))
KIRIN_MANE = (  # half widths from the row on in which a lock parts from the others
    ("over", 7.0, ((375, 268), (384, 269), (393, 274.5), (399.5, 283, 7.4), (401.5, 291, 7.2), (401.2, 298.5, 6.6), (399.2, 306, 5.2), (397.6, 312, 3.6), (398.4, 317, 2.5), (401.3, 320.2, 1.5), (405.5, 320.4, 0)), dict(both=dict(cross=-3.0, root=0.5, v=(0.20, 0.80)))),
    ("over", 8.0, ((397, 275.5), (406, 282.5), (412, 292, 8), (415, 303, 8), (416.4, 311, 4.8), (418.4, 316.4, 2.6), (421.8, 319.4, 1.5), (426.6, 319, 0)), dict(both=dict(curl=KIRIN_CURL))),
    ("over", 9.0, ((409, 283.5), (416.5, 298), (421, 311, 9), (424.6, 318.5, 9.2), (428, 326, 8.6), (428.2, 334, 7.0), (425.2, 341, 5.0), (423.8, 347, 3.2), (425.4, 351.8, 2.0), (429, 354.2, 1.1), (434, 353.4, 0)), dict()),
    ("over", 8.0, ((422, 292.5), (430, 308), (434.4, 322, 8.4), (438.6, 334, 8.2), (442.8, 343, 6.8), (444.4, 350, 5.2), (442.2, 356.2, 3.6), (438.6, 359.8, 2.0), (433.6, 360.8, 0)), dict(near=3.0)),
    ("over", 8.0, ((435, 303.5), (442, 320), (447, 334, 8.4), (451, 344, 8.2), (455, 351.4, 6.6), (460.4, 355.8, 4.4), (465.4, 356, 2.4), (469.6, 352.2, 0)), dict(near=2.0)),
)
KIRIN_CHAINS = (((385, 266), (397, 282), (403, 300), (408, 318), (414, 334)), ((408, 278), (425, 300), (430, 320), (429, 336), (432, 350)), ((429, 300), (443, 319), (448, 336), (450, 352)))
KIRIN_FLAMES = (  # half width, line of (sx, sy, w) that sweeps back from the crest and curls up and out
    (5.6, ((380, 271, 3), (392, 273.5, 5), (402, 275, 8), (410, 274, 11), (414.2, 270, 14), (413.2, 265.5, 15))),
    (10.4, ((390, 276, 4), (405, 282, 8), (419, 290, 12), (431, 296, 15), (440, 296.3, 18), (445.8, 291.5, 21), (445.6, 285.5, 23), (442, 281.5, 24))),
    (10.4, ((408, 288, 5), (423, 298.5, 9), (436, 312, 13), (446, 323.5, 16), (454.5, 326.3, 19), (461.2, 321.5, 22), (461.6, 315, 24), (457.5, 310.5, 25))),
    (8.6, ((426, 304, 5), (440, 318.5, 8), (451, 334, 10), (458.5, 345, 11), (464.3, 348.4, 12), (469, 345.4, 13), (468.4, 341.5, 13))),
)
KIRIN_TAIL = (  # outer edge, inner edge, half width, shift
    (621, 383, 634, 393.5, 8, 0), (638, 372, 646, 390.5, 10, 0), (655, 366.5, 656, 394, 13, 0), (672, 369, 664, 404, 17, 0), (687, 378, 669.5, 417, 20.5, 0), (698, 392, 671, 430, 23, 0),
    (705.5, 409, 668.5, 442, 24, 0), (708, 427, 663.5, 453, 22.5, 0), (706, 444, 659, 465, 21, 0), (703, 460, 656.5, 478, 22, 1.5), (700.5, 475, 658, 490, 24, 3), (700, 490, 664, 502, 22.5, 3.5),
    (703.5, 505, 673, 513, 18, 3), (706.5, 519, 682, 523, 14.5, 0), (705, 532, 690, 534, 10.5, -3), (700, 542, 693.5, 543, 7, -5), (693.5, 550, 690.5, 548, 4, -5), (682.5, 552.5, 682.5, 552.5, 0, -1),
)
KIRIN_LOCKS = (  # half width, place around the bundle, where it lies on it, its line from there
    (8.0, 40, 0.02, 0.24, ((690, 382, 11), (698, 389.5, 13), (706, 391.5, 14), (712.5, 389, 13), (714.5, 382.5, 11)), dict(belly=0.42, stamp=TAIL[2], lining=TAIL[1])),
    (9.0, 34, 0.18, 0.42, ((707, 434, 14), (707.5, 445, 17), (711.5, 452.5, 20), (718.5, 452.5, 22), (722.5, 445.5, 21)), dict(belly=0.45, stamp=TAIL[0], lining=TAIL[1])),
    (9.0, -34, 0.28, 0.54, ((701.5, 465, -14), (703, 477, -20), (708, 486.5, -27), (716, 488, -33), (722.5, 480, -37)), dict(belly=0.45)),
    (8.6, -44, 0.36, 0.64, ((701, 499, -17), (706, 511, -15), (711, 522, -14), (710, 533, -17), (703, 541, -24))),
    (8.0, 164, 0.10, 0.32, ((670.5, 424, 8), (668.5, 433, 9), (663, 434.5, 10), (660.5, 427, 10)), dict(belly=0.42)),
    (7.6, 150, 0.24, 0.54, ((654, 477, 17), (654.5, 491, 19), (659, 502.5, 18), (667, 510, 15))),
    (8.0, 146, 0.38, 0.66, ((673, 506, 18), (681, 518, 19), (683, 527.5, 16), (676, 533, 12))),
    (10.6, 84, 0.24, 0.36, ((684, 446, 25), (681, 460, 26.5), (680, 474, 27.5), (681, 486, 27.5)), dict(stamp=SCROLL, belly=0.80, power=2.0, blunt=0.5, v=(0.04, 0.98), place=False)),
    (9.8, 100, 0.32, 0.58, ((678, 495, 25), (683, 509, 32), (690, 522, 33), (694, 534, 29), (692, 545, 23))),
    (9.6, -98, 0.12, 0.50, ((678, 474, -26), (677, 490, -29), (683, 505, -27), (691, 517, -21))),
)
KIRIN_FORELOCK = (  # one thick comma that sweeps over the forehead and flicks up at its tip, and the lock beside it
    (9.0, ((364, 268, 3), (354, 266.6, 1, 8), (345.5, 269, -2, 8.6), (338.4, 273.6, -4.6, 9), (333, 280, -6, 9.2), (329.8, 286.4, -6, 8.2), (328, 292.4, -4.2, 6.6), (326, 298, -2.4, 4.9), (323.2, 303, -0.8, 3.2), (319.6, 306, 0.2, 1.9), (316, 304.4, 0.8, 1.1), (314.2, 299, 1, 0)), 0),
    (6.0, ((364, 268, 6), (355, 266.6, 7, 6), (348, 269, 8.8, 6), (343.4, 274, 9.6, 5.4), (340.8, 280, 9.2, 4.6), (339.4, 285.4, 8, 3.4), (338.4, 289.4, 6.6, 1.8), (337.6, 292.4, 5, 0)), 2),
)
KIRIN_TUFTS = (  # half width, line of (sx, sy, w), cell, settings of the short locks behind it. `front`: how far they face forward
    (4.2, ((361, 270, 3), (354, 266, 0), (350.6, 262.4, -3), (349.4, 259, -6), (349.6, 255.4, -8.4)), 3, dict(front=1.2)),
    (6.0, ((361, 271, -1), (353.6, 270.6, -6), (348, 271.4, -10.4), (344.8, 272, -14), (344.4, 268.4, -17)), 0, dict(front=1.2, wrap=0.6)),
    (8.0, ((384, 268, 0), (373, 265.5, 0), (362, 265, 0), (352, 266.5, 0)), 1, dict(height=3.8, gain=0.10)),
)


def kirin(c):
    k, mane = c.k, HairMesh()
    chains = c.side_chains(KIRIN_CHAINS)
    c.cap(mane, 459, 374, ((374, 7), (384, 18), (405, 30), (434, 25), (449, 10), (459, 0.8)), crown=1.0, count=9, columns=5)
    hang = dict(TUCKED, fleece=dict(TUCK, ts=(0, 0.10, 0.21, 0.32, 0.43, 0.52, 0.60, 0.67, 0.74, 0.80, 0.86, 0.91, 0.955, 1), split=4), belly=0.56, power=1.9)
    c.mane(mane, LEFT, KIRIN_MANE, mass=True, over=hang)
    c.mane(mane, RIGHT, c.other(KIRIN_MANE, (), 420), mass=True, over=hang)
    # strands that cross the crest between the flames of both sides
    for line in (((373, 268, 11), (381, 263, 6), (392, 264.5, -2), (401, 271, -10)), ((384, 270.5, 12), (393, 266, 7), (405, 271, -2), (414, 280.5, -11)), ((396, 276, 12.5), (406, 273, 7), (418, 280.5, -2), (426, 292, -11)),
                 ((409, 285.5, 12.5), (419, 283.5, 7), (430, 293, -2), (437, 306, -11)), ((422, 297, 12), (431, 296, 7), (441, 307, -2), (447, 320.5, -10))):
        c.ridge(mane, line, 9.4, last=False)
    c.ridge(mane, ((432, 300, 5), (444, 315, 1), (455, 331, 0), (465, 346, 0), (473, 358, 0)), 6.4)
    for side in (LEFT, RIGHT):
        for i, (width, line) in enumerate(KIRIN_FLAMES):
            line = [(sx + (side > 0) * 1.5, sy, -side * w) for sx, sy, w in line]
            w = c.hang(side, line[1][0], start=0.30, full=1.0, gain=0.45, reach=0.6)
            mane.lock(c.free(line), width * k, 4.6 * k, lambda p, side=side: unit((side, 0.0, 0.45)), w, rings=12 if i else 10, bends=0.75, sides=3, stamp=TAIL[(i + (side > 0)) % 3], v0=0.05, v1=0.92, root=0.80,
                      belly=0.15, power=1.9, cup=0.20, tile=-side * 0.15, flip=side > 0, surf=c.surf, gap=(9.0, 8.5, 8.0, 5.0)[i] * k, free=0.15, soft=0.80)

    # Cloud scroll between the antlers
    chains.append(("ManeDynCrown", "Head", [tuple(p) for p in c.free(((356, 269, 0), (338, 270, 0), (328, 288, 0)))]))
    c.fringe(mane, KIRIN_FORELOCK, wrap=(0.8, 2.6), ridge=4.0, under=3.0, edge=9.6, ts=(0, 0.11, 0.22, 0.33, 0.44, 0.54, 0.64, 0.73, 0.81, 0.88, 0.94, 1), split=5)
    for width, line, stamp, more in KIRIN_TUFTS:
        o = dict(dict(height=3.0, wrap=0.0, front=0.0, gain=0.46), **more)
        w = chain_weight(lambda p: {"Head": 1.0}, "ManeDynCrown", 2, start=0.20, gain=o["gain"])
        mane.lock(c.free(line), width * k, o["height"] * k, lambda p, o=o: unit(c.head(p, o["wrap"]) + np.array((0.0, o["front"], 0.0))), w, sides=3, rings=8, bends=0.6, stamp=OVER[stamp], v0=0.06, v1=0.92,
                  root=0.60, belly=0.42, power=1.6, cup=0.12, flip=line[2][2] < 0, surf=c.surf, gap=1.0 * k, free=0.2, soft=0.80, lining=DEEP[1])
    c.plume(mane, chains, KIRIN_TAIL, KIRIN_LOCKS, ridges=6, rings=19, look=dict(rings=13, height=4.0, belly=0.52, power=1.7, root=0.30))
    return chains, {"Mount_Mane": mane, "Mount_FurCollar": ground_ruff.build(c, chains, "mount_kirin"), "Mount_Fetlocks": ground_wing.build(c)}
