"""Heads and body repairs of the ground mounts horse, unicorn and kirin.

The heads are lofted from cross-sections traced from the approved Gate A sheets: closed muzzle with a real
mouth fold, nostrils, cheeks and separate ears. They replace the old heads in front of a cut through the neck.
Used by `build_ground_mounts.py`. Coordinates are Blender's: +Y forward, +Z up, right side +X.
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import clean_and_decimate as cad
import ground_legs
import ground_rig

PX = 0.00473  # metres per pixel of the sheets; their side view of the head has the eye at (350, 292)


class Shape:
    """Editable copy of a skinned mesh. Faces keep their material, corner UVs, normals and outline thickness."""

    def __init__(self):
        self.co, self.w, self.faces, self.mat, self.uv, self.uv2, self.nrm, self.alpha = [], [], [], [], [], [], [], []
        self.materials = []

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


# --------------------------------------------------------------------------------------------------
# Head template in sheet pixels. Every ring runs from D (forehead side) to V (throat side) with half
# widths at shares h of the way; `bow` moves the middle of a ring back.
# --------------------------------------------------------------------------------------------------

H9 = (0.0, 0.065, 0.19, 0.34, 0.52, 0.69, 0.83, 0.945, 1.0)
MAIN = [  # D, V, half widths at H9, bow
    ((377, 249.5), (385, 334), (0, 9.5, 16.5, 20.0, 21.0, 20.0, 16.5, 9.0, 0), 13.0),
    ((366, 249), (379.5, 334), (0, 12.0, 19.5, 23.5, 26.5, 26.5, 22.5, 12.0, 0), 9.0),
    ((355, 257), (367, 337), (0, 12.5, 22.0, 26.5, 27.0, 25.5, 21.5, 11.5, 0), 4.0),
    ((345, 268.5), (355, 341.5), (0, 12.5, 24.5, 26.5, 25.0, 22.5, 18.5, 10.5, 0), 1.0),
    ((335.5, 284), (346, 346.5), (0, 11.0, 19.8, 23.0, 22.8, 18.6, 15.2, 9.5, 0), 0.0),
    ((327.5, 298), (338.6, 350.5), (0, 9.8, 15.8, 19.0, 19.0, 15.8, 13.6, 9.6, 0), 0.0),
]
HU = (0.0, 0.085, 0.24, 0.42, 0.62, 0.83, 1.0)
UPPER = [  # D, point M on the mouth line, half widths at HU
    ((319, 312), (331.6, 350.3), (0, 8.8, 13.6, 15.8, 15.6, 14.6, 12.6)),
    ((310.5, 327.5), (327.4, 356.2), (0, 8.6, 13.0, 14.8, 15.0, 14.2, 12.0)),
    ((304.2, 339.5), (323.2, 360.8), (0, 8.0, 12.4, 14.6, 14.6, 13.4, 11.0)),
    ((302.2, 348.0), (318.8, 364.0), (0, 7.0, 11.0, 12.8, 13.0, 11.6, 9.0)),
    ((304.6, 356.0), (313.0, 364.8), (0, 4.6, 7.6, 8.8, 8.8, 7.8, 5.6)),
]
LOWER = [  # M, V, half width at M, half width and share of the side point
    ((331.7, 350.5), (336.4, 355.6), 12.4, 11.6, 0.58),
    ((327.5, 356.4), (335.0, 361.4), 11.8, 11.6, 0.58),
    ((323.3, 361.0), (330.8, 366.2), 10.7, 10.2, 0.58),
    ((319.0, 364.2), (324.4, 368.2), 8.4, 7.6, 0.58),
]
NOSTRIL = (2, 3)  # ring of UPPER and place on it


class Loft:
    """Points and triangles built from rings. Rings turn the same way; `bridge` and `zipper` join them into a skin."""

    def __init__(self):
        self.co, self.faces, self.tag = [], [], []

    def put(self, points, tag=""):
        i = len(self.co)
        self.co += [np.asarray(q, float) for q in points]
        self.tag += [tag] * len(points)
        return list(range(i, i + len(points)))

    def bridge(self, a, b):
        """Triangles between two closed rings of equal length."""
        n = len(a)
        for k in range(n):
            self.quad(a[k], a[(k + 1) % n], b[(k + 1) % n], b[k])

    def quad(self, a, b, c, d):
        p = self.co
        if np.linalg.norm(p[a] - p[c]) <= np.linalg.norm(p[b] - p[d]):
            self.faces += [(a, b, c), (a, c, d)]
        else:
            self.faces += [(a, b, d), (b, c, d)]

    def zipper(self, a, b):
        """Triangles between two closed rings of different length; both start at the same place."""
        p, n, m = self.co, len(a), len(b)
        i = j = 0
        while i < n or j < m:
            a0, a1, b0, b1 = a[i % n], a[(i + 1) % n], b[j % m], b[(j + 1) % m]
            da = np.linalg.norm(p[a1] - p[b0]) if i < n else 9e9
            db = np.linalg.norm(p[a0] - p[b1]) if j < m else 9e9
            if (da + 0.35 * abs((i + 1) / n - j / m) <= db + 0.35 * abs(i / n - (j + 1) / m)) and i < n:
                self.faces.append((a0, a1, b0))
                i += 1
            else:
                self.faces.append((a0, b1, b0))
                j += 1

    def cap(self, ring, turn=False):
        """Flat fan over a ring; it faces the way the rings run, or back with `turn`."""
        for k in range(1, len(ring) - 1):
            f = (ring[0], ring[k], ring[k + 1])
            self.faces.append(f[::-1] if turn else f)

    def tube(self, points, radii, sides, tag=""):
        """Round, tapered tube along a curve; it ends in a point, its start stays open."""
        points = [np.asarray(q, float) for q in points]
        side, prev = None, None
        for i, (q, r) in enumerate(zip(points, radii)):
            t = points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]
            t = t / np.linalg.norm(t)
            side = np.cross(t, (1.0, 0.0, 0.0)) if side is None else side - t * float(side @ t)
            side = side / np.linalg.norm(side)
            up = np.cross(t, side)
            if i == len(points) - 1:
                end = self.put([q], tag)[0]
                for k in range(sides):
                    self.faces.append((prev[k], prev[(k + 1) % sides], end))
                break
            ring = self.put([q + r * (math.cos(2 * math.pi * k / sides) * side + math.sin(2 * math.pi * k / sides) * up) for k in range(sides)], tag)
            if prev:
                self.bridge(prev, ring)
            prev = ring


class Head(Loft):
    """Head template placed on one mount: `eye` (y, z), `scale`, nose-up `tilt` in degrees, `slim` width factor."""

    def __init__(self, eye, scale, tilt=0.0, slim=1.0):
        super().__init__()
        self.eye, self.s, self.a, self.slim = np.array(eye, float), scale, math.radians(tilt), slim

    def p(self, sx, sy, w=0.0):
        """Sheet pixel and half width to a point of the mount."""
        y, z = (350.0 - sx) * PX * self.s, (292.0 - sy) * PX * self.s
        c, s = math.cos(self.a), math.sin(self.a)
        return np.array([w * PX * self.s * self.slim, self.eye[0] + y * c - z * s, self.eye[1] + z * c + y * s])

    def pixel(self, q):
        """Inverse of `p`: sheet pixel of points (n, 3)."""
        q = np.atleast_2d(q)
        dy, dz = q[:, 1] - self.eye[0], q[:, 2] - self.eye[1]
        c, s = math.cos(self.a), math.sin(self.a)
        y, z = dy * c + dz * s, dz * c - dy * s
        k = PX * self.s
        return 350.0 - y / k, 292.0 - z / k, q[:, 0] / (k * self.slim)

    def ring(self, half, tag):
        """Closed ring from its right half (both ends on the middle plane), running over the right side first."""
        ids = self.put(half, tag)
        left = self.put([q * (-1, 1, 1) for q in half[-2:0:-1]], tag)
        return ids + left

    def build(self, neck, ear):
        """`neck` is the ordered loop where the old neck ends, `ear` a dict of ear settings."""
        self.neck = self.put(neck, "neck")
        rings = []
        for (d, v, ws, bow) in MAIN:
            half = []
            for h, w in zip(H9, ws):
                back = bow * math.exp(-((h - 0.58) / 0.26) ** 2)
                half.append(self.p(d[0] + (v[0] - d[0]) * h + back, d[1] + (v[1] - d[1]) * h, w))
            rings.append(self.ring(half, "head"))
        self.zipper(self.neck, rings[0])
        for a, b in zip(rings[:-1], rings[1:]):
            self.bridge(a, b)
        last, n = rings[-1], 16
        # split behind the mouth corner: 0..6 upper lip and nose, 6..8 chin
        up_r, up_l = last[0:7], [last[0]] + last[:9:-1]
        lo_r, lo_l = last[6:9], [last[10], last[9], last[8]]
        roof = self.put([0.5 * (self.co[last[6]] + self.co[last[10]]) + self.up(6.0)], "mouth")[0]
        # upper jaw
        prev_r, prev_l, prev_m, grid = up_r, up_l, roof, []
        for d, m, ws in UPPER:
            pts = [self.p(d[0] + (m[0] - d[0]) * h, d[1] + (m[1] - d[1]) * h, w) for h, w in zip(HU, ws)]
            r = self.put(pts, "head")
            l = [r[0]] + self.put([q * (-1, 1, 1) for q in pts[1:]], "head")
            mid = self.put([pts[-1] * (0, 1, 1) + self.up(5.0)], "mouth")[0]
            for k in range(6):
                self.quad(prev_r[k], prev_r[k + 1], r[k + 1], r[k])
                self.quad(prev_l[k + 1], prev_l[k], l[k], l[k + 1])
            self.quad(prev_r[6], prev_m, mid, r[6])
            self.quad(prev_m, prev_l[6], l[6], mid)
            prev_r, prev_l, prev_m = r, l, mid
            grid.append((r, l))
        c = self.put([self.p(307.6, 361.4)], "head")[0]
        rim = prev_r + [prev_m] + prev_l[:0:-1]
        for k in range(len(rim)):
            self.faces.append((rim[k], rim[(k + 1) % len(rim)], c))
        # lower lip and chin
        prev_r, prev_l, prev_m = lo_r, lo_l, roof
        for m, v, wm, wv, hs in LOWER:
            pts = [self.p(*m, wm), self.p(m[0] + (v[0] - m[0]) * hs, m[1] + (v[1] - m[1]) * hs, wv), self.p(*v)]
            r = self.put(pts, "chin")
            l = self.put([q * (-1, 1, 1) for q in pts[:2]], "chin") + [r[2]]
            mid = self.put([pts[0] * (0, 1, 1) - self.up(1.0)], "mouth")[0]
            for k in range(2):
                self.quad(prev_r[k], prev_r[k + 1], r[k + 1], r[k])
                self.quad(prev_l[k + 1], prev_l[k], l[k], l[k + 1])
            self.quad(prev_m, prev_r[0], r[0], mid)
            self.quad(prev_l[0], prev_m, mid, l[0])
            prev_r, prev_l, prev_m = r, l, mid
        c = self.put([self.p(318.6, 366.4)], "chin")[0]
        rim = [prev_m] + prev_r + prev_l[1::-1]
        for k in range(len(rim)):
            self.faces.append((rim[k], rim[(k + 1) % len(rim)], c))
        for side in range(2):
            self.nostril(grid, side)
        for sgn in (1, -1):
            self.ear(sgn, **ear)
        return self

    def up(self, px):
        """Vector of `px` pixels from the mouth line toward the bridge of the nose."""
        return self.p(350 - 0.62 * px, 292 - 0.78 * px) - self.p(350, 292)

    def nostril(self, grid, side):
        """Replace the four quads around one grid point by a raised rim and a deep, comma-shaped hole."""
        i, k = NOSTRIL
        g = [grid[j][side] for j in (i - 1, i, i + 1)]
        c = g[1][k]
        rim = [g[0][k - 1], g[1][k - 1], g[2][k - 1], g[2][k], g[2][k + 1], g[1][k + 1], g[0][k + 1], g[0][k]]
        patch = set(rim) | {c}
        self.faces = [f for f in self.faces if not patch.issuperset(f)]
        sgn = 1.0 if side == 0 else -1.0
        out = np.array([0.86 * sgn, 0.45, 0.10])
        out /= np.linalg.norm(out)
        centre = self.p(311.8, 347.2, 14.6 * sgn)
        edge = []
        for j in rim:
            d = self.co[j] - centre
            d = d - out * float(d @ out)
            edge.append(centre + d * 0.60 + out * 0.0055 * self.s)
        edge = self.put(edge, "nostril")
        pit = self.put([centre + (self.co[j] - centre) * 0.55 - out * 0.016 * self.s for j in edge], "pit")
        end = self.put([centre - out * 0.020 * self.s], "pit")[0]
        n = len(rim)
        for j in range(n):
            a, b = j, (j + 1) % n
            for q in ((rim[a], rim[b], edge[b], edge[a]), (edge[a], edge[b], pit[b], pit[a])):
                self.quad(*(q if side == 1 else q[::-1]))
            t = (pit[a], pit[b], end)
            self.faces.append(t if side == 1 else t[::-1])
        self.dead = getattr(self, "dead", []) + [c]

    def ear(self, sgn, base, tip, width, depth, bend=0.0, face=(0.55, 0.80, 0.10), fold=0.62):
        """Closed cupped ear from `base` to `tip` (sheet pixels with half width as third value). `face` is where it opens to."""
        a, b = self.p(*base), self.p(*tip)
        axis = (b - a) / np.linalg.norm(b - a)
        f = np.array(face, float)
        c, s = math.cos(self.a), math.sin(self.a)
        f = np.array([f[0], f[1] * c - f[2] * s, f[2] * c + f[1] * s])
        f = f - axis * float(f @ axis)
        f /= np.linalg.norm(f)
        side = np.cross(axis, f)
        side /= np.linalg.norm(side)
        k = PX * self.s
        ln = np.linalg.norm(b - a)
        rows = []
        for t, wd in ((-0.22, 0.60), (0.12, 0.88), (0.38, 1.0), (0.62, 0.84), (0.83, 0.47)):
            o = a + axis * ln * t + side * bend * k * math.sin(math.pi * max(0.0, t)) - f * 0.10 * ln * math.sin(math.pi * max(0.0, min(1.0, t)))
            w, d = width * wd * k, depth * k * (0.45 + 0.55 * wd)
            row = []
            for u, v in ((1.0, 0.30), (0.72, -0.62), (0.0, -1.0), (-0.72, -0.62), (-1.0, 0.30), (-0.52, 0.10 - fold * 0.35), (0.0, -fold), (0.52, 0.10 - fold * 0.35)):
                row.append(o + side * u * w + f * v * d)
            rows.append([q * (sgn, 1, 1) for q in row])
        tags = "ear_R" if sgn > 0 else "ear_L"
        ids = [self.put(r, tags) for r in rows]
        end = self.put([(b - f * 0.02 * ln) * (sgn, 1, 1)], tags)[0]
        start = len(self.faces)
        for r0, r1 in zip(ids[:-1], ids[1:]):
            self.bridge(r0, r1)
        for j in range(8):
            self.faces.append((ids[-1][j], ids[-1][(j + 1) % 8], end))
        for j in range(1, 7):
            self.faces.append((ids[0][0], ids[0][j + 1], ids[0][j]))
        vol = sum(float(np.dot(self.co[x], np.cross(self.co[y], self.co[z]))) for x, y, z in self.faces[start:])
        if vol < 0:
            self.faces[start:] = [f_[::-1] for f_ in self.faces[start:]]
        self.inner = getattr(self, "inner", []) + [r[j] for r in ids for j in (5, 6, 7)]


HEADS = {  # eye (y, z), scale, tilt and slimness of the head; cut through the old neck: point on the crest, point on the throat
    "mount_horse": dict(head=dict(eye=(1.440, 1.752), scale=1.08), cut=((1.215, 1.93), (1.245, 1.55)),
                        ear=dict(base=(365.0, 259, 16.0), tip=(356.5, 226, 22.0), width=7.6, depth=6.2)),
    "mount_unicorn": dict(head=dict(eye=(0.934, 1.740), scale=1.04, slim=0.95), cut=((0.705, 1.925), (0.750, 1.535)),
                          ear=dict(base=(365.0, 259, 16.0), tip=(357.5, 225, 21.5), width=7.0, depth=5.8)),
    "mount_kirin": dict(head=dict(eye=(0.700, 1.578), scale=1.00, tilt=4.0), cut=((0.465, 1.645), (0.600, 1.300)),
                        ear=dict(base=(367.5, 262, 21.0), tip=(379.0, 250, 48.0), width=8.0, depth=5.6, face=(0.10, 0.92, -0.10))),
}


def to_bmesh(shape, faces):
    """Welded bmesh of some faces with their weights (bone names returned) and second UVs."""
    shape.weld(faces)
    bm = bmesh.new()
    lay, u2 = bm.verts.layers.deform.new(), bm.loops.layers.uv.new("b")  # layers first: adding them later frees the vertices
    used = sorted({v for i in faces for v in shape.faces[i]})
    bv = {v: bm.verts.new(shape.co[v]) for v in used}
    names = sorted({k for v in used for k in shape.w[v]})
    for v in used:
        for k, x in shape.w[v].items():
            bv[v][lay][names.index(k)] = x
    for i in faces:
        f = bm.faces.new([bv[v] for v in shape.faces[i]])
        for l, uv in zip(f.loops, shape.uv2[i]):
            l[u2].uv = uv
    return bm, names


def from_bmesh(shape, bm, names, old_faces):
    """Put an edited bmesh back in place of `old_faces`; returns the index of its first vertex."""
    lay, u2 = bm.verts.layers.deform.active, bm.loops.layers.uv.active
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    shape.drop(old_faces)
    base = len(shape.co)
    for v in bm.verts:
        shape.co.append(np.array(v.co[:]))
        shape.w.append({names[k]: x for k, x in v[lay].items() if x > 1e-4})
    mat = shape.index("mat_mount_body")
    for f in bm.faces:
        shape.add([[v.index for v in f.verts]], mat, base)
        shape.uv2[-1] = [tuple(l[u2].uv) for l in f.loops]
    return base


def walk(edges, start_key, next_key):
    """Ordered vertex indices of a closed boundary, beginning at the largest `start_key` and going first to the larger `next_key`."""
    nxt, verts = {}, {}
    for e in edges:
        for a, b in ((0, 1), (1, 0)):
            nxt.setdefault(e.verts[a].index, []).append(e.verts[b].index)
            verts[e.verts[a].index] = e.verts[a]
    start = max(nxt, key=lambda i: start_key(verts[i].co))
    loop, prev, cur = [start], start, max(nxt[start], key=lambda i: next_key(verts[i].co))
    while cur != start:
        loop.append(cur)
        prev, cur = cur, next(i for i in nxt[cur] if i != prev)
    return loop


NECK = {  # side view (y, z) of points of the old neck and where the sheets have them; the pull fades out within 0.5 m
    "mount_unicorn": (((0.715, 1.86), (0.705, 1.925)), ((0.745, 1.47), (0.750, 1.535)), ((0.50, 1.70), (0.490, 1.735)), ((0.60, 1.30), (0.605, 1.325)),
                      ((0.47, 1.00), (0.555, 1.015)), ((0.52, 1.10), (0.590, 1.120)), ((0.42, 0.90), (0.470, 0.905)),
                      ((0.24, 1.50), (0.24, 1.50)), ((0.32, 0.70), (0.32, 0.70)), ((0.25, 1.00), (0.25, 1.00)), ((0.10, 1.40), (0.10, 1.40))),
    "mount_kirin": (((0.500, 1.55), (0.465, 1.645)), ((0.625, 1.20), (0.600, 1.300)), ((0.630, 1.15), (0.575, 1.180)), ((0.60, 1.03), (0.550, 1.040)),
                    ((0.52, 0.90), (0.500, 0.905)), ((0.37, 1.42), (0.335, 1.475)), ((0.28, 1.32), (0.265, 1.345)), ((0.15, 1.31), (0.15, 1.31)),
                    ((0.40, 0.78), (0.40, 0.78)), ((0.0, 1.27), (0.0, 1.27)), ((0.30, 1.00), (0.30, 1.00))),
}


def bend_neck(shape, pairs):
    """Move the skin smoothly so that each first point lands on its second one (side view)."""
    src, dst = np.array([a for a, _ in pairs]), np.array([b for _, b in pairs])

    def kernel(d, reach=0.5):
        t = np.clip(1.0 - d / reach, 0.0, None)
        return t ** 4 * (4.0 * d / reach + 1.0)

    w = np.linalg.solve(kernel(np.linalg.norm(src[:, None] - src[None], axis=2)), dst - src)
    ids = sorted({v for i in shape.of("mat_mount_body") for v in shape.faces[i]})
    q = np.array([shape.co[v][1:] for v in ids])
    move = kernel(np.linalg.norm(q[:, None] - src[None], axis=2)) @ w
    for v, m in zip(ids, move):
        shape.co[v] = shape.co[v] + np.array([0.0, m[0], m[1]])


def cut_neck(shape, crest, throat):
    """Remove the skin in front of the plane through `crest` and `throat`; returns the ordered loop left behind."""
    skin = shape.of("mat_mount_body")
    bm, names = to_bmesh(shape, skin)
    c, t = np.array([0.0, *crest]), np.array([0.0, *throat])
    d = (t - c) / np.linalg.norm(t - c)
    ahead = np.array([0.0, -d[2], d[1]])
    if ahead[1] < 0:
        ahead = -ahead
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-4, plane_co=Vector(c), plane_no=Vector(ahead), clear_outer=False, clear_inner=False)
    # only the neck side: walk from the trunk without crossing the plane
    dist = {f: float((np.array(f.calc_center_median()[:]) - c) @ ahead) for f in bm.faces}
    seed = min(bm.faces, key=lambda f: f.calc_center_median().y)
    keep, stack = {seed}, [seed]
    while stack:
        for e in stack.pop().edges:
            for g in e.link_faces:
                if g not in keep and (dist[g] < 0.0 or g.calc_center_median().z < min(throat[1], crest[1]) - 0.12):
                    keep.add(g)
                    stack.append(g)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f not in keep], context="FACES")
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bmesh.ops.remove_doubles(bm, verts=[v for v in bm.verts if v.is_boundary], dist=0.004)
    base = from_bmesh(shape, bm, names, skin)
    near = [e for e in bm.edges if e.is_boundary and abs(float((np.array(((e.verts[0].co + e.verts[1].co) / 2)[:]) - c) @ ahead)) < 0.01]
    loop = walk(near, lambda q: q.z - 10 * abs(q.x), lambda q: q.x)  # over the right side first, like the head rings
    bm.free()
    return [base + i for i in loop]


def rebuild(arm, obj, mount_id):
    """New head, legs and accents on the old trunk, with joints and weights to match. Returns the head and the rig."""
    shape = Shape.read(obj)
    if mount_id in NECK:
        bend_neck(shape, NECK[mount_id])
    head = add_head(shape, arm, mount_id)
    legs = ground_legs.new_legs(shape, arm, mount_id)
    if mount_id == "mount_kirin":
        new_antlers(shape, head)
    if mount_id == "mount_unicorn":
        move_horn(shape, head)
    place_eyes(shape, arm, mount_id, head)
    thin_eyes(shape)
    skin = sorted({v for i in shape.of("mat_mount_body") for v in shape.faces[i]})
    rig = ground_rig.Rig(arm, mount_id, legs, min(shape.co[v][2] for v in skin if abs(shape.co[v][0]) < 0.05 and shape.co[v][1] < head.p(383, 330)[1]))
    rig.place_bones(arm)
    own = {head.base + i for i, t in enumerate(head.tag) if t in ("chin", "ear_R", "ear_L")}
    feet = {v for v, w in enumerate(shape.w) if len(w) == 1 and next(iter(w)).endswith(("Foot_R", "Foot_L"))}
    ids = [v for v in skin if v not in own]
    for v, w in zip(ids, rig.skin([shape.co[v] for v in ids])):
        if v in feet:  # the skin at the hoof: rings of the pastern lie above it
            w = shape.w[v] if shape.co[v][2] < 0.088 * rig.scale else w
        shape.w[v] = w
    pattern_uv(shape)
    shape.smooth("mat_mount_body")
    shape.smooth("mat_mount_accents")
    shape.write(obj, arm)
    for name, q in (("ReinBit_R", head.p(338.5, 343.0, 19.5)), ("ReinBit_L", head.p(338.5, 343.0, 19.5) * (-1, 1, 1)), ("ChamfronSocket", head.p(334.0, 283.0))):
        o = next(o for o in bpy.data.objects if o.type == "EMPTY" and o.name.startswith(name))
        m = o.matrix_world.copy()
        m.translation = Vector(q)
        o.matrix_world = m
    return head, rig


def add_head(shape, arm, mount_id):
    """Cut the old head off and join the new one to the neck."""
    spec = HEADS[mount_id]
    head = Head(**spec["head"])
    loop = cut_neck(shape, *spec["cut"])
    head.build([shape.co[i] for i in loop], spec["ear"])
    # weights: the neck's own at the loop, then a quick change to the head
    loop_w = [shape.w[i] for i in loop]
    base, n_neck = len(shape.co), len(loop)
    crest, throat = np.array([0.0, *spec["cut"][0]]), np.array([0.0, *spec["cut"][1]])
    d = (throat - crest) / np.linalg.norm(throat - crest)
    ahead = np.array([0.0, -d[2], d[1]]) * (1 if -d[2] > 0 else -1)
    for i, (q, tag) in enumerate(zip(head.co, head.tag)):
        if tag == "neck":
            w = loop_w[i]
        elif tag == "chin":
            t = float(np.clip((np.linalg.norm(q - head.co[head_corner(head)]) / (PX * head.s) - 4.0) / 9.0, 0.0, 1.0))
            w = {"Jaw": 0.35 + 0.65 * t, "Head": 0.65 - 0.65 * t}
        elif tag in ("ear_R", "ear_L"):
            w = {"Ear_" + tag[-1]: 1.0}
        else:
            t = float(np.clip((q - crest) @ ahead / 0.13, 0.0, 1.0))
            t = t * t * (3 - 2 * t)
            j = min(range(n_neck), key=lambda k: np.linalg.norm(head.co[k] - q))
            w = {k: x * (1 - t) for k, x in loop_w[j].items()}
            w["Head"] = w.get("Head", 0.0) + t
        shape.co.append(q)
        shape.w.append(w)
    first_face = len(shape.faces)
    shape.add(head.faces, shape.index("mat_mount_body"), base)
    for i in range(first_face, len(shape.faces)):  # share the loop's corners with the neck
        shape.faces[i] = tuple(loop[v - base] if v - base < n_neck else v for v in shape.faces[i])
    head.base = base
    relax(shape, loop, head, 0.17)
    return head


def relax(shape, loop, head, reach):
    """Even out the skin around the seam between the old neck and the new head."""
    near = {}
    for i in shape.of("mat_mount_body"):
        f = shape.faces[i]
        for a in f:
            near.setdefault(a, set()).update(b for b in f if b != a)
    seam = np.array([shape.co[v] for v in loop])
    face = {head.base + i for i, t in enumerate(head.tag) if t != "neck"} - {head.base + len(loop) + i for i in range(32)}
    pull = {}
    for v in near:
        d = float(np.linalg.norm(seam - shape.co[v], axis=1).min())
        if v not in face and d < reach:
            pull[v] = 0.6 * (1 - d / reach) ** 0.7
    for _ in range(7):
        new = {v: shape.co[v] + p * (np.mean([shape.co[n] for n in near[v]], axis=0) - shape.co[v]) for v, p in pull.items()}
        for v, q in new.items():
            shape.co[v] = q


def head_corner(head):
    """Vertex at the right corner of the mouth."""
    if not hasattr(head, "corner"):
        q = head.p(MAIN[-1][0][0] + (MAIN[-1][1][0] - MAIN[-1][0][0]) * H9[6], MAIN[-1][0][1] + (MAIN[-1][1][1] - MAIN[-1][0][1]) * H9[6], MAIN[-1][2][6])
        head.corner = min(range(len(head.co)), key=lambda i: np.linalg.norm(head.co[i] - q))
    return head.corner


EYE_AT = (350.0, 291.5)  # sheet pixel of the pupil
EYE_SCALE = {"mount_horse": 1.05, "mount_unicorn": 1.05, "mount_kirin": 1.05}


def place_eyes(shape, arm, mount_id, head):
    """Set the eyes on the new cheeks and move every bone of the head to its new place."""
    skin = shape.of("mat_mount_body")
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
            e = HEADS[mount_id]["ear"]
            q = head.p(*e["base"]) * (sgn, 1, 1)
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
