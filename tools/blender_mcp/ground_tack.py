"""Saddle, pad, girth, stirrups, breastplate and bridle of the ground mounts, after the approved Gate A sheets.

Pad, flaps, cushion and skirt are regions of one flat chart of the barrel. Every region lies at its own height above the
coat and low walls join them, so that the saddle is one closed skin without hidden layers that could cut each other.
The seat is a loft on top of it. Straps are ribbons laid along lines on the coat. Everything takes its weights from the
coat right below, so that no part can slide or sink in while the mount moves.

Lines are drawn in pixels of the mount's own sheet: `sx` runs from head to tail, `sy` down, `w` is the distance from the
middle. The saddle itself has one drawing for all four, in pixels of the horse's sheet 6. Every part gets a field on the
mount's own tack texture (`Paper`), which `ground_tack_paint.py` fills.
"""
import math

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import delaunay_2d_cdt

import clean_and_decimate as cad
from ground_hair import curve, rows_along, smoothstep, unit
from ground_rig import strongest


class Paper:
    """Fields of all parts on the tack texture, measured in metres.

    Game and checks tell leather, cloth and metal apart by the texture column, so every material keeps its band."""

    BANDS = {"leather": (0.045, 0.305), "cloth": (0.365, 0.635), "metal": (0.715, 0.985)}

    def __init__(self):
        self.cells = {}
        self.pen = {band: [lo, 0.010, 0.0] for band, (lo, _) in self.BANDS.items()}

    def cell(self, name, band, a, b, look, scale=0.5, **more):
        """Reserve the field `name` for places (a, b): `a` runs across the column, `b` along it. `look` says how it is painted."""
        (lo, hi), pen = self.BANDS[band], self.pen[band]
        wide, tall = (a[1] - a[0]) * scale, (b[1] - b[0]) * scale
        if pen[0] + wide > hi + 1e-6:
            pen[:] = [lo, pen[1] + pen[2] + 0.006, 0.0]
        if pen[0] + wide > hi + 1e-6 or pen[1] + tall > 0.995:
            raise ValueError(f"no room for {name}: {wide:.3f} x {tall:.3f} at {pen}")
        self.cells[name] = dict(more, band=band, look=look, u=pen[0], v=pen[1], a=a, b=b, scale=scale)
        pen[0] += wide + 0.005
        pen[2] = max(pen[2], tall)
        return name

    def uv(self, name, *points):
        c = self.cells[name]
        return [(c["u"] + (float(np.clip(a, *c["a"])) - c["a"][0]) * c["scale"], c["v"] + (float(np.clip(b, *c["b"])) - c["b"][0]) * c["scale"]) for a, b in points]


class Coat:
    """The skin of the resting mount without its ears: nearest point, smooth normal and weights."""

    def __init__(self, shape):
        self.co, self.w, self.tri, self.nrm = np.array(shape.co), shape.w, [], []
        for i in shape.of("mat_mount_body"):
            f = shape.faces[i]
            if not any(shape.part.get(v, "").startswith("ear") for v in f):
                for k in range(1, len(f) - 1):
                    self.tri.append((f[0], f[k], f[k + 1]))
                    self.nrm.append([shape.nrm[i][0], shape.nrm[i][k], shape.nrm[i][k + 1]])
        self.tree = BVHTree.FromPolygons([tuple(c) for c in self.co], self.tri)
        self.whole = BVHTree.FromPolygons([tuple(c) for c in self.co], [(f[0], f[k], f[k + 1]) for f in shape.faces for k in range(1, len(f) - 1)])

    def _share(self, i, q):
        a, b, c = (self.co[v] for v in self.tri[i])
        n = np.cross(b - a, c - a)
        s = np.array([np.cross(c - b, q - b) @ n, np.cross(a - c, q - c) @ n, np.cross(b - a, q - a) @ n]) / max(1e-18, float(n @ n))
        return np.clip(s, 0.0, 1.0) / max(1e-9, float(np.clip(s, 0.0, 1.0).sum()))

    def near(self, p):
        """Nearest point of the coat and its smooth normal."""
        q, _, i, _ = self.tree.find_nearest(Vector(p))
        q = np.array(q[:])
        return q, unit(sum(x * np.asarray(n) for x, n in zip(self._share(i, q), self.nrm[i])))

    def ray(self, origin, direction):
        hit = self.tree.ray_cast(Vector(origin), Vector(direction))[0]
        return None if hit is None else np.array(hit[:])

    def weights(self, q, skip=("Ear_",)):
        """Weights of the coat at its point nearest to `q`, without the bones whose names start with `skip`."""
        p, _, i, _ = self.tree.find_nearest(Vector(q))
        out = {}
        for x, v in zip(self._share(i, np.array(p[:])), self.tri[i]):
            for name, g in self.w[v].items():
                if not name.startswith(tuple(skip)):
                    out[name] = out.get(name, 0.0) + float(x) * g
        return out


class Barrel:
    """Flat chart of the trunk behind the elbows: distance tailward and arc length from the spine, both in metres."""

    def __init__(self, t, coat, sx0, sx1, rays=121):
        self.t, self.coat, self.sx = t, coat, np.arange(sx0, sx1 + 0.5, 1.0)
        self.line, self.arc = [], []
        for sx in self.sx:
            y = t.at(sx, 0)[1]
            top, low = coat.ray((1e-4, y, 4.0), (0, 0, -1))[2], coat.ray((1e-4, y, 0.0), (0, 0, 1))[2]
            mid, row = top - 0.42 * (top - low), []
            for a in np.linspace(0.0, math.pi, rays):
                row.append(coat.ray((1e-4, y, mid), (math.sin(a), 0.0, math.cos(a))))
            row = np.array(row)
            row[0, 0] = row[-1, 0] = 0.0
            self.line.append(row)
            self.arc.append(np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(row, axis=0), axis=1))]))

    def at(self, q):
        """Point of the coat and smooth normal for a place (distance, arc) of the chart."""
        x = float(np.clip(q[0] / self.t.k - self.sx[0], 0.0, len(self.sx) - 1.001))
        i = int(x)
        rows = [np.array([np.interp(q[1], self.arc[j], self.line[j][:, c]) for c in range(3)]) for j in (i, i + 1)]
        p = rows[0] * (1 - x + i) + rows[1] * (x - i)
        _, n = self.coat.near(p)
        if q[1] < 1e-6:
            p[0], n[0] = 0.0, 0.0
        return p, unit(n)

    def place(self, sx, sy, lift=0.0):
        """Place of the chart that lies at the drawn pixel once it is raised by `lift`; without `sy` a place on the spine."""
        if sy is None:
            return np.array([sx * self.t.k, 0.0])
        i = int(np.clip(round(sx - self.sx[0]), 0, len(self.sx) - 1))
        line, z = self.line[i], self.t.at(sx, sy)[2]
        d = np.gradient(line, axis=0)
        n = np.stack([-d[:, 2], d[:, 0]], 1)
        n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
        h = np.minimum.accumulate(line[:, 2] + lift * n[:, 1])
        return np.array([sx * self.t.k, float(np.interp(-z, -h, self.arc[i]))])


class Tack:
    """Collects parts and turns them into one skinned mesh."""

    def __init__(self, coat, k):
        self.coat, self.k = coat, k
        self.co, self.w, self.faces, self.uv, self.crease = [], [], [], [], []
        self.now, self.part = "", []  # name of the part that is being made, and of every face
        self.joints = {}  # head and tail of the right stirrup's bones
        self.paper = Paper()

    def tris(self):
        return sum(len(f) - 2 for f in self.faces)

    def put(self, p, w=None):
        self.co.append(np.asarray(p, float))
        self.w.append(self.coat.weights(p) if w is None else w)
        return len(self.co) - 1

    def face(self, f, uv, out=None, crease=38.0):
        """One face, turned so that it looks along `out`; without `out` its corners already run the right way round."""
        a, b, c = (self.co[v] for v in f[:3])
        n = np.cross(b - a, c - a)
        if len(f) == 4:
            n = np.cross(c - a, self.co[f[3]] - b)
        if out is not None and float(n @ np.asarray(out)) < 0.0:
            f, uv = f[::-1], uv[::-1]
        self.faces.append(tuple(f))
        self.uv.append([tuple(q) for q in uv])
        self.crease.append(crease)
        self.part.append(self.now)

    def mirror(self, faces, verts):
        """The same parts on the other side; corners in the middle plane are shared."""
        swap = lambda n: n[:-1] + {"R": "L", "L": "R"}[n[-1]] if n.endswith(("_L", "_R")) else n
        new = {}
        for v in range(verts, len(self.co)):
            q = self.co[v]
            if abs(q[0]) < 1e-6:
                w = self.w[v]
                self.w[v] = {n: 0.5 * (w.get(n, 0.0) + w.get(swap(n), 0.0)) for n in sorted(set(w) | {swap(m) for m in w})}
                new[v] = v
        for v in range(verts, len(self.co)):
            if v not in new:
                new[v] = len(self.co)
                self.co.append(self.co[v] * (-1, 1, 1))
                self.w.append({swap(n): x for n, x in self.w[v].items()})
        for i in range(faces, len(self.faces)):
            self.faces.append(tuple(new[v] for v in self.faces[i][::-1]))
            self.uv.append(self.uv[i][::-1])
            self.crease.append(self.crease[i])
            self.part.append(self.part[i])

    def plain(self, band, look="plain"):
        """A small field for parts without a drawing of their own. Walls run in it from their foot (0) to their top (0.05)."""
        name = f"{look} {band}"
        return name if name in self.paper.cells else self.paper.cell(name, band, (0.0, 0.05), (0.0, 0.08), look)

    # ---- ribbons -------------------------------------------------------------------------------------

    def lay(self, guide, half, *, rows=8, bends=0.5, lift=0.0025, floor=None, over=None, ts=None, across=True):
        """Rows of a strap along `guide` on the coat: (middle, sideways, normal, half width, height, base).

        half   half width in metres, or (shares of the length, half widths)     lift  least gap to the coat
        floor  (shares of the length, least heights)                            over  tree of parts to pass over
        ts     shares of the length for the rows, or "corners" for one row at each point of the guide
        across whether an end in the middle plane goes on in the mirrored half
        """
        if isinstance(ts, str):
            points = np.asarray(guide, float)
            run = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))])
            ts = run / run[-1]
        else:
            ts = np.asarray(ts, float) if ts is not None else rows_along(guide, rows, bends)
            points = curve(guide, ts)
        wide = np.interp(ts, *half) if isinstance(half, tuple) else np.full(len(ts), float(half))
        base, nrm = map(np.array, zip(*(self.coat.near(p) for p in points)))
        for q, n, p in zip(base, nrm, points):
            if abs(p[0]) < 1e-6:
                q[0] = n[0] = 0.0
        tan = np.gradient(base, ts, axis=0, edge_order=2 if len(ts) > 2 else 1)
        for i in (0, -1):  # a strap that goes on in its own mirror image crosses the middle plane at a right angle
            if across and base[i][0] == 0.0:
                tan[i] = (math.copysign(1.0, tan[i][0]), 0.0, 0.0)
        side = np.array([unit(np.cross(t, n)) for t, n in zip(tan, nrm)])
        nrm = np.array([unit(np.cross(s, t)) for s, t in zip(side, tan)])
        high = np.maximum(np.interp(ts, *floor) if floor is not None else 0.0, np.full(len(ts), lift))

        def short(p, n):
            """How much a point is missing to clear the coat and the parts that the strap passes over."""
            q, _, i, d = self.coat.tree.find_nearest(Vector(p))
            a, b, c = (self.coat.co[v] for v in self.coat.tri[i])
            need = lift - math.copysign(d, float((p - np.array(q[:])) @ np.cross(b - a, c - a)))
            if over is not None:
                hit = over.ray_cast(Vector(p + n * 0.10), Vector(-n), 0.12)
                if hit[0] is not None:
                    need = max(need, 0.10 - hit[3] + 0.0012)
            return need

        for _ in range(6):
            need = np.zeros(len(ts))
            for i in range(len(ts)):
                for s in (-1.0, 0.0, 1.0):
                    p = base[i] + side[i] * (s * wide[i]) + nrm[i] * high[i]
                    need[i] = max(need[i], short(p, nrm[i]))
                    if i + 1 < len(ts):
                        r = base[i + 1] + side[i + 1] * (s * wide[i + 1]) + nrm[i + 1] * high[i + 1]
                        for f in (0.2, 0.4, 0.6, 0.8):
                            d = short(p + (r - p) * f, unit(nrm[i] * (1 - f) + nrm[i + 1] * f))
                            need[i], need[i + 1] = max(need[i], d * min(1.0, 1.5 * (1 - f))), max(need[i + 1], d * min(1.0, 1.5 * f))
            if need.max() < 2e-4:
                break
            high = high + np.maximum(need, 0.0)
        return [dict(mid=base[i] + nrm[i] * high[i], side=side[i], out=nrm[i], half=float(wide[i]), base=base[i]) for i in range(len(ts))]

    def ribbon(self, rows, thick, band, look, *, box=True, slope=0.0, ends=(True, True), weights=None, crease=75.0, **more):
        """A strap through `rows`. Its hidden side is flat, or a keel without `box`; the edges lean in by `slope`."""
        ids, run = [], [0.0]
        for a, b in zip(rows[:-1], rows[1:]):
            run.append(run[-1] + float(np.linalg.norm(b["mid"] - a["mid"])))
        half = [r["half"] for r in rows]
        cell = self.paper.cell(f"{self.now} {len(self.paper.cells)}", band, (-max(half) - thick, max(half) + thick), (0.0, run[-1]), look, run=run, half=half, **more)
        uv = lambda *points: self.paper.uv(cell, *points)
        for r in rows:
            a, b, up = r["mid"] - r["side"] * r["half"], r["mid"] + r["side"] * r["half"], r["out"] * thick
            lean = r["side"] * slope
            pts = [a + up + lean, b + up - lean] + ([b, a] if box else [r["mid"]])
            ids.append([self.put(p, r.get("w") or (weights and weights(r)) or self.coat.weights(r["base"] + p - r["mid"] - (up if j < 2 else 0.0))) for j, p in enumerate(pts)])
        for i in range(len(rows) - 1):
            p, q, r, s = ids[i], ids[i + 1], rows[i], rows[i + 1]
            out, side = r["out"] + s["out"], r["side"] + s["side"]
            u, v, x, y = r["half"], s["half"], run[i], run[i + 1]
            self.face((p[0], p[1], q[1], q[0]), uv((-u, x), (u, x), (v, y), (-v, y)), out, crease)
            if box:
                self.face((p[1], p[2], q[2], q[1]), uv((u, x), (u + thick, x), (v + thick, y), (v, y)), side, crease)
                self.face((p[3], p[0], q[0], q[3]), uv((-u - thick, x), (-u, x), (-v, y), (-v - thick, y)), -side, crease)
                self.face((p[2], p[3], q[3], q[2]), uv((u, x), (-u, x), (-v, y), (v, y)), -out, crease)
            else:
                self.face((p[1], p[2], q[2], q[1]), uv((u, x), (u + thick, x), (v + thick, y), (v, y)), side - out, crease)
                self.face((p[2], p[0], q[0], q[2]), uv((-u - thick, x), (-u, x), (-v, y), (-v - thick, y)), -side - out, crease)
        for end, i, y in ((ends[0], 0, 0.0), (ends[1], -1, run[-1])):
            if end:
                out, u = rows[i]["mid"] - rows[1 if i == 0 else -2]["mid"], half[i]
                self.face(tuple(ids[i]), uv(*((-u, y), (u, y), (u + thick, y), (-u - thick, y))[: len(ids[i])]), out, 38.0)
        return ids

    # ---- metal ---------------------------------------------------------------------------------------

    def badge(self, middle, out, up, outline, thick, weights, *, lift=0.003, rim=0.72, dome=1.45, bend=0.75, bevel=True, look="plate", crease=30.0):
        """Plate that follows the body: `outline` runs around it as (right, up) in metres. Its underside keeps `lift`."""
        out, up = unit(out), np.asarray(up, float)
        up = unit(up - out * float(up @ out))
        right = np.cross(up, out)

        def rise(x, y):
            """Height of the body over the flat plane of the plate, which lies a little lower where the body falls away."""
            hit = self.coat.whole.ray_cast(Vector(middle + right * x + up * y + out * 0.09), Vector(-out), 0.15)
            h = 0.09 - hit[3] if hit[0] is not None else -0.06
            return h if h > 0.0 else bend * h

        n, pts = len(outline), [*outline, (0.0, 0.0)]
        turns = [(b[0] - pts[0][0]) * (c[1] - pts[0][1]) - (b[1] - pts[0][1]) * (c[0] - pts[0][0]) for b, c in zip(outline[1:-1], outline[2:])]
        hub = 0 if min(turns) * max(turns) > 0.0 else n  # the underside is a fan of flat faces around a corner that sees all others, or around the middle
        ring = [rise(x, y) for x, y in pts]
        more = 0.0
        for i in range(n):  # raise all of it where the body stands out between its corners
            for j, k, f in ((i, (i + 1) % n, (0.5, 0.5, 0.0)), (i, (i + 1) % n, (1 / 3, 1 / 3, 1 / 3)), (i, i, (0.5, 0.0, 0.5))):
                x, y = (f[0] * pts[j][c] + f[1] * pts[k][c] + f[2] * pts[hub][c] for c in (0, 1))
                more = max(more, rise(x, y) - f[0] * ring[j] - f[1] * ring[k] - f[2] * ring[hub])
        cell = self.paper.cell(f"{self.now} {len(self.paper.cells)}", "metal", *((min(q[c] for q in outline) - thick, max(q[c] for q in outline) + thick) for c in (0, 1)), look, outline=outline)
        uv = lambda *points: self.paper.uv(cell, *points)
        place = lambda x, y, h: self.put(middle + right * x + up * y + out * (h + more + lift), weights)
        low = [place(x, y, h) for (x, y), h in zip(pts[: max(n, hub + 1)], ring)]
        edge = [place(x, y, h + thick) for (x, y), h in zip(outline, ring)] if bevel else low
        top = [place(x * rim, y * rim, h * rim * rim + thick * dome) for (x, y), h in zip(outline, ring)]
        mid = place(0.0, 0.0, thick * dome * 1.08)
        for i in range(n):
            j = (i + 1) % n
            a, b = outline[i], outline[j]
            way = right * (a[0] + b[0]) + up * (a[1] + b[1])
            far = lambda q: np.multiply(q, 1.0 + thick / max(1e-6, math.hypot(*q)))
            if bevel:
                self.face((low[i], low[j], edge[j], edge[i]), uv(far(a), far(b), b, a), way, crease)
            self.face((edge[i], edge[j], top[j], top[i]), uv(a, b, np.multiply(b, rim), np.multiply(a, rim)), way + out * 0.01, crease)
            self.face((top[i], top[j], mid), uv(np.multiply(a, rim), np.multiply(b, rim), (0.0, 0.0)), out, crease)
            if hub == n or 0 < i < n - 1:
                self.face((low[hub], low[i], low[j]), uv(pts[hub], a, b), -out, crease)

    def ring(self, middle, out, radius, wire, weights, *, count=8, look="iron"):
        """Round wire ring in the plane across `out`. wire: its thickness, or (thickness, half depth)."""
        out = unit(out)
        a = unit(np.cross(out, (0.0, 0.0, 1.0)))
        b = np.cross(out, a)
        loop = [a * math.cos(2 * math.pi * i / count) + b * math.sin(2 * math.pi * i / count) for i in range(count)]
        self.wire([middle + d * radius for d in loop], loop, [out] * count, [wire if isinstance(wire, tuple) else (wire, wire)] * count, weights, look)

    def wire(self, points, away, deep, size, weights, look="iron"):
        """Closed loop of three-sided wire: flat inside, a ridge outside. size: (thickness, half depth) of every point."""
        n, ids, cell = len(points), [], self.plain("metal", look)
        for p, d, z, (r, h) in zip(points, away, deep, size):
            ids.append([self.put(q, weights) for q in (p - d * r * 0.6 + z * h, p - d * r * 0.6 - z * h, p + d * r * 1.2)])
        for i in range(n):
            j = (i + 1) % n
            step = min(0.07, float(np.linalg.norm(points[j] - points[i])))
            mid = 0.5 * (points[i] + points[j])
            for a, b in ((0, 1), (1, 2), (2, 0)):
                f = (ids[i][a], ids[i][b], ids[j][b], ids[j][a])
                self.face(f, self.paper.uv(cell, (0.01, 0.005), (0.03, 0.005), (0.03, 0.005 + step), (0.01, 0.005 + step)), np.mean([self.co[v] for v in f], axis=0) - mid, 100.0)

    # ---- mesh ----------------------------------------------------------------------------------------

    @staticmethod
    def normals(me):
        """Corner normals weighted by area, so that narrow edges bend the shading of broad faces only a little."""
        sharp = {e.key for e in me.edges if e.use_edge_sharp}
        fans = {}
        for p in me.polygons:
            for v in p.vertices:
                fans.setdefault(v, []).append(p.index)
        edges = {p.index: set(p.edge_keys) for p in me.polygons}
        out = {}
        for v, faces in fans.items():
            left = set(faces)
            while left:
                fan, wait = set(), [left.pop()]
                while wait:
                    f = wait.pop()
                    fan.add(f)
                    near = {g for g in left if any(v in e and e not in sharp for e in edges[f] & edges[g])}
                    left -= near
                    wait += near
                n = sum((me.polygons[f].normal * me.polygons[f].area for f in fan), Vector())
                for f in fan:
                    out[v, f] = n.normalized() if n.length > 1e-12 else me.polygons[f].normal.copy()
        return [out[me.loops[li].vertex_index, p.index] for p in me.polygons for li in p.loop_indices]

    def to_object(self, name, material, arm):
        used = sorted({v for f in self.faces for v in f})
        new = {v: i for i, v in enumerate(used)}
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(self.co[v]) for v in used], [], [tuple(new[v] for v in f) for f in self.faces])
        uv = me.uv_layers.new(name="UVMap")
        for p, f, u in zip(me.polygons, self.faces, self.uv):
            p.use_smooth = True
            for li, v in zip(p.loop_indices, me.loops[p.loop_start:p.loop_start + p.loop_total]):
                x, y = u[f.index(used[v.vertex_index])]
                uv.data[li].uv = (x, 1.0 - y)
        me.materials.append(material)
        me.update()
        sides = {}
        for p in me.polygons:
            for e in p.edge_keys:
                sides.setdefault(e, []).append(p.index)
        for e in me.edges:
            f = sides[e.key]
            if len(f) == 2:
                a, b = (me.polygons[i].normal for i in f)
                e.use_edge_sharp = math.degrees(a.angle(b, 0.0)) > min(self.crease[i] for i in f)
        obj = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(obj)
        me.update()
        normals = self.normals(me)
        for f, part in zip(me.polygons, self.part):  # the steep sides of the seat are shaded like a rounder one, or they fall into the shade
            if part == "seat":
                for li in f.loop_indices:
                    normals[li] = (normals[li] + Vector((0.0, 0.0, 0.45))).normalized()
        cad.bake_outline_vertex_colors(obj)
        me.normals_split_custom_set(normals)
        me.update()
        col = me.color_attributes["COLOR"].data
        for c in col:
            c.color = (*c.color[:3], 0.80)
        groups = {b.name: obj.vertex_groups.new(name=b.name) for b in arm.data.bones if b.name != "Root"}
        for v in used:
            w = self.w[v]
            if any(n not in groups for n in w):  # a rig without bones for the stirrups
                w = {"Spine_02": 1.0}
            for n, x in strongest(w, groups):
                groups[n].add([new[v]], x, "REPLACE")
        obj.parent = arm
        obj.modifiers.new(name="Armature", type="ARMATURE").object = arm
        return obj


# --------------------------------------------------------------------------------------------------
# Saddle and pad. Lines on the right half, in pixels of sheet 6; `None` stands for the spine
# --------------------------------------------------------------------------------------------------

PADS = {
    6: ((488, None), (485.5, 362), (482.5, 376), (479, 394), (478.2, 412), (480.5, 427), (488, 437), (501, 441.5), (520, 442.3), (545, 441),
        (570, 439.5), (586, 438), (594.5, 434), (597.5, 424), (598, 404), (596, 384), (592, 370), (589, None)),
    7: ((493, None), (490, 360), (486.5, 372), (484, 385), (482, 400), (482, 413), (486, 429), (495, 439), (508, 443), (531, 443.5),
        (561, 442), (579, 438.5), (589, 432), (594, 422), (595, 405), (593, 385), (588, 370), (585, None)),
}
FLAP = ((501, 364), (495, 372), (490, 384), (487.2, 398), (487.5, 411), (491.5, 423), (501, 432.5), (515, 437.3), (530, 436.3), (541, 430.5),
        (546.8, 419), (549, 402), (551, 385), (554, 373))
ROLL = ((508, 372), (511, 386), (511, 400), (507.5, 415), (501.5, 433.5))
CUSHION = ((547.5, 385.6), (556, 386), (566.5, 384.6), (575.5, 381), (582, 375), (585.7, 366), (587, None))
SKIRT = ((494.5, None), (495.5, 359), (499, 367), (506, 375.5), (515, 381), (525, 383), (538, 380.5), (552, 378), (565, 374.8), (575, 370), (582, 364), (585.5, None))
SKIRT_LIFT = ((494, 505, 525, 545, 560, 575, 586), (0.030, 0.030, 0.029, 0.031, 0.037, 0.043, 0.045))
BEVEL = {"pad": 0.005, "flap": 0.007, "cushion": 0.006, "skirt": 0.007}  # how far a step leans back
SEAT = {  # rings of the seat from its seam to the middle line: (sx, sy, w)
    "seam": ((494.5, 353.5, 0), (495.5, 355.5, 7.5), (499, 358, 13.5), (507, 358.5, 17.5), (517, 361.5, 20.5), (529, 368, 25), (541, 372, 28.5), (553, 373.2, 31),
             (563, 372, 32), (572, 368, 31), (579, 362.8, 25.5), (583, 358.3, 14), (584.3, 357, 0)),
    "roll": ((494.3, 349.5, 0), (495.6, 349.6, 8), (499.8, 350, 14), (507.5, 351.8, 17), (517.5, 357.5, 20), (529.5, 364, 25), (541.5, 366.8, 29), (553, 366.3, 32),
             (561.5, 363.2, 33.5), (570, 359.2, 31.5), (577.8, 354.2, 25), (583, 349.5, 13.5), (585, 347.2, 0)),
    "top": ((496.5, 344.8, 0), (498, 344.8, 6), (501.5, 344.8, 10), (509, 348, 11), (518.5, 355.8, 12), (529.5, 360.8, 14.5), (541.5, 362.6, 17), (553, 361.2, 19.5),
            (563, 356.5, 20.5), (571, 352, 19), (577.5, 347.9, 14.5), (581.4, 345.4, 8), (582.6, 344.4, 0)),
    "middle": ((503, 341.8, 0), (509.5, 346, 0), (516, 352.8, 0), (527, 359.5, 0), (540, 362, 0), (553, 360.2, 0), (564, 354.7, 0), (573, 348.5, 0), (579.5, 344.2, 0)),
}

HORNED = {  # the same seat behind a pommel that carries a horn
    "seam": ((497.5, 356, 0), (498.3, 357.5, 7.5), (500.5, 360, 13.5), (508, 360.5, 17.5), (518, 363, 20.5), (529, 368.5, 25), (541, 372.5, 28.5), (553, 373, 31),
             (563, 371.5, 32), (572, 367.5, 31), (579, 362.5, 25.5), (583, 357.5, 14), (584.3, 356.5, 0)),
    "roll": ((497, 352.5, 0), (498.2, 352.5, 7.5), (501.5, 353, 13), (508.5, 354, 16.5), (518, 358, 20), (529.5, 363.5, 25), (541.5, 366, 29), (553, 365, 32),
             (561.5, 362, 33.5), (570.3, 357.6, 31.5), (578.4, 351.7, 25), (584, 346.4, 13.5), (586, 344, 0)),
    "top": ((498.5, 349.5, 0), (499.5, 349.5, 5), (502.5, 349.3, 8.5), (510, 350, 10.5), (519, 355, 12), (529.5, 360, 14.5), (541.5, 361.6, 17), (553, 359.5, 19.5),
            (563, 354, 20.5), (571.3, 349.1, 19), (578.2, 344.6, 14.5), (582.1, 341.9, 8), (583.3, 340.8, 0)),
    "middle": ((502.5, 348.3, 0), (509, 348.8, 0), (516, 351.3, 0), (527, 358, 0), (540.5, 361, 0), (553, 358.8, 0), (564, 352.5, 0), (573, 345, 0), (580, 340.5, 0)),
}
HORN = ((504.6, 350.5, 4.6, 4.6), (504.4, 344.3, 2.7, 2.7), (501.4, 340.2, 6.3, 5.2), (500.6, 337.4, 7.2, 6.0), (499.8, 334.4, 4.6, 3.8))  # sx, sy, half length, half width


def inside(q, poly):
    """Whether the point lies inside the closed polygon."""
    x, y = q
    hit = False
    for (x0, y0), (x1, y1) in zip(poly, np.roll(poly, -1, axis=0)):
        if (y0 > y) != (y1 > y) and x < (x1 - x0) * (y - y0) / (y1 - y0) + x0:
            hit = not hit
    return hit


def distance(q, line):
    """Distance of a point from an open line and the length along the line to the nearest place."""
    best, run = (9e9, 0.0), 0.0
    for a, b in zip(line[:-1], line[1:]):
        d = b - a
        ln = float(np.linalg.norm(d))
        f = float(np.clip((q - a) @ d / max(1e-18, ln * ln), 0.0, 1.0))
        e = float(np.linalg.norm(q - a - d * f))
        if e < best[0]:
            best = (e, run + f * ln)
        run += ln
    return best


class Saddle:
    """Pad, flaps, cushion, skirt and seat of one mount, joined to one skin."""

    def __init__(self, t, coat, tack, style):
        self.t, self.k, self.tack, self.style = t, t.k, tack, style
        self.shift = t.spec["saddle"][0] - 537.0
        self.barrel = Barrel(t, coat, 474 + self.shift, 604 + self.shift)
        self.lines()
        self.cut()
        self.raise_all()

    def px(self, sx, sy, w=0.0):
        """Point for a pixel of the saddle's drawing."""
        return self.t.at(sx + self.shift, sy, w)

    def line(self, points, count, lift, bends=0.6):
        """A drawn line on the chart; `lift` is a height or a function of the column."""
        up = lift if callable(lift) else (lambda sx: lift)
        flat = np.array([[*self.barrel.place(sx + self.shift, sy, up(sx)), 0.0] for sx, sy in points])
        fine = curve(flat, np.linspace(0.0, 1.0, 97))
        fine[:, 1] = np.maximum(fine[:, 1], 0.0)
        body = np.array([self.barrel.at(q[:2])[0] for q in fine])  # corners go where the line turns in space, also over the back
        run = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(body, axis=0), axis=1))])
        want = rows_along(body[::4], count, bends) * run[-1]
        out = np.stack([np.interp(want, run, fine[:, c]) for c in (0, 1)], 1)
        for i, (_, sy) in ((0, points[0]), (-1, points[-1])):
            if sy is None:
                out[i][1] = 0.0
        return out

    def skirt_lift(self, sx):
        return float(np.interp(sx, *self.style.get("skirt lift", SKIRT_LIFT)))

    def lines(self):
        s = self.style
        self.pad = self.line(PADS[6 if self.t.id == "mount_horse" else 7], s.get("pad", 21), 0.014)
        self.flap = self.line(FLAP, 13, 0.024)
        self.roll = self.line(ROLL, 5, 0.024)
        self.cushion = self.line(CUSHION, 6, 0.026)
        self.skirt = self.line(SKIRT, 13, self.skirt_lift)
        d = np.gradient(self.pad, axis=0)
        n = np.stack([-d[:, 1], d[:, 0]], 1)
        n /= np.linalg.norm(n, axis=1, keepdims=True)
        mid = np.array([self.pad[:, 0].mean(), 0.5 * self.pad[:, 1].max()])
        n *= np.sign(np.einsum("ij,ij->i", n, mid - self.pad))[:, None]
        self.band = self.pad + n * s.get("rim", 4.5) * self.k
        for i, j in ((0, 1), (-1, -2)):  # the rim meets the spine at a right angle
            self.band[i] = (self.pad[i][0] + math.copysign(s.get("rim", 4.5) * self.k, mid[0] - self.pad[i][0]), 0.0)

    # ---- heights above the coat ----------------------------------------------------------------------

    def sx(self, q):
        return q[0] / self.k - self.shift

    def pad_lift(self, q):
        """The pad lies close on the back and stands off a little at its lower edge."""
        d = distance(q, self.pad)[0]
        return 0.0105 + 0.0055 * float(smoothstep(0.14, 0.40, q[1])) - 0.0025 * float(smoothstep(0.02, 0.0, d))

    def flap_lift(self, q):
        edge = float(smoothstep(0.0, 0.05, distance(q, self.flap)[0]))
        h = self.pad_lift(q) + 0.0085 + 0.0025 * edge
        if self.sx(q) < 512:  # the padded roll in front of the knee
            h += 0.0055 * float(smoothstep(0.0, 0.018, distance(q, self.roll)[0])) * edge * inside(q, self.front)
        return h

    def cushion_lift(self, q):
        """Two rolls that swell towards the skirt; in front they lie lower than the edge of the flap, which overlaps them."""
        a, b, ahead = distance(q, self.skirt)[0], distance(q, self.cushion)[0], float(smoothstep(563.0, 551.0, self.sx(q)))
        low = self.pad_lift(q) + 0.009 - 0.004 * ahead
        high = (self.skirt_lift(self.sx(q)) - 0.006) * (1.0 - ahead) + low * ahead
        return low + (high - low) * b / max(1e-9, a + b)

    def lift(self, kind, q):
        return {"rim": self.pad_lift, "quilt": self.pad_lift, "flap": self.flap_lift, "cushion": self.cushion_lift,
                "skirt": lambda p: self.skirt_lift(self.sx(p))}[kind](q)

    # ---- the terraces --------------------------------------------------------------------------------

    def cut(self):
        """Triangles of the chart, each with the region that it belongs to."""
        front = np.vstack([self.flap[: int(np.argmin(np.linalg.norm(self.flap - self.roll[-1], axis=1))) + 1], self.roll[::-1]])
        self.front = front
        closed = lambda line: np.vstack([line, [(line[-1][0], -1.0), (line[0][0], -1.0)]])
        self.zones = [("skirt", closed(self.skirt)), ("flap", self.flap), ("cushion", np.vstack([self.cushion, [(self.cushion[-1][0], -1.0), (self.cushion[0][0], -1.0)]])),
                      ("quilt", closed(self.band)), ("rim", closed(self.pad))]
        pts, edges = [], []
        for line in (self.pad, self.band, self.flap, self.roll, self.cushion, self.skirt):
            at = len(pts)
            pts += [Vector(p) for p in line]
            edges += [(at + i, at + i + 1) for i in range(len(line) - 1)]
        lines = (self.pad, self.band, self.flap, self.roll, self.cushion, self.skirt)
        lo, hi = self.pad.min(0), self.pad.max(0)
        for a in np.arange(lo[0] + 0.05, hi[0], 0.085):
            for b in np.arange(0.06, hi[1], 0.080):
                q = np.array([a, b])
                if self.zone(q) in ("quilt", "flap", "cushion") and min(distance(q, l)[0] for l in lines) > 0.036:
                    pts.append(Vector(q))
        co, _, faces, *_ = delaunay_2d_cdt(pts, edges, [], 0, 1e-6)
        self.plan = [np.array(p[:]) for p in co]
        self.cells = []
        for f in faces:
            a, b, c = (self.plan[v] for v in f)
            u, w = b - a, c - a
            if abs(u[0] * w[1] - u[1] * w[0]) > 1e-9:
                z = self.zone((a + b + c) / 3)
                if z:
                    self.cells.append((tuple(f), z))

    def zone(self, q):
        return next((name for name, poly in self.zones if inside(q, poly)), None)

    def raise_all(self):
        tack, barrel = self.tack, self.barrel
        verts, faces = len(tack.co), len(tack.faces)
        base, made, inward = {}, {}, {}
        level = lambda z: "pad" if z in ("rim", "quilt") else z

        def at(v):
            if v not in base:
                p, n = barrel.at(self.plan[v])
                base[v] = (p, n, tack.coat.weights(p))
            return base[v]

        def vert(v, z):
            """Corner of region `z`; along a step down the upper edge is drawn in, so that the step can be seen."""
            key = (v, level(z))
            if key not in made:
                p, n, w = at(v)
                if key in inward:
                    p, n = barrel.at(self.plan[v] + unit(inward[key]) * BEVEL.get(key[1], 0.0))
                made[key] = tack.put(p + n * heights[v][z], w)
            return made[key]

        heights, side = {}, {}
        for i, (f, z) in enumerate(self.cells):
            for j in range(3):
                heights.setdefault(f[j], {})[z] = round(self.lift(z, self.plan[f[j]]), 5)
                side.setdefault(frozenset((f[j], f[(j + 1) % 3])), []).append(i)
        for e in [e for e, cells in side.items() if len(cells) == 1 and max(self.plan[v][1] for v in e) > 1e-7]:
            (p, n, _), (q, m, _) = (at(v) for v in e)
            low = min(float((p + n * 0.0036 + (q + m * 0.0036 - p - n * 0.0036) * f - c) @ d) for f in (0.2, 0.35, 0.5, 0.65, 0.8) for c, d in [tack.coat.near(p + (q - p) * f)])
            for v in e:
                heights[v]["coat"] = max(heights[v].get("coat", 0.0), 0.0036 + max(0.0, 0.0024 - low))
        lines = {name: getattr(self, name) for name in ("pad", "band", "flap", "roll", "cushion", "skirt")}
        lo, hi = self.pad.min(0) - 0.004, self.pad.max(0) + 0.004
        tack.paper.cell("quilt", "cloth", (lo[0], hi[0]), (0.0, hi[1]), "quilt", min(0.45, 0.2699 / (hi[0] - lo[0])), lines=lines)
        lo, hi = np.vstack([self.flap, self.cushion, self.skirt]).min(0) - 0.004, np.vstack([self.flap, self.cushion, self.skirt]).max(0) + 0.004
        tack.paper.cell("flaps", "leather", (lo[0], hi[0]), (0.0, hi[1]), "flaps", min(0.5, 0.2599 / (hi[0] - lo[0])), lines=lines)
        reach, wide = distance(self.pad[-1], self.pad)[1], float(np.linalg.norm(self.pad[0] - self.band[0]))
        tack.paper.cell("rim", "metal", (-0.020, wide * 1.6), (0.0, reach), "rim", 0.45, wide=wide)

        def uv(z, q):
            return tack.paper.uv("rim", distance(q, self.pad))[0] if z == "rim" else tack.paper.uv("quilt" if z == "quilt" else "flaps", q)[0]

        steps = []
        for e, cells in side.items():
            u, v = e
            zs = [self.cells[i][1] for i in cells]
            if len(cells) == 1:
                if max(self.plan[u][1], self.plan[v][1]) < 1e-7:
                    continue  # on the spine, where the other half goes on
                zs.append("coat")
            if level(zs[0]) == level(zs[1]):
                continue
            a, b = zs if sum(heights[w][zs[0]] for w in e) > sum(heights[w][zs[1]] for w in e) else zs[::-1]
            i = next(i for i in cells if self.cells[i][1] == a)
            inner = np.mean([self.plan[w] for w in self.cells[i][0]], axis=0)
            d = self.plan[v] - self.plan[u]
            m = unit((-d[1], d[0]))
            m = m if m @ (inner - self.plan[u]) > 0 else -m
            for w in e:
                key = (w, level(a))
                inward[key] = inward.get(key, 0.0) + (m if self.plan[w][1] > 1e-7 else np.array([math.copysign(1.0, m[0]), 0.0]))
            f = self.cells[i][0]
            u, v = (u, v) if f[(f.index(u) + 1) % 3] == v else (v, u)
            steps.append((u, v, a, b))
        f = self.cells[0][0]
        turned = float(np.cross(at(f[1])[0] - at(f[0])[0], at(f[2])[0] - at(f[0])[0]) @ sum(at(v)[1] for v in f)) < 0.0
        way = lambda f: f[::-1] if turned else f
        for f, z in self.cells:
            tack.now = level(z)
            if z != "skirt":
                tack.face(way([vert(v, z) for v in f]), way([uv(z, self.plan[v]) for v in f]))
        for u, v, a, b in steps:
            tack.now = level(a) + " edge"
            chains = []
            for w in (u, v):  # heights of other regions in between become corners too, or a gap would open there
                span = {level(z): z for z, h in heights[w].items() if heights[w][b] < h < heights[w][a]}
                span.pop(level(a), None), span.pop(level(b), None)
                low, high = heights[w][b], heights[w][a]
                chains.append([(vert(w, z), heights[w][z], (heights[w][z] - low) / (high - low)) for z in [b, *sorted(span.values(), key=heights[w].get), a]])
            i = j = 0
            step, top = min(0.075, float(np.linalg.norm(self.plan[u] - self.plan[v]))), max(heights[w][a] for w in (u, v))
            while i < len(chains[0]) - 1 or j < len(chains[1]) - 1:
                left = j == len(chains[1]) - 1 or (i < len(chains[0]) - 1 and chains[0][i + 1][1] <= chains[1][j + 1][1])
                p, q = chains[0][i], chains[1][j]
                r = chains[0][i + 1] if left else chains[1][j + 1]
                if len({p[0], q[0], r[0]}) == 3:
                    if level(a) == "pad":
                        run = distance(self.plan[u], self.pad)[1], distance(self.plan[v], self.pad)[1]
                        wall = tack.paper.uv("rim", (p[1] - top, run[0]), (q[1] - top, run[1]), (r[1] - top, run[0 if left else 1]))
                    else:
                        wall = tack.paper.uv(tack.plain("leather", f"{a} wall"), *((0.05 * v[2], y) for v, y in ((p, 0.005), (q, step), (r, 0.005 if left else step))))
                    tack.face(way([p[0], q[0], r[0]]), way(wall))
                i, j = (i + 1, j) if left else (i, j + 1)
        self.flat = self.tree(faces)
        self.pads = BVHTree.FromPolygons([tuple(q) for q in tack.co], [f for f, name in zip(tack.faces[faces:], tack.part[faces:]) if name.startswith("pad")])
        rim = sorted((distance(self.plan[v], self.skirt)[1], v) for v in heights if "skirt" in heights[v] and distance(self.plan[v], self.skirt)[0] < 1e-6)
        tack.now = "seat"
        self.seat([vert(v, "skirt") for _, v in rim])
        self.whole = self.tree(faces)
        tack.mirror(faces, verts)
        if self.style.get("seat") is HORNED:
            self.horn()

    def tree(self, first):
        """Tree of the parts made since face `first`, to lay straps over them."""
        return BVHTree.FromPolygons([tuple(q) for q in self.tack.co], self.tack.faces[first:])

    def path(self, *points):
        """Points on the coat along a line drawn beside the barrel; `None` leads to the middle of the belly, "skirt" to the edge
        of the skirt."""
        flat = []
        for sx, sy in points:
            a = (sx + self.shift) * self.k
            if sy is None:
                flat.append((a, self.barrel.arc[int(round(a / self.k - self.barrel.sx[0]))][-1]))
            elif sy == "skirt":
                flat.append((a, float(np.interp(a, self.skirt[:, 0], self.skirt[:, 1])) + 0.0025))
            else:
                flat.append(self.barrel.place(sx + self.shift, sy))
        fine = curve(np.c_[flat, np.zeros(len(flat))], np.linspace(0.0, 1.0, 41))
        out = [self.barrel.at(q[:2])[0] for q in fine]
        if points[-1][1] is None:
            out[-1][0] = 0.0
        return out

    def horn(self):
        """The knob on the pommel."""
        tack, n, rings = self.tack, 6, []
        w = tack.coat.weights(self.px(503.0, 365.0))
        for sx, sy, a, b in HORN:
            rings.append([tack.put(self.px(sx - a * math.cos(math.pi * i / 3), sy, b * math.sin(math.pi * i / 3)), w) for i in range(n)])
        tip, cell = tack.put(self.px(HORN[-1][0], HORN[-1][1] - 1.2), w), tack.plain("leather", "horn")
        flat = lambda f: tack.paper.uv(cell, *((0.025 + 0.6 * tack.co[v][0], 0.02 + 0.5 * (tack.co[v][2] - tack.co[rings[0][0]][2])) for v in f))
        for r, q in zip(rings[:-1], rings[1:]):
            mid = np.mean([tack.co[v] for v in r + q], axis=0)
            for i in range(n):
                f = (r[i], r[(i + 1) % n], q[(i + 1) % n], q[i])
                tack.face(f, flat(f), np.mean([tack.co[v] for v in f], axis=0) - mid, 75.0)
        for i in range(n):
            f = (rings[-1][i], rings[-1][(i + 1) % n], tip)
            tack.face(f, flat(f), (0, 0, 1), 75.0)

    def seat(self, rim):
        """The loft from the edge of the skirt over seam and roll to the middle of the seat."""
        tack, rows = self.tack, [rim]
        rings = self.style.get("seat", SEAT)
        for name in ("seam", "roll", "top", "middle"):
            row = []
            for sx, sy, w in rings[name]:
                q = self.px(sx, sy, w)
                below = tack.coat.ray((max(q[0], 1e-4), q[1], q[2] + 0.2), (0.0, 0.0, -1.0))
                row.append(tack.put(q, tack.coat.weights(below)))
            rows.append(row)
        core = [self.px(sx, self.style.get("core", 377.0)) for sx in (512.0, 568.0)]
        across, share, drawn = [0.0], [], []  # field of the seat: from the edge of the skirt to the middle, and along every ring
        for n, row in enumerate(rows):
            q = np.array([tack.co[v] for v in row])
            run = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])
            share.append(run / run[-1])
            drawn.append(self.t.pixel(q) - (self.shift, 0.0, 0.0))
            if n:
                across.append(across[-1] + float(np.mean([distance(p, before)[0] for p in q])))
            else:
                length = run[-1]
            before = q
        tack.paper.cell("seat", "leather", (0.0, across[-1]), (0.0, length), "seat", rings=[(a, s, d) for a, s, d in zip(across, share, drawn)])
        for n, (a, b) in enumerate(zip(rows[:-1], rows[1:])):
            i = j = 0
            place = {v: (across[n + m], share[n + m][e] * length) for m, row in enumerate((a, b)) for e, v in enumerate(row)}
            strip, sense = [], 0.0
            while i < len(a) - 1 or j < len(b) - 1:
                da = np.linalg.norm(tack.co[a[i + 1]] - tack.co[b[j]]) if i < len(a) - 1 else 9e9
                db = np.linalg.norm(tack.co[a[i]] - tack.co[b[j + 1]]) if j < len(b) - 1 else 9e9
                f = (a[i], a[i + 1], b[j]) if da <= db else (a[i], b[j + 1], b[j])
                i, j = (i + 1, j) if da <= db else (i, j + 1)
                p, q, r = (tack.co[v] for v in f)
                mid = (p + q + r) / 3
                c = np.array([0.0, float(np.clip(mid[1], core[1][1], core[0][1])), core[0][2]])
                sense += float(np.cross(q - p, r - p) @ (mid - c))
                strip.append(f)
            for f in strip:
                f = f if sense > 0 else f[::-1]
                tack.face(f, tack.paper.uv("seat", *(place[v] for v in f)), crease=34.0 if n == 0 else 48.0)


# --------------------------------------------------------------------------------------------------
# Styles
# --------------------------------------------------------------------------------------------------

STYLES = {  # places in pixels of the mount's own sheet; a word names the view for the places after it; `bands` is the material of breastplate and browband
    "mount_pony": dict(
        seat=HORNED,
        stirrup=(0.290, -0.590), rosette=(367.8, 295, 4.7), bit=(329.0, 359.2, 6.0), billet=((532, 387), (544.5, 400), (556.5, 412.5)),
        breast=("flank", (461, 397), (450, 406), (437, 415), (424, 425), "front", (38, 432), (26, 443), (14, 451), (0, 456)),
        band=((0.0, 0.6, 1.0), (4.8, 5.4, 5.8)), bands="leather", clear=(0.0055, 0.0045), medal=(455.5, "heart"), chest=("leather", 464), studs=((444.5, 412.5, 6.0),),
        brow=("flank", (367.8, 295), (359, 289.5), (350, 284), (342.5, 280), "middle", (337.5, 276.5)), nose_band="leather",
        crown=("flank", (367.8, 294), (369.5, 281), (370, 270), "top", (370.5,)),
        cheek=("flank", (366.6, 297.5), (360.5, 311), (350, 328), (340.5, 342), (331.5, 354)),
        throat=("flank", (368.6, 298), (371.5, 313), (373.3, 330), (371.5, 345), "low", (369.5,)),
        nose=("middle", (305, 332.5), "flank", (315, 336), (324.5, 343), (331.5, 351.5)),
        **{"skirt lift": ((494, 505, 525, 545, 560, 575, 586), (0.030, 0.030, 0.029, 0.030, 0.032, 0.034, 0.035))}),
    "mount_horse": dict(
        stirrup=(0.352, -0.62), rosette=(374.5, 278.5, 4.6), bit=(336.4, 342.0, 6.0), billet=((527, 386.5), (538, 401), (547.5, 412)),
        breast=("flank", (462.5, 395), (446, 402), (431, 410), "front", (33, 415.5), (25, 422.5), (15, 431.5), (0, 441)), hang=(496, 376), join=(462.5, 395, 5.4),
        band=((0.0, 0.12, 0.7, 1.0), (4.2, 5.6, 6.2, 6.0)), medal=(441.5, "shield"), chest=("leather", 447),
        brow=("flank", (374.5, 278.5), (364, 270.5), (354, 268), (345.5, 269.5), "middle", (339.5, 274)), jewel=(274.5, "diadem"), nose_band="leather",
        crown=("flank", (374.5, 278), (377, 268), (379.5, 259), "top", (380.5,)),
        cheek=("flank", (374, 280), (370.5, 291), (361.5, 306), (351.5, 321), (342, 335.5)),
        throat=("flank", (375.5, 281), (379.5, 297), (381, 314), (379.5, 329), "low", (377,)),
        nose=("middle", (315.5, 316.5), "flank", (325, 320.5), (334, 327), (341.5, 334.5))),
    "mount_unicorn": dict(
        seat=HORNED,
        stirrup=(0.345, -0.61), rosette=(368, 298, 4.8), bit=(325.0, 358.4, 6.0), billet=((532, 387), (544.5, 400), (556.5, 412.5)),
        breast=("flank", (470, 389), (455, 398.5), (438, 409), (422, 419.5), "front", (38, 425), (28, 435), (15, 446), (0, 455)),
        band=((0.0, 0.05, 0.7, 1.0), (4.2, 4.6, 6.0, 6.2)), clear=(0.0060, 0.0076), medal=(455.5, "star"), chest=("metal", 462),
        brow=("flank", (368, 298), (359.5, 294.5), (351, 291), (342.5, 290.5), (334.5, 294), "middle", (327.5, 300)), jewel=(302.5, "drop"), nose_band="metal",
        crown=("flank", (368, 297), (369.5, 284), (371, 273), "top", (372,)),
        cheek=("flank", (367.5, 300), (362, 309.5), (352, 324), (341.5, 339.5), (332.5, 353)),
        throat=("flank", (368.5, 301), (372.5, 316), (374.5, 331), (373.5, 345), "low", (371.5,)),
        nose=("middle", (306, 334.5), "flank", (316, 337.5), (325, 344), (331.5, 352))),
    "mount_kirin": dict(
        seat=HORNED,
        stirrup=(0.322, -0.585), rosette=(366.5, 311.5, 4.8), bit=(326.4, 358.7, 6.0), billet=((532, 387), (544.5, 400), (556.5, 412.5)),
        breast=("flank", (470, 389), (455, 400), (440, 410), (424, 421), "front", (38, 427.5), (26, 438), (14, 448), (0, 456)),
        band=((0.0, 0.22, 0.30, 1.0), (4.2, 4.2, 6.6, 6.9)), clear=(0.0060, 0.0062), medal=(457.5, "heart"), chest=("leather", 464), studs=((444, 410.5, 6.0),),
        brow=("flank", (366.5, 311.5), (359.5, 304.5), (352, 298.5), (344, 296), (336, 298.5), "middle", (329.5, 302.5)), nose_band="metal",
        cheek=("flank", (365, 314), (357, 325.5), (346, 338.5), (333, 352)),
        throat=("flank", (368, 315), (372.5, 328), (374.5, 340), "low", (373,)),
        nose=("middle", (307.5, 335), "flank", (318, 338.5), (327, 345), (332, 352))),
}

PLATES = {  # outlines of ornaments in sheet pixels, from the top around the wearer's left: (across, up)
    "shield": ((0, 10.6), (6.2, 9), (10.3, 4.2), (9.8, -2.4), (5.6, -8.6), (0, -13), (-5.6, -8.6), (-9.8, -2.4), (-10.3, 4.2), (-6.2, 9)),
    "star": ((0, 14), (4, 4.8), (10.4, 0), (4, -4.8), (0, -14), (-4, -4.8), (-10.4, 0), (-4, 4.8)),
    "heart": ((0, 6.6), (5.4, 11.4), (11, 9.6), (13.2, 3.2), (9, -5.2), (0, -13.4), (-9, -5.2), (-13.2, 3.2), (-11, 9.6), (-5.4, 11.4)),
    "diadem": ((0, 8), (7, 4), (14, 0), (7, -4), (0, -10), (-7, -4), (-14, 0), (-7, 4)),
    "drop": ((0, 6), (5, 3), (5, -2), (0, -11), (-5, -2), (-5, 3)),
}
IRON = ((0.0, 0.150), (0.020, 0.146), (0.045, 0.118), (0.059, 0.074), (0.066, 0.028), (0.0675, 0.0), (0.054, -0.0045))  # half of a stirrup iron: (out, up)


def circle(r, n):
    return [(r * math.sin(2 * math.pi * i / n), r * math.cos(2 * math.pi * i / n)) for i in range(n)]


class Harness:
    """Straps and metal of one mount."""

    def __init__(self, t, coat, tack, saddle, style):
        self.t, self.k, self.coat, self.tack, self.saddle, self.style = t, t.k, coat, tack, saddle, style

    def spot(self, kind, *q):
        """Point of the coat for a place drawn on one view of the sheet."""
        t, c = self.t, self.coat
        if kind == "front":
            p = t.at(0.0, q[1], q[0])
            hit = c.ray((max(p[0], 1e-4), 4.0, p[2]), (0, -1, 0))
        elif kind == "flank":
            p = t.at(*q)
            return c.ray((2.0, p[1], p[2]), (-1, 0, 0))
        elif kind == "middle":  # on the profile of the face
            p = t.at(*q)
            hit = c.near((0.0, p[1], p[2]))[0]
        elif kind == "top":
            hit = c.ray((1e-4, t.at(q[0], 0.0)[1], 4.0), (0, 0, -1))
        else:  # "low": the first skin above the height sy, of the throat if not given
            p = t.at(q[0], q[1] if len(q) > 1 else 420.0)
            hit = c.ray((1e-4, p[1], p[2]), (0, 0, 1))
        if hit is not None and (kind != "front" or q[0] == 0):
            hit[0] = 0.0
        return hit

    def track(self, line):
        """Points of a strap from a line of the style, where words name the view for the places after them."""
        out, kind = [], None
        for q in line:
            if isinstance(q, str):
                kind = q
            else:
                p = self.spot(kind, *q)
                if p is None:
                    raise ValueError(f"no coat at {kind} {q}")
                out.append(p)
        return out

    def even(self, line, count=25, rounds=14):
        """The line without the bend where the drawn side and front view meet: evened out on the skin, its ends stay."""
        p = curve(np.asarray(line, float), np.linspace(0.0, 1.0, count))
        for _ in range(rounds):
            mean = 0.25 * p[:-2] + 0.5 * p[1:-1] + 0.25 * p[2:]
            p[1:-1] = [self.coat.near(q)[0] for q in mean]
        return list(p)

    def pair(self, make):
        """Build a part on the right side and mirror it."""
        faces, verts = len(self.tack.faces), len(self.tack.co)
        make()
        self.tack.mirror(faces, verts)

    def strap(self, line, half, band, look, rows, thick=0.004, ends=(True, True), box=True, **more):
        path = self.track(line) if isinstance(line[0], str) else line
        laid = self.tack.lay(path, half if isinstance(half, tuple) else half * self.k, rows=rows, **more)
        self.tack.ribbon(laid, thick, band, look, ends=ends, box=box, slope=0.0012)
        return laid

    # ---- saddle straps -------------------------------------------------------------------------------

    def girth(self):
        """The strap comes out below the flap, passes over the edge of the pad and ends in the wide sleeve below the chest."""
        k, s, tack = self.k, self.saddle, self.tack
        stiff = lambda r: self.coat.weights(r["base"], skip=("Front", "Rear", "Ear_"))  # the girth does not follow the elbows

        def make():
            top = tack.lay(s.path((511, 432), (511, 446), (510.5, 463)), 5.0 * k, ts=(0.0, 0.29, 0.44, 1.0), over=s.pads,
                           floor=((0.0, 0.29, 0.44, 1.0), (0.0175, 0.0165, 0.0155, 0.004)))
            tack.ribbon(top, 0.0045, "leather", "girth top", slope=0.003, weights=stiff)
            wide = ((0.0, 0.15, 0.6, 1.0), tuple(w * k for w in (6.8, 7.2, 8.4, 8.6)))
            low = tack.lay(s.path((510.5, 457.5), (511, 474), (512.5, 490), (513.5, None)), wide, rows=8, floor=((0, 0.10, 0.3), (0.0055, 0.0045, 0.002)), lift=0.0022)
            tack.ribbon(low, 0.0052, "leather", "girth", slope=0.004, ends=(True, False), weights=stiff)

        self.pair(make)

    def stirrups(self):
        """Leathers over the flaps, then hanging free, and the irons. Returns the place of the right tread.

        They stand out as they do on a boot. While nobody rides, the game lets them hang by the bones of `hang_stirrups`."""
        k, s, t = self.k, self.saddle, self.t
        out, drop = self.style["stirrup"]
        seat, column = t.at(t.spec["saddle"][0], self.style.get("seat row", 357.0)), self.style.get("leathers", 517.0)
        tread = np.array([out, s.px(column, 0)[1], seat[2] + drop])
        fine = min(1.0, k / 0.00449)  # thinner wire for the pony, whose irons are as wide as the others: they take the same boot
        a = math.radians(20.0)  # turned a little to the horse's side: it shows its shape from there and still takes a boot, 100 mm wide
        wide, ahead = np.array([math.cos(a), -math.sin(a), 0.0]), np.array([math.sin(a), math.cos(a), 0.0])
        up = np.array([0.0, 0.0, 1.0])

        def make():
            rows = self.tack.lay(s.path((column, "skirt"), (column, 410), (column, 442)), 4.0 * k, ts=(0.0, 0.33, 0.66, 1.0), over=s.flat)
            last, eye = rows[-1], tread + up * 0.146
            way = np.array([0.0, math.copysign(1.0, last["side"][1]), 0.0])
            for f in (0.34, 1.0):
                rows.append(dict(mid=last["mid"] + (eye - last["mid"]) * f, side=unit(last["side"] * (1 - f) + way * f), out=unit(last["out"] * (1 - f) + np.array([1.0, 0.0, 0.0]) * f),
                                 half=4.0 * k * (1 - 0.12 * f), base=last["base"], w={"Leather_R": 1.0}))
            self.tack.joints = {"Leather": (last["mid"], eye), "Iron": (eye, tread)}
            self.tack.ribbon(rows, 0.0055, "leather", "leathers", slope=0.0035)
            loop = [(x, y) for x, y in IRON] + [(-x, y) for x, y in IRON[:0:-1]]
            n, points, away, size = len(loop), [], [], []
            for i, (x, y) in enumerate(loop):
                d = np.array(loop[(i + 1) % n]) - np.array(loop[i - 1])
                d = unit((-d[1], d[0]))
                d = -d if d @ np.array([x, y - 0.06]) < 0 else d
                points.append(tread + wide * x + up * y)
                away.append(wide * d[0] + up * d[1])
                size.append(tuple(q * fine for q in ((0.0095, 0.0115) if y < 0.01 else (0.0070, 0.0063))))
            self.tack.wire(points, away, [ahead] * n, size, {"Iron_R": 1.0}, "stirrup")

        self.pair(make)
        return tread

    def billets(self):
        """The short strap with a buckle across the flap and the stud under the pommel."""
        k, s = self.k, self.saddle

        def make():
            rows = self.tack.lay(s.path(*self.style["billet"]), 2.5 * k, ts=(0.0, 0.45, 0.78, 1.0), floor=((0.0, 0.1), (0.026, 0.0)), over=s.flat)
            self.tack.ribbon(rows, 0.0050, "leather", "billet", slope=0.0030)
            r = rows[1]
            along = unit(np.cross(r["side"], r["out"]))
            self.tack.badge(r["mid"] + r["out"] * 0.0035, r["out"], along, [(x * k, y * k) for x, y in ((3.6, 2.4), (3.6, -2.4), (-3.6, -2.4), (-3.6, 2.4))], 0.0045,
                            self.coat.weights(r["base"]), lift=0.0, bend=0.0, bevel=False, look="buckle")
            q = s.px(504.5, 363.0)
            hit, n, *_ = s.whole.ray_cast(Vector((1.0, q[1], q[2])), Vector((-1.0, 0.0, 0.0)))
            if hit is not None:
                self.stud(np.array(hit[:]), np.array(n[:]) * (1 if n[0] > 0 else -1), 1.7 * k, 0.004)

        self.pair(make)

    def stud(self, p, out, r, h):
        a = unit(np.cross(out, (0.0, 0.0, 1.0)))
        b, w, cell = np.cross(out, a), self.coat.weights(p), self.tack.plain("metal", "stud")
        ring = [self.tack.put(p + (a * x + b * y) - out * 0.001, w) for x, y in circle(r, 6)]
        top = self.tack.put(p + out * h, w)
        for i in range(6):
            self.tack.face((ring[i], ring[(i + 1) % 6], top), self.tack.paper.uv(cell, (0.01, 0.01), (0.03, 0.01), (0.02, 0.03)), out, 120.0)

    # ---- breastplate ---------------------------------------------------------------------------------

    def breastplate(self):
        k, style, t, tack = self.k, self.style, self.t, self.tack
        band = self.even(self.track(style["breast"]))
        if "hang" in style:  # a leather strap comes from the saddle and holds the band by a ring
            sx, sy, r = style["join"]
            strap = self.saddle.path(style["hang"], (484, 383.5)) + [self.spot("flank", 474, 389), self.spot("flank", sx + 2, sy - 1)]
            self.pair(lambda: self.strap(strap[::8] + strap[-2:], 2.8, "leather", "strap", 5, floor=((0.0, 0.25, 0.42, 0.65), (0.019, 0.019, 0.017, 0.004)), over=self.saddle.pads))
            q, n = self.coat.near(band[0])
            self.pair(lambda: tack.ring(q + n * 0.0095, n, r * k, 0.0055, self.coat.weights(q)))
        shares, half = style["band"]
        self.pair(lambda: self.strap(band, (shares, tuple(w * k for w in half)), style.get("bands", "metal"), "band", 10, 0.0048, floor=((0.0, 0.05), style.get("clear", (0.004, 0.003))), ends=(True, False), box=False))
        for sx, sy, r in style.get("studs", ()):
            q, n = self.coat.near(self.spot("flank", sx, sy))
            self.pair(lambda: tack.badge(q, n, (0, 0, 1), circle(r * k, 8), 0.0075, self.coat.weights(q), lift=0.0045, bevel=False, look="rosette"))
        tack.now = "chest strap"
        material, sy = style["chest"]
        self.pair(lambda: self.chest_strap(sy, 503 + self.saddle.shift, 4.2 * k, material))
        tack.now = "medal"
        sy, kind = style["medal"]
        q = self.spot("front", 0, sy)
        n = self.coat.near(q)[1]
        tack.badge(q, (0.0, n[1], n[2]), (0, 0, 1), [(x * k, y * k) for x, y in PLATES[kind]], 0.0085, None, lift=0.0045, look=kind)  # it bends with the breast

    def chest_strap(self, top, low, half, band, lift=0.0052, thick=0.0042):
        """Right half of the strap between the forelegs, from the height `top` of the front view to the place `low` of the
        side view. Its rows lie on the skin's own edges, so it folds exactly as the breast does and can lie close."""
        t, tack = self.t, self.tack
        middle, beside = (np.array([t.co[t.rows[r][j]] for r in ("S7", "S6", "S5", "S4", "S3", "S2", "S1", "S0", "B4")], float) for j in (-1, -2))
        middle[:, 0] = 0.0
        px = t.pixel(middle)
        at = lambda line, value: float(np.interp(value, line, np.arange(len(line))))
        first, last = at(px[:4, 1], top), at(px[:, 0], low)
        run, rows = 0.0, []
        for x in [first] + [i for i in range(len(px)) if first + 0.2 < i < last - 0.2] + [last]:
            i = min(int(x), len(px) - 2)
            a, b = (line[i] + (line[i + 1] - line[i]) * (x - i) for line in (middle, beside))
            rows.append((a, a + (b - a) * min(1.0, half / b[0])))
        cell = tack.paper.cell(tack.now, band, (-half - thick, half + thick), (0.0, sum(np.linalg.norm(b[0] - a[0]) for a, b in zip(rows[:-1], rows[1:]))), "chest", half=half)
        old = None
        for a, e in rows:
            (_, n), (_, m) = self.coat.near(a), self.coat.near(e)
            n = unit((0.0, n[1], n[2]))
            m = unit(n + m)
            wa, we = self.coat.weights(a), self.coat.weights(e)
            new = [tack.put(a + n * (lift + thick), wa), tack.put(e + m * (lift + thick) - np.array([0.0012, 0, 0]), we), tack.put(e + m * lift, we)]
            if old:
                run += float(np.linalg.norm(a - before))
                uv = tack.paper.uv(cell, (0, last_run), (half, last_run), (half, run), (0, run), (half + thick, last_run), (half + thick, run))
                tack.face((old[0], old[1], new[1], new[0]), uv[:4], n, 75.0)
                tack.face((old[1], old[2], new[2], new[1]), [uv[1], uv[4], uv[5], uv[2]], (1.0, 0.0, 0.0), 75.0)
            if old is None or a is rows[-1][0]:
                tack.face(new, [tack.paper.uv(cell, (half, run))[0]] * 3, (0.0, 0.0, 1.0) if old is None else (0.0, -1.0, 0.0), 38.0)
            old, before, last_run = new, a, run

    # ---- bridle --------------------------------------------------------------------------------------

    def bridle(self):
        k, s, tack = self.k, self.style, self.tack
        if "crown" in s:
            tack.now = "crown"
            self.pair(lambda: self.strap(s["crown"], 2.4, "leather", "crown", 5, ends=(True, False)))
        tack.now = "throat"
        self.pair(lambda: self.strap(s["throat"], 1.8, "leather", "throat", 6, ends=(True, False)))
        tack.now = "cheek"
        self.pair(lambda: self.strap(s["cheek"], 2.3, "leather", "cheek", 5))
        tack.now = "nose"
        self.pair(lambda: self.strap(s["nose"], 3.0, s["nose_band"], "nose", 5, ends=(False, True)))
        tack.now = "brow"
        self.pair(lambda: self.strap(s["brow"], ((0.0, 0.6, 1.0), (2.6 * k, 3.0 * k, 3.4 * k)), s.get("bands", "metal"), "brow", 7, ends=(True, False)))
        tack.now = "rosette"
        sx, sy, r = s["rosette"]
        q, n = self.coat.near(self.spot("flank", sx, sy))
        self.pair(lambda: tack.badge(q, n, (0, 0, 1), circle(r * k, 8), 0.0075, self.coat.weights(q), lift=0.0035, bevel=False, look="rosette"))
        tack.now = "bit"
        sx, sy, r = s["bit"]
        p, m = self.coat.near(self.spot("flank", sx, sy))
        m, lift = self.beside_jaw(p, r * k)
        y, z = -0.86 * r * k, -0.50 * r * k  # the rein hangs from the lower back of the ring
        self.bit = p + (lift - (m[1] * y + m[2] * z) / m[0], y, z)
        self.pair(lambda: tack.ring(p + (lift, 0.0, 0.0), m, r * k, (1.7 * k, 1.06 * k), self.coat.weights(p), count=10, look="bit"))
        if "jewel" in s:
            tack.now = "jewel"
            sy, kind = s["jewel"]
            q = self.spot("front", 0, sy)
            n = self.coat.near(q)[1]
            tack.badge(q, (0.0, n[1], n[2]), (0, 0, 1), [(x * k, y * k) for x, y in PLATES[kind]], 0.007, {"Head": 1.0}, lift=0.004, look=kind)


    def beside_jaw(self, p, radius, clear=0.0075):
        """Plane for a ring around `p` that lies as close to the side of the jaw as it can: its normal and its distance outward."""
        w = np.linspace(0.0, 2.0 * math.pi, 28, endpoint=False)
        d = np.concatenate([np.stack([np.cos(w), np.sin(w)], 1) * radius * f for f in (0.92, 1.0, 1.0 + 0.006 / radius)])
        skin = [self.coat.ray((2.0, p[1] + y, p[2] + z), (-1, 0, 0)) for y, z in d]
        on = [i for i, q in enumerate(skin) if q is not None and q[0] > 0.0]
        high, d = np.array([skin[i][0] - p[0] for i in on]), d[on]
        best = None
        for back in np.arange(0.0, 0.75, 0.05):
            for down in np.arange(-0.3, 0.35, 0.05):
                over = high + d @ (back, down)
                cost = float(over.max() - over.mean()) + 0.004 * (back + 2.0 * abs(down))
                if best is None or cost < best[0]:
                    best = cost, back, down, float(over.max())
        _, back, down, lift = best
        far = max(float(np.linalg.norm(q - self.coat.near(q)[0])) for q in (p + np.array([lift + clear - y * back - z * down, y, z]) for y, z in d))
        print(f"[tack] bit ring {1000 * (lift + clear):.0f} mm out, slopes {back:.2f} {down:.2f}, at most {1000 * far:.0f} mm from the jaw")
        return unit((1.0, back, down)), lift + clear


def hang_stirrups(arm, tack):
    """Two bones for each stirrup, the leather's and the iron's."""
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    bones = arm.data.edit_bones
    for s, x in (("R", 1), ("L", -1)):
        parent = bones["Spine_02"]
        for name, ends in tack.joints.items():
            b = bones.get(f"{name}_{s}") or bones.new(f"{name}_{s}")
            b.head, b.tail = (Vector(q * (x, 1, 1)) for q in ends)
            b.roll, b.use_connect, b.use_deform, b.parent = 0.0, False, True, parent
            parent = b
    bpy.ops.object.mode_set(mode="OBJECT")


def build(t, shape, mount_id):
    """All tack of one mount. Returns the parts and the places of its sockets."""
    coat, style = Coat(shape), STYLES[mount_id]
    tack = Tack(coat, t.k)
    saddle = Saddle(t, coat, tack, style)
    parts = Harness(t, coat, tack, saddle, style)
    tread = None
    for tack.now in ("girth", "stirrups", "billets", "breastplate", "bridle"):
        tread = getattr(parts, tack.now)() if tread is None else (getattr(parts, tack.now)(), tread)[1]
    places = {"Stirrup": tread, "ReinBit": parts.bit}
    return tack, {f"{name}_{s}": q * (x, 1, 1) for name, q in places.items() for s, x in (("R", 1), ("L", -1))}
