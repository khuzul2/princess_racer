"""
tailoring.py - Cutting table and dress form for the garment generator.

Clothes are laid on a dress form instead of on the bare body. The form is Princess_Body with the dents
closed that taut cloth spans: between and under the bust, along the spine, at the seat. It keeps the
vertex numbers of the body, so whatever lies on it takes bone weights and body morphs from the same skin.
Every layer is the same form plus its own distance, so layers never cross.

- `Form`   the dress form, measured from Princess_Body once per run
- `Cut`    front and back of a top on the form: neckline, shoulder seams, armholes, hem
- `Tailor` writes cloth, hems, sleeves, cords and ornaments into the garment builder and remembers
           what each point is fixed to. Straps, buckles, bows and gems come from the shoe kit
- `rig()`  gives the finished mesh its weights, body morphs and tuck keys

Coordinates as in the generator: x to the side, +y front, +z up, metres. `s` is the side, +1 or -1 like
the sign of x. Texture: u runs once around the body and v from 0 at the neckline or waist to 1 at the
hem; cloth that must not flutter in the wind uses v - 1, which shows the same part of the couture atlas.
Nothing here reads or changes the skeleton, and nothing runs on import. The recipes are in
tailored_tops.py and tailored_bottoms.py.
"""

import contextlib
import math

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

import body_shapes
import shoe_lasts
import waist_layers

PRIMARY = (0.0, 0.0)
SECONDARY = (1.0, 0.0)
TRIM = (0.0, 1.0)

PLAIN = np.array([0.9945, -0.3915])   # corner of a spot of the atlas without seams, bands and pattern motifs
PLAIN_SIZE = 0.007
FOOT = "tailor_id"                    # vertex layer: number of the point in the table of the Tailor
TIGHT = 0.0032                        # distance of the row that keeps an edge crisp


# =============================================================================
# SMALL MATHS
# =============================================================================

def smooth(a, b, x):
    """0 at a, 1 at b, smooth between them; a may be larger than b."""
    s = np.clip((np.asarray(x, dtype=float) - a) / (b - a), 0.0, 1.0)
    return s * s * (3.0 - 2.0 * s)


def unit(v):
    v = np.asarray(v, dtype=float)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def arc(points):
    """Cumulative length along a polyline."""
    p = np.asarray(points, dtype=float)
    return np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])


def resample(points, n, bias=None):
    """Polyline with n points at equal distances, or at the shares of the length given by `bias`."""
    p = np.asarray(points, dtype=float)
    a = arc(p)
    s = (np.linspace(0.0, 1.0, n) if bias is None else np.asarray(bias, dtype=float)) * a[-1]
    return np.stack([np.interp(s, a, p[:, k]) for k in range(p.shape[1])], axis=1)


def spline(points, n, closed=False):
    """Smooth curve through control points (centripetal Catmull-Rom), n points at equal distances."""
    p = np.asarray(points, dtype=float)
    if closed:
        p = np.vstack([p[-1], p, p[0], p[1]])
    elif len(p) == 2:
        return resample(p, n)
    else:
        p = np.vstack([2.0 * p[0] - p[1], p, 2.0 * p[-1] - p[-2]])
    out = []
    for i in range(1, len(p) - 2):
        p0, p1, p2, p3 = p[i - 1], p[i], p[i + 1], p[i + 2]
        t1 = max(1e-6, np.linalg.norm(p1 - p0) ** 0.5)
        t2 = t1 + max(1e-6, np.linalg.norm(p2 - p1) ** 0.5)
        t3 = t2 + max(1e-6, np.linalg.norm(p3 - p2) ** 0.5)
        t = np.linspace(t1, t2, 24, endpoint=False)[:, None]
        a1 = (t1 - t) / t1 * p0 + t / t1 * p1
        a2 = (t2 - t) / (t2 - t1) * p1 + (t - t1) / (t2 - t1) * p2
        a3 = (t3 - t) / (t3 - t2) * p2 + (t - t2) / (t3 - t2) * p3
        b1 = (t2 - t) / t2 * a1 + t / t2 * a2
        b2 = (t3 - t) / (t3 - t1) * a2 + (t - t1) / (t3 - t1) * a3
        out.append((t2 - t) / (t2 - t1) * b1 + (t - t1) / (t2 - t1) * b2)
    out = np.vstack(out + [p[-2][None]])
    if closed:
        return resample(out, n + 1)[:-1]
    return resample(out, n)


def bends(p, closed):
    """How many pieces each segment of a line needs: 2 beside a corner that would show, else 1."""
    d = unit(np.diff(np.vstack([p, p[:1]]) if closed else p, axis=0))
    turn = np.arccos(np.clip((d * np.roll(d, 1, axis=0)).sum(1), -1.0, 1.0))      # at the start of each segment
    if not closed:
        turn[0] = 0.0
    after = np.roll(turn, -1)
    return np.where(np.maximum(turn, after) > 0.17, 2, 1)


def fair(p, closed, fine, *others):
    """Smooth curve through all points of p with `fine` pieces (one number, or one per segment) between two of them; the others go along."""
    out = []
    m = len(p) if closed else len(p) - 1
    fine = np.broadcast_to(np.asarray(fine, dtype=int), (m,))
    i = np.repeat(np.arange(m), fine)
    t = ((np.arange(len(i)) - np.repeat(np.cumsum(fine) - fine, fine)) / fine[i])[:, None]
    for x in (p,) + others:
        x = np.vstack([x[-1:], x, x[:2]]) if closed else np.vstack([2.0 * x[:1] - x[1:2], x, 2.0 * x[-1:] - x[-2:-1]])
        a, b, c, d = x[i], x[i + 1], x[i + 2], x[i + 3]
        y = 0.5 * (2.0 * b + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t + (3.0 * b - a - 3.0 * c + d) * t ** 3)
        out.append(y if closed else np.vstack([y, x[-2:-1]]))
    return out


def curve(points, x):
    """Monotone cubic curve through (x, y) control points, constant outside of them."""
    pts = sorted(points)
    xk = np.array([p[0] for p in pts], dtype=float)
    yk = np.array([p[1] for p in pts], dtype=float)
    h = np.diff(xk)
    d = np.diff(yk) / h
    m = np.empty_like(yk)
    m[0], m[-1] = d[0], d[-1]
    for i in range(1, len(xk) - 1):
        if d[i - 1] * d[i] <= 0.0:
            m[i] = 0.0
        else:
            w1, w2 = 2.0 * h[i] + h[i - 1], h[i] + 2.0 * h[i - 1]
            m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])
    x = np.clip(np.asarray(x, dtype=float), xk[0], xk[-1])
    i = np.clip(np.searchsorted(xk, x, side="right") - 1, 0, len(h) - 1)
    s = (x - xk[i]) / h[i]
    return (
        (1.0 + 2.0 * s) * (1.0 - s) ** 2 * yk[i] + s * (1.0 - s) ** 2 * h[i] * m[i]
        + s * s * (3.0 - 2.0 * s) * yk[i + 1] + s * s * (s - 1.0) * h[i] * m[i + 1]
    )


def shares(p, tri):
    """Barycentric shares of the points p (n, 3) on the triangles tri (n, 3, 3), clipped to the triangle."""
    a, b, c = tri[:, 0], tri[:, 1], tri[:, 2]
    v0, v1, v2 = b - a, c - a, p - a
    d00, d01, d11 = (v0 * v0).sum(1), (v0 * v1).sum(1), (v1 * v1).sum(1)
    d20, d21 = (v2 * v0).sum(1), (v2 * v1).sum(1)
    den = np.maximum(d00 * d11 - d01 * d01, 1e-18)
    v = (d11 * d20 - d01 * d21) / den
    w = (d00 * d21 - d01 * d20) / den
    k = np.clip(np.stack([1.0 - v - w, v, w], axis=1), 0.0, 1.0)
    return k / k.sum(1, keepdims=True)


def vertex_normals(v, t):
    """Smooth normals, weighted by the area of the triangles."""
    n = np.zeros_like(v)
    f = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    for k in range(3):
        np.add.at(n, t[:, k], f)
    return unit(n)


class Web:
    """Neighbours of the points of a mesh, for smoothing."""

    def __init__(self, n, tris):
        e = np.vstack([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]])
        e = np.unique(np.sort(e, axis=1), axis=0)
        self.a, self.b = np.concatenate([e[:, 0], e[:, 1]]), np.concatenate([e[:, 1], e[:, 0]])
        self.n = n
        self.degree = np.maximum(np.bincount(self.a, minlength=n), 1).astype(float)

    def near(self, marked, rings=1):
        """The marked points and those up to `rings` edges away from them."""
        for _ in range(rings):
            marked = marked | (np.bincount(self.a, weights=marked[self.b].astype(float), minlength=self.n) > 0.0)
        return marked

    def mean(self, x):
        x = np.asarray(x, dtype=float)
        if x.ndim == 1:
            return np.bincount(self.a, weights=x[self.b], minlength=self.n) / self.degree
        return np.stack([np.bincount(self.a, weights=x[self.b, k], minlength=self.n) for k in range(x.shape[1])], 1) \
            / self.degree[:, None]


class Skin:
    """A triangle mesh that answers nearest-point questions with smooth normals."""

    def __init__(self, v, t, n=None, faces=None):
        self.v, self.t = np.asarray(v, dtype=float), np.asarray(t, dtype=int)
        self.n = vertex_normals(self.v, self.t) if n is None else n
        self.faces = np.arange(len(self.t)) if faces is None else np.asarray(faces, dtype=int)
        self.bvh = BVHTree.FromPolygons([Vector(p) for p in self.v], self.t[self.faces].tolist())

    def near(self, p):
        """Nearest points of p (n, 3): position, smooth normal, corner vertices, their shares."""
        p = np.asarray(p, dtype=float).reshape(-1, 3)
        q, f = np.empty_like(p), np.empty(len(p), dtype=int)
        find = self.bvh.find_nearest
        for i, x in enumerate(p):
            loc, _, face, _ = find(Vector(x))
            q[i], f[i] = loc, face
        self.found = self.faces[f]               # the triangles of the last question
        c = self.t[self.found]
        s = shares(q, self.v[c])
        return q, unit(np.einsum("ij,ijk->ik", s, self.n[c])), c, s

    def hit(self, origin, direction, reach=1.0):
        """First point of a ray, or None."""
        loc, _, _, _ = self.bvh.ray_cast(Vector(origin), Vector(direction), reach)
        return None if loc is None else np.array(loc)


# =============================================================================
# THE DRESS FORM
# =============================================================================

class Form:
    """
    Princess_Body with the dents closed that taut cloth spans, welded along its texture seams.
    `torso`, `arm[side]`, `leg[side]` and `whole` are its parts as `Skin`; `w` and `morphs` are the bone
    weights and the body morphs of its points.
    """

    def __init__(self, ref):
        self.ref = ref
        full = np.array(ref.basis_co, dtype=float)
        t = np.array(ref.tris, dtype=int)
        same = np.arange(len(full))
        for reach in (0.0012, 0.0035, 0.0080):   # the points along a texture seam do not quite meet
            same = self._weld(full, same, t, reach)
        first, same = np.unique(same, return_inverse=True)
        t = same.reshape(-1)[t]
        self.t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 2] != t[:, 0])]
        self.body = full[first]
        n = len(self.body)
        self.bone_names = list(ref.bone_names)
        self.bones = {b: i for i, b in enumerate(self.bone_names)}
        self.w = np.zeros((n, len(self.bone_names)))
        for i, k in enumerate(first):
            for b, w in ref.vert_weights[k]:
                self.w[i, self.bones[b]] += w
        self.w /= np.maximum(self.w.sum(1, keepdims=True), 1e-9)
        self.morphs = {k: np.array(d, dtype=float)[first] for k, d in ref.morph_deltas.items()}

        def share(*parts):
            return self.w[:, [i for b, i in self.bones.items() if any(p in b for p in parts)]].sum(1)

        self.arm_share = share("Arm", "Hand", "Thumb", "Index", "Middle", "Ring", "Little")
        self.leg_share = share("Leg", "Foot", "Toes")
        self.head_share = share("Head")
        self.web = Web(n, self.t)
        self.body_n = vertex_normals(self.body, self.t)
        self.v = self._span()
        self.n = vertex_normals(self.v, self.t)

        fa = self.arm_share[self.t].mean(1)
        fx, fz = self.v[self.t][:, :, 0].mean(1), self.v[self.t][:, :, 2].mean(1)
        trunk = self.head_share[self.t].mean(1) < 0.5
        fxa = np.abs(fx)
        self.torso = Skin(self.v, self.t, self.n, np.nonzero((fa < 0.55) & (fz > 0.70) & trunk)[0])
        self.chest = Skin(self.v, self.t, self.n, np.nonzero(
            ((fa < 0.55) | ((fxa < 0.165) & (fz > 1.235))) & (fz > 0.70) & trunk)[0])
        self.arm = {s: Skin(self.v, self.t, self.n, np.nonzero((fa > 0.12) & (fx * s > 0.0))[0]) for s in (-1, 1)}
        self.leg = {s: Skin(self.v, self.t, self.n, np.nonzero((fz < 0.96) & (fa < 0.5) & (fx * s > -0.002))[0]) for s in (-1, 1)}
        self.whole = Skin(self.v, self.t, self.n)
        self.shirt = self._fill()
        self.joint = {}
        for s, side in ((-1, "Left"), (1, "Right")):
            self.joint[s] = {k: np.array(ref.bone_heads[side + b][:], dtype=float) for k, b in (
                ("shoulder", "UpperArm"), ("elbow", "LowerArm"), ("wrist", "Hand"),
                ("hip", "UpperLeg"), ("knee", "LowerLeg"), ("ankle", "Foot"))}

    # -- points on the form --------------------------------------------------

    def front(self, x, z):
        """Point seen from the front at (x, z)."""
        return self._cast(self.chest, (x, 0.6, z), (0.0, -1.0, 0.0))

    def back(self, x, z):
        return self._cast(self.chest, (x, -0.6, z), (0.0, 1.0, 0.0))

    def flank(self, s, y, z):
        """Point seen from the side at (y, z)."""
        return self._cast(self.torso, (s * 0.35, y, z), (-s, 0.0, 0.0))

    def ridge(self, x):
        """Point on the shoulder line, `x` metres from the middle."""
        y = float(np.interp(abs(x), (0.03, 0.05, 0.10, 0.13, 0.15), (-0.028, -0.025, -0.014, -0.006, -0.004)))
        return self._cast(self.whole, (x, y, 1.41), (0.0, 0.0, -1.0))

    def around(self, degrees, z, skin=None):
        """Point at the height z, `degrees` around the body: 0 front, 90 right side, 180 back, -90 left side."""
        a, cy = math.radians(degrees), self.axis_y(z)
        d = np.array([math.sin(a), math.cos(a), 0.0])
        return self._cast(skin or self.torso, np.array([0.0, cy, z]) + 0.45 * d, -d)

    @staticmethod
    def axis_y(z):
        """Middle of the trunk from front to back."""
        return float(np.interp(z, (0.80, 0.90, 1.00, 1.10, 1.22, 1.32, 1.36), (-0.002, -0.004, 0.026, 0.040, 0.026, -0.006, -0.012)))

    def _cast(self, skin, origin, direction):
        p = skin.hit(origin, direction, 1.2)
        if p is None:
            p = skin.near(np.asarray(origin, dtype=float) + 0.5 * np.asarray(direction, dtype=float))[0][0]
        return p

    def lay(self, points, n, skin=None, closed=False, ease=3):
        """Smooth line on the form through a few control points."""
        skin = skin or self.whole
        p = spline(points, max(n * 3, 48), closed)
        for _ in range(ease):
            p = skin.near(p)[0]
            q = p.copy()
            if closed:
                q = 0.5 * p + 0.25 * (np.roll(p, 1, 0) + np.roll(p, -1, 0))
            else:
                q[1:-1] = 0.5 * p[1:-1] + 0.25 * (p[2:] + p[:-2])
            p = q
        if closed:
            return resample(np.vstack([p, p[:1]]), n + 1)[:-1]
        return resample(p, n)

    def limb(self, s, a, kind="arm"):
        """Middle, direction, outer side and front side of an arm or leg, `a` metres from its joint."""
        names = ("shoulder", "elbow", "wrist") if kind == "arm" else ("hip", "knee", "ankle")
        j = [self.joint[s][k] for k in names]
        l1, l2 = np.linalg.norm(j[1] - j[0]), np.linalg.norm(j[2] - j[1])
        d1, d2 = unit(j[1] - j[0]), unit(j[2] - j[1])
        c = j[0] + d1 * a if a < l1 else j[1] + d2 * (a - l1)
        d = unit(d1 + (d2 - d1) * float(smooth(l1 - 0.05, l1 + 0.05, a)))
        front = np.array([0.0, 1.0, 0.0])
        front = unit(front - d * (front @ d))
        side = np.cross(d, front)
        if (side[2] if kind == "arm" else side[0] * s) < 0.0:
            side = -side
        return c, d, side, front

    def limb_length(self, s, kind="arm"):
        names = ("shoulder", "elbow", "wrist") if kind == "arm" else ("hip", "knee", "ankle")
        j = [self.joint[s][k] for k in names]
        return float(np.linalg.norm(j[1] - j[0]) + np.linalg.norm(j[2] - j[1]))

    def arm_ring(self, s, a, n, tilt=0.0):
        """
        Points around the arm from under it over the front to the top, `a` metres from the shoulder.
        n: their number, or their angles.
        """
        c, d, up, front = self.limb(s, a)
        ang = 2.0 * math.pi * np.arange(n) / n if np.isscalar(n) else np.asarray(n, dtype=float)
        out = -np.cos(ang)[:, None] * up + np.sin(ang)[:, None] * front
        c = c - np.cos(ang)[:, None] * d * tilt
        p = np.array([self._cast(self.arm[s], c[i] + 0.13 * out[i], -out[i]) for i in range(len(ang))])
        r = ((p - c) * out).sum(1)
        lost = r < 0.006                     # the ray went through the slit at the wrist
        if lost.any() and not lost.all():
            r[lost] = np.interp(ang[lost], ang[~lost], r[~lost], period=2.0 * math.pi)
            p[lost] = (c + out * r[:, None])[lost]
        return p, out

    def armhole(self, s, tip, under, front=None, back=None, n=200):
        """
        Closed line around the root of the arm, from under it over the front and the shoulder. `under` is
        its height at the side, `tip` its x on the shoulder. front and back: [(x, z)] seen from there,
        from below to the shoulder, all higher than the armpit.
        """
        d = tip - 0.099
        usual = [(0.101 + 0.26 * d, 1.245), (0.095 + 0.87 * d, 1.295)]
        p = [self.flank(s, 0.001, under), self.flank(s, 0.031, under + 0.013)]
        p += [self._cast(self.whole, (s * x, 0.6, z), (0.0, -1.0, 0.0)) for x, z in front or usual]
        p += [self.ridge(s * tip)]
        p += [self._cast(self.whole, (s * x, -0.6, z), (0.0, 1.0, 0.0)) for x, z in (back or usual)[::-1]]
        p += [self.flank(s, -0.029, under + 0.013)]
        p = spline(self.lay(p, 36, closed=True, ease=5), n, closed=True)
        p = np.roll(p, -int(np.linalg.norm(p - self.flank(s, 0.001, under), axis=1).argmin()), axis=0)
        return self.whole.near(p)[0]

    @staticmethod
    def _rim(t):
        """Points on open edges."""
        e = np.sort(np.vstack([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), axis=1)
        e, count = np.unique(e, axis=0, return_counts=True)
        return np.unique(e[count == 1])

    def _weld(self, v, same, t, reach):
        """Join points of open edges with the nearest one across the gap."""
        t = same[t]
        t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 2] != t[:, 0])]
        rim = self._rim(t)
        if reach > 0.002:                        # wide gaps only on the trunk and at the limbs, not at eyes, nails or lips
            rim = rim[(v[rim, 2] < 1.38) & (v[rim, 2] > 0.12) & (np.abs(v[rim, 0]) < 0.475)]
        near = {k: set() for k in rim}
        for x, y in np.vstack([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]):
            if x in near and y in near:
                near[x].add(y)
                near[y].add(x)
        kd = KDTree(len(rim))
        for k in rim:
            kd.insert(Vector(v[k]), int(k))
        kd.balance()
        same = same.copy()
        for k in rim:
            for _, j, _ in kd.find_range(Vector(v[k]), reach):
                if j != k and j not in near[k]:
                    a, b = same[k], same[j]
                    same[same == max(a, b)] = min(a, b)
                    break
        return same

    def _span(self):
        """Pull a taut skin over the body: it rests on what stands out and spans the dents."""
        v0 = self.body
        web = self.web
        # without the small bumps, so that they do not print through thin cloth
        base = v0.copy()
        for _ in range(9):
            base += 0.50 * (web.mean(base) - base)
            base -= 0.53 * (web.mean(base) - base)
        x, y, z = np.abs(v0[:, 0]), v0[:, 1], v0[:, 2]
        reach = np.full(len(v0), 0.0015)
        front = y > 0.02
        reach = np.maximum(reach, 0.050 * front * smooth(0.125, 0.060, x) * smooth(1.02, 1.09, z) * smooth(1.33, 1.27, z))
        reach = np.maximum(reach, 0.010 * front * smooth(0.150, 0.110, x) * smooth(0.86, 0.92, z) * smooth(1.33, 1.27, z))
        reach = np.maximum(reach, 0.012 * (y < 0.03) * smooth(0.150, 0.080, x) * smooth(0.90, 0.95, z) * smooth(1.35, 1.29, z))
        reach = np.maximum(reach, 0.040 * (y < 0.0) * smooth(0.080, 0.045, x) * smooth(0.785, 0.815, z) * smooth(1.02, 0.96, z))
        reach = np.maximum(reach, 0.008 * smooth(0.60, 0.75, z) * smooth(1.00, 0.90, z) * (self.arm_share < 0.3))
        reach = np.maximum(reach, 0.010 * (y > -0.02) * smooth(0.060, 0.035, x) * smooth(1.28, 1.31, z) * smooth(1.365, 1.345, z))
        reach *= smooth(0.45, 0.10, self.arm_share)
        reach = np.maximum(reach, 0.0030 * smooth(0.2, 0.6, self.arm_share) * (np.abs(v0[:, 0]) < 0.46))
        self.reach = reach
        live = np.nonzero(reach > 0.0004)[0]
        skin = Skin(base, self.t)
        v = base.copy()
        for _ in range(140):
            pull = web.mean(v) - v
            out = vertex_normals(v, self.t)
            along = (pull * out).sum(1, keepdims=True) * out
            v[live] += (0.85 * along + 0.22 * (pull - along))[live]
            q, n, _, _ = skin.near(v[live])
            s = ((v[live] - q) * n).sum(1)
            want = np.clip(s, 0.0, reach[live])
            v[live] += n * (want - s)[:, None]
        # a low, wide dome over every small bump that still stands out
        kd = KDTree(len(v))
        for k, c in enumerate(v):
            kd.insert(Vector(c), k)
        kd.balance()
        ours = np.nonzero((z > 0.10) & (self.head_share < 0.5) & (x < 0.46) & (reach > 0.0004))[0]
        for _ in range(4):
            q, n, _, _ = Skin(v, self.t).near(v0[ours])
            out = ((v0[ours] - q) * n).sum(1)
            if out.max() < 0.0006:
                break
            rise = np.zeros(len(v))
            for k in np.argsort(-out):
                if out[k] < 0.0004:
                    break
                for _, j, d in kd.find_range(Vector(q[k]), 0.034):
                    rise[j] = max(rise[j], out[k] * float(smooth(0.034, 0.012, d)))
            for _ in range(2):
                rise = np.maximum(rise, web.mean(rise))
            v = v + vertex_normals(v, self.t) * (rise * (reach > 0.0004))[:, None]
        return v


    def _fill(self):
        """The form for clothes with sleeves: cloth spans the folds in front of, behind and under the armpit."""
        x, z = np.abs(self.v[:, 0]), self.v[:, 2]
        reach = 0.034 * smooth(0.066, 0.088, x) * smooth(0.235, 0.180, x) * smooth(1.160, 1.190, z) * smooth(1.325, 1.285, z)
        live = np.nonzero(reach > 0.0003)[0]
        v = self.v.copy()
        for _ in range(170):
            pull = (self.web.mean(v) - v)[live]
            out = vertex_normals(v, self.t)[live]
            along = (pull * out).sum(1, keepdims=True) * out
            p = v[live] + 0.9 * along + 0.25 * (pull - along)
            q, n, _, _ = self.whole.near(p)
            s = ((p - q) * n).sum(1)
            v[live] = p + n * (np.clip(s, 0.0, reach[live]) - s)[:, None]
        return Skin(v, self.t)


# =============================================================================
# CUTTING
# =============================================================================

def coons(bottom, top, left, right):
    """Points[row][col] between four border lines; left and right run from the bottom to the top."""
    nr, nc = len(left) - 1, len(bottom) - 1
    t, s = np.linspace(0.0, 1.0, nr + 1)[:, None, None], np.linspace(0.0, 1.0, nc + 1)[None, :, None]
    p = (1.0 - t) * bottom[None] + t * top[None] + (1.0 - s) * left[:, None] + s * right[:, None]
    p -= (1.0 - t) * ((1.0 - s) * bottom[0] + s * bottom[-1]) + t * ((1.0 - s) * top[0] + s * top[-1])
    p[0], p[-1], p[:, 0], p[:, -1] = bottom, top, left, right
    return p


def _join(parts):
    """One list of points for grids that share their borders: points, index grids, triangles."""
    flat = np.concatenate([p.reshape(-1, 3) for p in parts])
    _, first, same = np.unique(np.round(flat * 1e5).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    same, ids, tris, k = same.reshape(-1), [], [], 0
    for p in parts:
        g = same[k:k + p.shape[0] * p.shape[1]].reshape(p.shape[:2])
        k += p.shape[0] * p.shape[1]
        ids.append(g)
        a, b, c, d = g[:-1, :-1].ravel(), g[1:, :-1].ravel(), g[1:, 1:].ravel(), g[:-1, 1:].ravel()
        tris += [np.stack([a, b, c], 1), np.stack([a, c, d], 1)]
    return flat[first], ids, np.vstack(tris)


class Lattice(Web):
    """Neighbours along the threads of joined grids."""

    def __init__(self, n, ids):
        e = []
        for g in ids:
            e += [np.stack([g[:-1].ravel(), g[1:].ravel()], 1), np.stack([g[:, :-1].ravel(), g[:, 1:].ravel()], 1)]
        e = np.unique(np.sort(np.vstack(e), axis=1), axis=0)
        e = e[e[:, 0] != e[:, 1]]
        self.a, self.b, self.n = np.concatenate([e[:, 0], e[:, 1]]), np.concatenate([e[:, 1], e[:, 0]]), n
        self.degree = np.maximum(np.bincount(self.a, minlength=n), 1).astype(float)


def settle(parts, held, skin, rounds=40, pull=0.6):
    """
    Spread grids evenly over the form. Their borders in `held` stay where they are.
    Returns the points and their normals, as grids.
    """
    p, ids, _ = _join(parts)
    fixed = np.zeros(len(p), dtype=bool)
    for g, h in zip(ids, held):
        fixed[g[h]] = True
    net = Lattice(len(p), ids)
    free = np.nonzero(~fixed)[0]
    for _ in range(rounds):
        p[free] += pull * (net.mean(p) - p)[free]
        p[free] = skin.near(p[free])[0]
    n = skin.near(p)[1]
    for _ in range(3):
        n = unit(0.5 * n + 0.5 * net.mean(n))
    return [p[g] for g in ids], [n[g] for g in ids]


def cover(parts, normals, skin, gap, rounds=6):
    """
    How far the points of joined grids must rise so that the flat faces between them, too, keep `gap`
    (one value per point, as grids) from the form.
    """
    p, ids, _ = _join(parts)
    n, least, up = np.zeros_like(p), np.zeros(len(p)), np.zeros(len(p))
    for g, a, b in zip(ids, normals, gap):
        n[g], least[g] = a, b
    quads = np.vstack([np.stack([g[:-1, :-1], g[1:, :-1], g[1:, 1:], g[:-1, 1:]], -1).reshape(-1, 4) for g in ids])
    f = np.linspace(0.0, 1.0, 5)
    w = np.array([((1 - a) * (1 - b), a * (1 - b), a * b, (1 - a) * b) for a in f for b in f if 0 < a < 1 or 0 < b < 1])
    share = w / (w ** 2).sum(1, keepdims=True)
    for _ in range(rounds):
        at = np.einsum("kj,qjx->qkx", w, (p + n * up[:, None])[quads])
        q, m, _, _ = skin.near(at)
        away = at.reshape(-1, 3) - q
        short = least[quads] @ w.T - (away * m).sum(1).reshape(at.shape[:2])
        face = np.repeat(unit(n[quads].sum(1)), len(w), axis=0)
        meant = (np.linalg.norm(away, axis=1) < 0.02) & ((face * m).sum(1) > 0.7)      # not across a crease
        short = np.where(meant.reshape(short.shape), np.clip(short, 0.0, 0.004), 0.0)
        need = (short[:, :, None] * share[None]).max(1)
        add = np.zeros(len(p))
        np.maximum.at(add, quads.ravel(), need.ravel())
        up = np.minimum(up + 0.8 * add, 0.005)
        quads = quads[add[quads].max(1) > 5e-5]
        if not len(quads):
            break
    net = Lattice(len(p), ids)
    for _ in range(2):
        up = np.maximum(up, net.mean(up))
    return [up[g] for g in ids]


def tighten(grid, axis, at_end, others=()):
    """Insert a row (axis 0) or column (axis 1) TIGHT metres from a border, in the points and in `others` alike."""
    g = np.moveaxis(grid[0] if isinstance(grid, tuple) else grid, axis, 0)
    edge, near = (g[-1], g[-2]) if at_end else (g[0], g[1])
    f = np.clip(TIGHT / np.maximum(np.linalg.norm(near - edge, axis=-1, keepdims=True), 1e-6), 0.0, 0.5)
    out = []
    for x in (g,) + tuple(np.moveaxis(o, axis, 0) for o in others):
        a, b = (x[-1], x[-2]) if at_end else (x[0], x[1])
        new = (a + (b - a) * f)[None]
        out.append(np.moveaxis(np.concatenate([x[:-1], new, x[-1:]] if at_end else [x[:1], new, x[1:]]), 0, axis))
    return out


class Cut:
    """
    Front and back of a top on the form, as four grids [row from the hem][column from the middle]:
    "fr", "fl", "br", "bl" (front/back, right/left). `q` are points on the form, `n` its normals.

    hem      [(degrees from the front, z)] around one side to the back
    neck_f   [(x, z)] neckline seen from the front, from the middle to the shoulder seam
    neck_b   [(x, z)] the same at the back
    tip      x where the shoulder seam ends
    under    z of the armhole at the side seam
    arm_f/b  [(x, z)] armhole seen from the front and from the back, from the armpit up; None: the usual one
    open_f   [(x, z)] front edge of an open coat from the hem up; None: closed in the middle
    sleeves  distances of the sleeve's rings from the shoulder joint; None: no sleeves. The sleeves are the
             grids "sr" and "sl" [ring][point around the arm], one piece with the bodice
    """

    where = None                             # part of the form its points follow; None: the usual one

    def __init__(self, form, hem, neck_f, neck_b, tip, under, arm_f=None, arm_b=None, open_f=None, nc=12, nr=23,
                 sleeves=None, cap=3, tilt=0.0, vee=False):
        self.form, self.open = form, open_f is not None
        self.skin = form.chest if sleeves is None else form.shirt
        half = {}
        for s in (1, -1):
            hang = lambda d: form.around(s * d, float(curve(hem, d)))
            d0 = 0.0
            if self.open:
                x0, z0 = open_f[0]
                p = form.front(s * x0, z0)
                d0 = math.degrees(math.atan2(abs(p[0]), p[1] - form.axis_y(z0)))
            hem_f = np.array([hang(d) for d in np.linspace(d0, 90.0, 36)])
            hem_b = np.array([hang(d) for d in np.linspace(180.0, 90.0, 36)])
            line = [form.front(s * x, z) for x, z in neck_f[:-1]] + [form.ridge(s * neck_f[-1][0])] \
                + [form.back(s * x, z) for x, z in neck_b[:-1]][::-1]
            flip = np.array([-1.0, 1.0, 1.0])
            before = [] if vee or self.open else [line[1] * flip]
            loop = form.lay(before + line + [line[-2] * flip], 240)
            find = lambda c, x: int(np.linalg.norm(c - x, axis=1).argmin())
            i0, i1, i2 = 0 if not before else find(loop, line[0]), find(loop, line[len(neck_f) - 1]), find(loop, line[-1])
            line_f, line_b = loop[i0:i1 + 1].copy(), loop[i1:i2 + 1][::-1].copy()
            if not self.open:
                line_f[0][0] = 0.0
            line_b[0][0] = 0.0
            hps = loop[i1]
            loop = form.armhole(s, tip, under, arm_f, arm_b)
            it = int(np.linalg.norm(loop - form.ridge(s * tip), axis=1).argmin())
            hole_f, hole_b = loop[:it + 1], np.vstack([loop[it:], loop[:1]])[::-1]
            pit, tip_p = loop[0], loop[it]
            x0 = neck_f[-1][0]
            ridge = form.lay([hps] + [form.ridge(s * (x0 + (tip - x0) * f)) for f in (0.33, 0.66)] + [tip_p], 40)
            ridge[0], ridge[-1] = hps, tip_p
            y0, z0 = hem_f[-1][1], hem_f[-1][2]
            seam = np.array([form.flank(s, y0 + (pit[1] - y0) * f, z0 + (pit[2] - z0) * f) for f in np.linspace(0.0, 1.0, 40)])
            seam[0], seam[-1] = hem_f[-1], pit
            if self.open:
                mid_f = form.lay([hem_f[0]] + [form.front(s * x, z) for x, z in open_f[1:-1]] + [line_f[0]], 60)
                mid_f[0], mid_f[-1] = hem_f[0], line_f[0]
            else:
                mid_f = np.array([form.front(0.0, z) for z in np.linspace(hem_f[0][2], line_f[0][2], 60)])
                mid_f[0], mid_f[-1] = hem_f[0], line_f[0]
            mid_b = np.array([form.back(0.0, z) for z in np.linspace(hem_b[0][2], line_b[0][2], 60)])
            mid_b[0], mid_b[-1] = hem_b[0], line_b[0]
            half[s] = dict(hem_f=hem_f, hem_b=hem_b, neck_f=line_f, neck_b=line_b, ridge=ridge, seam=seam,
                           hole_f=hole_f, hole_b=hole_b, mid_f=mid_f, mid_b=mid_b)
        size = lambda k: np.mean([arc(half[s][k])[-1] for s in half])
        hole = 0.5 * (size("hole_f") + size("hole_b"))
        neck = 0.5 * (size("neck_f") + size("neck_b"))
        self.ra = ra = int(np.clip(round(nr * size("seam") / (size("seam") + hole)), 3, nr - 4))
        self.cs = cs = int(np.clip(round(nc * neck / (neck + size("ridge"))), 2, nc - 2))
        parts, held = [], []
        self.names = ("fr", "fl", "br", "bl")
        for name in self.names:
            h, k = half[1 if name[1] == "r" else -1], name[0]
            right = np.vstack([resample(h["seam"], ra + 1), resample(h["hole_" + k], nr - ra + 1)[1:]])
            top = np.vstack([resample(h["neck_" + k], cs + 1), resample(h["ridge"], nc - cs + 1)[1:]])
            parts.append(coons(resample(h["hem_" + k], nc + 1), top, resample(h["mid_" + k], nr + 1), right))
            keep = np.zeros((nr + 1, nc + 1), dtype=bool)
            keep[0], keep[-1, :cs + 1] = True, True
            if sleeves is None:
                keep[ra:, -1] = True
            if k == "f" and (self.open or neck_f[1][1] - neck_f[0][1] > 0.5 * neck_f[1][0]):
                keep[:, 0] = True                # also below the point of a V: the spread cloth would run over it
            held.append(keep)
        for i, j in ((0, 1), (2, 3)):            # both halves meet in the middle
            if not (self.open and i == 0):
                parts[j][:, 0] = parts[i][:, 0]
        self.nr, self.nc, self.cap, self.arms = nr, nc, cap, ()
        if sleeves is not None:
            self.arms = ("sr", "sl")
            for s, f, b in ((1, 0, 2), (-1, 1, 3)):
                hole = np.vstack([parts[f][ra:, -1], parts[b][ra + 1:-1, -1][::-1]])
                rings, m = self._rings(s, hole, sleeves, tilt), len(hole)
                rows = [hole + (rings[0] - hole) * (k / (cap + 1.0)) for k in range(cap + 1)] + rings
                parts.append(np.array([np.vstack([r, r[:1]]) for r in rows]))
                keep = np.zeros((len(rows), m + 1), dtype=bool)
                keep[cap + 1:] = True
                held.append(keep)
        q, n = settle(parts, held, self.skin)
        names = self.names + self.arms
        self.q, self.n = (dict(zip(names, x)) for x in (q, n))
        self._keep_inside()
        self._crisp()

    def _keep_inside(self, least=0.001):
        """The spread weave can run across a sharply bent edge, and trim would fold over there: such points go back inside."""
        for k in self.names:
            q = self.q[k]
            lines = [(q[-1, :self.cs + 1], [q[-j, 1:self.cs] for j in (2, 3, 4)])]
            if not self.arms:
                lines.append((q[self.ra:, -1], [q[self.ra + 1:-1, -j] for j in (2, 3, 4)]))
            for edge, threads in lines:
                e = resample(edge, 160)
                out = unit(np.cross(self.skin.near(e)[1], np.gradient(e, axis=0)))
                for j, p in enumerate(threads):
                    i = np.linalg.norm(p[:, None] - e[None], axis=2).argmin(1)
                    deep = ((e[i] - p) * out[i]).sum(1)
                    side = np.sign(np.median(deep))
                    over = np.nonzero(deep * side < 0.0003)[0]
                    if len(over):
                        p[over] = self.skin.near(p[over] - out[i[over]] * (side * (least * (j + 1) - deep[over] * side))[:, None])[0]

    def _rings(self, s, hole, lengths, tilt):
        """Rings around the arm whose points continue those of the armhole without a twist."""
        form, m = self.form, len(hole)
        c, d, up, front = form.limb(s, 0.05)
        r = hole - c
        r = r - (r @ d)[:, None] * d
        ang = np.unwrap(np.arctan2(r @ front, -(r @ up)))
        ang = ang - 2.0 * math.pi * round(ang[0] / (2.0 * math.pi))
        even = 2.0 * math.pi * np.arange(m) / m
        for _ in range(8):
            ang[1:] = np.maximum(ang[1:], ang[:-1] + 1.0 / m)
        out = []
        for i, a in enumerate(lengths):
            f = 0.35 + 0.65 * min(1.0, (a - lengths[0]) / 0.08)
            out.append(form.arm_ring(s, a, ang * (1.0 - f) + even * f, tilt)[0])
        return out

    def _crisp(self):
        """A second row close to every open edge, so that the hem looks turned and not melted."""
        sewn = bool(self.arms)
        for k in self.names:
            q, n = self.q[k], self.n[k]
            q, n = tighten(q, 0, False, (n,))
            q, n = tighten(q, 0, True, (n,))
            if not sewn:
                q, n = tighten(q, 1, True, (n,))
            if self.open and k[0] == "f":
                q, n = tighten(q, 1, False, (n,))
            self.q[k], self.n[k] = q, unit(n)
        for k in self.arms:                         # the sleeve starts at the points of the bodice
            f, b = "f" + k[1], "b" + k[1]
            top = [np.vstack([x[f][self.ra + 1:, -1], x[b][self.ra + 1:-1, -1][::-1]]) for x in (self.q, self.n)]
            share, new = arc(self.q[k][0]), arc(top[0])
            for x, line in zip((self.q, self.n), top):
                if len(share) != len(new):          # the crisp row at the shoulder seam added points
                    x[k] = np.stack([np.stack([np.interp(new / new[-1], share / share[-1], row[:, j]) for j in range(3)], 1) for row in x[k]])
                x[k][0] = line
            self.n[k] = unit(self.n[k])
        names = self.names + self.arms
        self.off = {k: np.zeros(self.q[k].shape[:2]) for k in names}
        self.move = {k: np.zeros_like(self.q[k]) for k in names}
        self.ra += 1
        self.cr, self.cc = self.nr + 2, self.nc + (0 if sewn else 1)      # last row, last column
        self.first = {k: (1 if self.open and k[0] == "f" else 0) for k in self.names}

    def ease(self, fn, sag=0.0014):
        """
        Distance to the form: a number, or a function of the points on the form (n, 3) -> (n,). The flat
        faces of the cloth may come `sag` closer.
        """
        names = self.names + self.arms
        for k in names:
            d = fn(self.q[k].reshape(-1, 3)) if callable(fn) else fn
            self.off[k] = (np.zeros(self.off[k].size) + d).reshape(self.off[k].shape)
        pts = [self.q[k] + self.n[k] * self.off[k][..., None] for k in names]
        up = cover(pts, [self.n[k] for k in names], self.skin, [self.off[k] - sag for k in names])
        for k, x in zip(names, up):
            self.off[k] = self.off[k] + x
        return self

    def taut(self, most=0.008, rounds=14, edges=0.35):
        """
        Stiff cloth: it spans hollows such as the crease under the bust instead of following them, up to
        `most` metres farther out than ease() put it. edges: the share of that for open edges.
        """
        names = self.names + self.arms
        q, ids, _ = _join([self.q[k] for k in names])
        n, low, room = np.zeros_like(q), np.zeros(len(q)), np.full(len(q), most)
        for k, g in zip(names, ids):
            n[g], low[g] = self.n[k], self.off[k]
        net = Lattice(len(q), ids)
        open_edge = net.degree < 4
        near = open_edge | (net.mean(open_edge.astype(float)[:, None])[:, 0] > 0.0)
        room[near] = most * edges
        off = low.copy()
        for _ in range(rounds):
            p = q + n * off[:, None]
            off = np.clip(((net.mean(p) - q) * n).sum(1), low, low + room)
        for k, g in zip(names, ids):
            self.off[k] = off[g]
        return self

    def over(self, rest, gap=0.0022):
        """Raise the cloth until it lies `gap` over other cloth."""
        for k in self.names + self.arms:
            p, n = self.points(k).reshape(-1, 3), self.n[k].reshape(-1, 3)
            q, m, _, _ = rest.skin.near(p)
            short = gap + rest.off - ((p - q) * m).sum(1)
            up = np.clip(short, 0.0, 0.02) / np.maximum((n * m).sum(1), 0.5)
            self.off[k] = self.off[k] + up.reshape(self.off[k].shape)
        return self

    def points(self, k):
        return self.q[k] + self.n[k] * self.off[k][..., None] + self.move[k]

    def edge(self, which):
        """
        An open edge as (points, inner neighbours, normals, points on the form, texture-u, closed).
        which: "neck", "hem", "hole+", "hole-", "front"
        """
        row, out = [], []
        cs = {k: self.cs + self.first[k] for k in self.names}

        def take(k, r, c, ri, ci):
            row.append([(k, a, b, i, j) for a, b, i, j in np.broadcast(np.atleast_1d(r), np.atleast_1d(c), np.atleast_1d(ri), np.atleast_1d(ci))])
        if which == "neck":
            take("fr", self.cr, np.arange(0, cs["fr"] + 1), self.cr - 1, np.arange(0, cs["fr"] + 1))
            take("br", self.cr, np.arange(cs["br"], -1, -1), self.cr - 1, np.arange(cs["br"], -1, -1))
            take("bl", self.cr, np.arange(0, cs["bl"] + 1), self.cr - 1, np.arange(0, cs["bl"] + 1))
            take("fl", self.cr, np.arange(cs["fl"], -1, -1), self.cr - 1, np.arange(cs["fl"], -1, -1))
        elif which == "hem":
            for k, rev in (("fr", False), ("br", True), ("bl", False), ("fl", True)):
                c = np.arange(0, self.cc + self.first[k] + 1)
                c = c[::-1] if rev else c
                take(k, 0, c, 1, c)
        elif which == "front":
            r = np.arange(0, self.cr + 1)
            take("fr", r, 0, r, 1)
        elif which == "front-":
            r = np.arange(0, self.cr + 1)
            take("fl", r, 0, r, 1)
        else:
            k = "r" if which == "hole+" else "l"
            r = np.arange(self.ra, self.cr + 1)
            c = {g: self.cc + self.first[g] for g in self.names}
            take("f" + k, r, c["f" + k], r, c["f" + k] - 1)
            take("b" + k, r[::-1], c["b" + k], r[::-1], c["b" + k] - 1)
        for part in row:
            for item in part:
                if not out or np.abs(self.points(item[0])[item[1], item[2]] - self.points(out[-1][0])[out[-1][1], out[-1][2]]).max() > 1e-7:
                    out.append(item)
        closed = not which.startswith("front") and not (self.open and which in ("neck", "hem"))
        if closed:
            out = out[:-1]
        pts = {k: self.points(k) for k in self.names}
        p = np.array([pts[k][a, b] for k, a, b, _, _ in out])
        inner = np.array([pts[k][i, j] for k, _, _, i, j in out])
        n = np.array([self.n[k][a, b] for k, a, b, _, _ in out])
        q = np.array([self.q[k][a, b] for k, a, b, _, _ in out])
        return Edge(p, inner, unit(n), q, closed)


class Tube(Cut):
    """
    Closed cloth around the trunk as one grid "all" [row from the hem][column]: corsets, bandeaus, waistbands.
    low, high: height of the lower and the upper line as functions of the degrees (0 front, 90 right side).
    The columns start and end at the back. Edges: "top" and "hem".
    """

    def __init__(self, form, low, high, nc=48, nr=12, skin=None, rounds=30, columns=None):
        self.form, self.open, self.arms, self.names = form, False, (), ("all",)
        self.skin = skin or form.torso
        self.deg = np.linspace(-180.0, 180.0, nc + 1) if columns is None else np.asarray(columns, dtype=float)
        q = np.empty((nr + 1, len(self.deg), 3))
        for c, d in enumerate(self.deg[:-1]):
            line = np.array([form.around(d, z, self.skin) for z in np.linspace(low(d), high(d), 3 * nr + 1)])
            q[:, c] = resample(line, nr + 1)
            q[0, c], q[-1, c] = line[0], line[-1]
        q[:, -1] = q[:, 0]
        keep = np.zeros(q.shape[:2], dtype=bool)
        keep[[0, -1]] = True
        (q,), (n,) = settle([q], [keep], self.skin, rounds)
        self.nr = nr
        self._store(q, n)

    def _store(self, q, n, rows=True, cols=False):
        if rows:
            q, n = tighten(q, 0, False, (n,))
            q, n = tighten(q, 0, True, (n,))
        if cols:
            q, n = tighten(q, 1, False, (n,))
            q, n = tighten(q, 1, True, (n,))
        self.q, self.n = {"all": q}, {"all": unit(n)}
        self.off, self.move = {"all": np.zeros(q.shape[:2])}, {"all": np.zeros_like(q)}
        self.u = {"all": 0.5 + np.broadcast_to(self.deg, q.shape[:2]) / 360.0} if not cols else None

    def edge(self, which):
        p, n, q = self.points("all"), self.n["all"], self.q["all"]
        if which in ("left", "right"):
            i, j = (0, 1) if which == "left" else (-1, -2)
            return Edge(p[:, i], p[:, j], n[:, i], q[:, i], False)
        i, j = (0, 1) if which == "hem" else (-1, -2)
        closed = bool(np.abs(p[i, 0] - p[i, -1]).max() < 1e-7)
        end = -1 if closed else None
        return Edge(p[i, :end], p[j, :end], n[i, :end], q[i, :end], closed)


class Panel(Tube):
    """
    Open piece of cloth between four border lines (points on the form): bottom and top run the same way,
    left and right from the bottom to the top. Edges: "hem", "top", "left", "right".
    """

    def __init__(self, form, bottom, top, left, right, nc=8, nr=8, skin=None, rounds=30, crisp=(True, True)):
        self.form, self.open, self.arms, self.names = form, False, (), ("all",)
        self.skin = skin or form.torso
        q = coons(resample(bottom, nc + 1), resample(top, nc + 1), resample(left, nr + 1), resample(right, nr + 1))
        keep = np.zeros(q.shape[:2], dtype=bool)
        keep[[0, -1]] = keep[:, [0, -1]] = True
        (q,), (n,) = settle([q], [keep], self.skin, rounds)
        self.nr = nr
        self._store(q, n, *crisp)


class Edge:
    """An edge of cloth: points, their inner neighbours, normals, points on the form."""

    def __init__(self, p, inner, n, q, closed):
        self.p, self.inner, self.n, self.q, self.closed = p, inner, n, q, closed

    @property
    def way(self):
        """Direction out of the cloth."""
        d = unit(self.p - self.inner)
        return unit(d - self.n * (d * self.n).sum(1, keepdims=True))

    def ring(self, x):
        """Values along the edge with the first one repeated at the end of a closed edge."""
        return np.concatenate([x, x[:1]]) if self.closed else x


# =============================================================================
# SEWING
# =============================================================================

class Rest:
    """Something to lay straps and plates on: a skin plus a distance."""

    def __init__(self, skin, off=0.0):
        self.skin, self.off = skin, off

    def project(self, q):
        p, n, _, _ = self.skin.near(q)
        return p[0] + n[0] * self.off, n[0]


TRIM_ON_CLOTH, CLOTH, LINING = range(3)     # sorts of points: bands, cords and ornaments; cloth; its turned-in edges


class Tailor(shoe_lasts.Kit):
    """Writes the parts of one garment into the garment builder's mesh."""

    def __init__(self, gb, form, off):
        self.gb, self.bm, self.form, self.off = gb, gb.bm, form, off
        self.side, self.plain, self.uv = 1, None, 1.0
        self.base = Rest(form.whole, off)     # what straps, cords and buckles lie on
        self._hold = None
        self.layer = self.bm.verts.layers.int.new(FOOT)
        self.foot, self.rigid, self.part, self.free, self.sort = [], [], [], [], []
        self.loose = False                    # new points hang over the next layer: no tuck
        self.where = "whole"                  # part of the form that new points follow
        self.known, self.laid = {}, []
        self.waists, self.sunk = [], []       # waistbands: first and last point of each; edges of the cloth below. See waist_layers.py
        self.plates, self.rows = -1, ()       # sublayer of metal plates that hang from a waistband; heights of rows put into older panels
        self.sublayer = 0                     # 6: lies over the panels of an older recipe and is not compared with them
        gb.tailor = self

    # -- mesh ----------------------------------------------------------------

    def _vert(self, p, foot=None):
        v = self.bm.verts.new((float(p[0]), float(p[1]), float(p[2])))
        self.foot.append(np.array(self._hold if self._hold is not None else (p if foot is None else foot), dtype=float))
        self.rigid.append(self._hold is not None)
        self.part.append(self.where)
        self.free.append(self.loose)
        self.sort.append(TRIM_ON_CLOTH)
        v[self.layer] = len(self.foot)
        v[self.gb.slayer] = self.sublayer
        return v

    def _face(self, verts, uvs, mat, pal):
        if len(set(verts)) < 3:
            return
        try:
            f = self.bm.faces.new(verts)
        except ValueError:                    # the same face twice
            return
        f.material_index = self.gb.mat_idx(mat)
        f.smooth = True
        for loop, uv in zip(f.loops, uvs):
            loop[self.gb.uv0].uv = (float(uv[0]), float(uv[1]))
            loop[self.gb.uv1].uv = pal

    def grid(self, p, pal=PRIMARY, mat="mat_cloth", closed=False, uv=None, **more):
        """Like the grid of the shoe kit. Without `uv` the part takes the plain spot of the atlas."""
        p = np.asarray(p, dtype=float)
        if uv is None:
            uv = shoe_lasts.sheet_uv(p, closed, 1.0)
            low = uv.reshape(-1, 2).min(0)
            uv = PLAIN + (uv - low) * (PLAIN_SIZE / max(np.ptp(uv[..., 0]), np.ptp(uv[..., 1]), 0.05))
        return super().grid(p, pal=pal, mat=mat, closed=closed, uv=uv, **more)

    def cloth(self, p, uv, out, pal=PRIMARY, mat="mat_cloth", foot=None, own=False, keep=True):
        """
        Cloth over the points p[row][col]. `out` points away from the body and decides which side is the
        outside. Points that lie on points of earlier cloth are sewn to them, unless `own`.
        pal and mat may be functions (row, col); mat None leaves a hole.
        """
        p, uv, out = (np.asarray(x, dtype=float) for x in (p, uv, out))
        rows, cols = p.shape[:2]
        ids = np.empty((rows, cols), dtype=object)
        for r in range(rows):
            for c in range(cols):
                key = tuple(np.round(p[r, c] * 1e5).astype(int))
                v = None if own else self.known.get(key)
                if v is None:
                    v = self._vert(p[r, c], None if foot is None else foot[r][c])
                    self.sort[-1] = CLOTH if keep else LINING
                    if own and c == cols - 1 and np.abs(p[r, c] - p[r, 0]).max() < 1e-7:
                        self.bm.verts.remove(v)
                        v = ids[r, 0]
                    elif not own:
                        self.known[key] = v
                ids[r, c] = v
        a, b = p[1:, 1:] - p[:-1, :-1], p[:-1, 1:] - p[1:, :-1]
        turn = (np.cross(a, b) * (out[:-1, :-1] + out[1:, 1:])).sum() < 0.0
        for r in range(rows - 1):
            for c in range(cols - 1):
                m = mat(r, c) if callable(mat) else mat
                if m is None:
                    continue
                at = [(r, c), (r + 1, c), (r + 1, c + 1), (r, c + 1)]
                if turn:
                    at = at[::-1]
                at = [x for i, x in enumerate(at) if ids[x] is not ids[at[i - 1]]]
                self._face([ids[x] for x in at], [uv[x] for x in at], m, pal(r, c) if callable(pal) else pal)
        if keep:
            self.laid.append(p)
        return ids

    def lie_on_cloth(self):
        """From now on straps and ornaments lie on the cloth sewn so far."""
        p, _, t = _join(self.laid)
        t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 2] != t[:, 0])]
        n = self.form.whole.near(p[t].mean(1))[1]    # the grids do not all run the same way round
        inside = (np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]]) * n).sum(1) < 0.0
        t[inside] = t[inside][:, ::-1]
        self.base = self.last = Rest(Skin(p, t), 0.0)
        return self

    @contextlib.contextmanager
    def on(self, part):
        """What is sewn in this block moves with this part of the form: "whole", "chest", "shirt", "arm+", "leg-" ..."""
        before, self.where = self.where, part
        yield self
        self.where = before

    @contextlib.contextmanager
    def hanging(self):
        """
        What is sewn in this block hangs over a corset instead of being tucked under it: Tuck_Torso_Waist lays
        it flat, for a vest or a coat, and the other tucks leave it alone.
        """
        self.loose = True
        yield self
        self.loose = False

    # -- cloth pieces --------------------------------------------------------

    def top(self, cut, pal=PRIMARY, mat="mat_cloth", neck_band=None, hem_band=None, loose=0.0):
        """
        Sew a Cut together. neck_band and hem_band: height of the embroidered bands of the atlas in
        metres, None for plain cloth. pal and mat may be functions (part, row from the hem, column).
        loose: how far up from the hem the cloth may flutter, as a share of its length.
        """
        neck, hem = cut.edge("neck").q, cut.edge("hem").q
        self.where = cut.where or ("shirt" if cut.arms else "chest")
        for k in cut.names:
            q = cut.q[k]
            flat = q.reshape(-1, 3)
            dn, dh = (np.sqrt(((flat[:, None] - line[None]) ** 2).sum(2)).min(1) for line in (neck, hem))
            v = self.v_of(dn, dh, neck_band, hem_band).reshape(q.shape[:2])
            if not loose:
                v = v - 1.0
            u = self.u_around(q, 1 if k[1] == "r" else -1) if getattr(cut, "u", None) is None else cut.u[k]
            fp = (lambda r, c, k=k: pal(k, r, c)) if callable(pal) else pal
            fm = (lambda r, c, k=k: mat(k, r, c)) if callable(mat) else mat
            self.cloth(cut.points(k), np.stack([u, v], axis=-1), cut.n[k], fp, fm, foot=q)
        self.neck_line, self.hem_line, self.bands = neck, hem, (neck_band, hem_band)
        return cut

    def band(self, edge, width, pal=SECONDARY, mat="mat_cloth", lift=0.0010, steps=None, flower=None, fine=None, v=None):
        """
        Binding sewn on along an edge, `width` wide, with a clean fold at its inner border. flower: length
        of one motif of the embroidered band of the atlas; None: plain cloth. Lies on the cloth so far.
        """
        p, n, way = edge.p, edge.n, edge.way
        steps = steps or (2 if np.isscalar(width) and width < 0.0185 else 3)
        fine = bends(p, edge.closed) if fine is None else fine
        if np.max(fine) > 1:
            p, n, way = fair(p, edge.closed, fine, n, way)
            n, way = unit(n), unit(way)
        rows, out = [p + n * lift], [n]
        at, step = p, (width if np.isscalar(width) else np.asarray([width(f) for f in np.linspace(0.0, 1.0, len(p))])[:, None]) / steps
        for _ in range(steps):
            q, m, _, _ = self.base.skin.near(at - way * step)
            way = unit(way - m * (way * m).sum(1, keepdims=True))
            at = q + m * self.base.off
            rows.append(at + m * lift)
            out.append(m)
        rows = [rows[0]] + list(self.clear(rows, out, 0.6 * lift)[1:])
        rows.append(at - out[-1] * 0.0008 - way * 0.0003)
        out.append(out[-1])
        rows, out = np.array(rows), np.array(out)
        if edge.closed:
            rows, out = (np.concatenate([x, x[:, :1]], axis=1) for x in (rows, out))
        run = arc(rows[0])
        if flower:
            u = run / run[-1] * max(1, round(run[-1] / flower)) / 8.0
            v = np.concatenate([np.linspace(-1.0, -0.785, steps + 1), [-0.78]]) if v is None else v
        else:
            u = np.linspace(0.0, 1.0, len(run)) * max(1, round(run[-1] / 0.7)) * (1.0 if edge.closed else run[-1] / 0.7)
            v = np.concatenate([np.linspace(-0.42, -0.42 + 1.3 * width if np.isscalar(width) else -0.40, steps + 1), [-0.395]]) if v is None else v
        uv = np.stack(np.broadcast_arrays(u[None], np.asarray(v)[:, None]), axis=-1)
        self._loop(rows, uv, out, pal, mat, rows)
        return Edge(rows[-2][:-1] if edge.closed else rows[-2], rows[-3][:-1] if edge.closed else rows[-3],
                    out[-2][:-1] if edge.closed else out[-2], rows[-2][:-1] if edge.closed else rows[-2], edge.closed)

    def clear(self, rows, out, gap=0.0008):
        """Raise a grid of points until its faces, too, keep `gap` from the cloth below."""
        rows, out = np.asarray(rows, dtype=float), np.asarray(out, dtype=float)
        return rows + out * cover([rows], [out], self.base.skin, [np.full(rows.shape[:2], self.base.off + gap)])[0][..., None]

    def strap(self, path, width, thick=0.0016, base=-0.0004, crown=0.0003, closed=False, pal=PRIMARY, surface=None, lean=None, keep=None,
              mat="mat_cloth"):
        """The strap of the shoe kit, raised where the cloth would come through between two of its rows."""
        surface = surface or self.base
        p, t, n = self._frames(path, closed, surface)
        m = len(p)
        fr = np.linspace(0.0, 1.0, m)
        ww = np.array([width(f) for f in fr]) if callable(width) else np.full(m, float(width))
        shape = [(-0.5, base), (-0.46, thick), (0.0, thick + crown), (0.46, thick), (0.5, base)]
        k = len(shape)
        side = np.cross(n, t)
        at = p[:, None] + side[:, None] * (np.array([a for a, _ in shape])[None, :] * ww[:, None])[..., None]
        q, nq, _, _ = surface.skin.near(at)
        more = np.zeros(m) if lean is None else np.array([float(lean(f)) for f in fr])
        high = np.maximum(np.array([h for _, h in shape])[None] + more[:, None], base)
        q, nq = q.reshape(m, k, 3), nq.reshape(m, k, 3)
        rows = q + nq * (surface.off + high)[..., None]
        if keep is not None:
            chosen = shoe_lasts._pick_rows(rows, keep)
            rows, nq, high, t, n = rows[chosen], nq[chosen], high[chosen], t[chosen], n[chosen]
        gap = np.full(rows.shape[:2], surface.off - 0.0012)
        gap[:, 1:-1] = surface.off + np.minimum(high[:, 1:-1], 0.6 * thick)
        up = cover([rows], [nq], surface.skin, [gap])[0]
        up[:, [0, -1]] = 0.0
        rows = rows + nq * up[..., None]
        if closed:                           # the sheet closes along the strap, not across it
            across = np.transpose(rows, (1, 0, 2))
            return self.grid(across[::-1], pal=pal, mat=mat, closed=True, sharp_rows=(1, k - 2))
        first, final = rows[0] - t[0] * 0.0004, rows[-1] + t[-1] * 0.0004
        for row, i in ((first, 0), (final, -1)):
            row[1:k - 1] -= n[i] * (thick - base)
        rows = np.concatenate([first[None], rows, final[None]])
        return self.grid(rows, pal=pal, mat=mat, sharp_cols=(1, k - 2), sharp_rows=(1, len(rows) - 2))

    def star(self, at, normal, up, rx, ry, height, waist=0.30, out=0.0006, pal=TRIM, mat="mat_metal"):
        """Four-pointed star with raised ridges, `out` above the cloth. It bends with the cloth; the star of the shoe kit lies on a stiff plate."""
        n = unit(normal)
        y = unit(np.asarray(up, dtype=float) - n * np.dot(up, n))
        x = np.cross(y, n)

        def lay(a, b, lift):
            q, nq = self.last.project(np.asarray(at) + x * a + y * b)
            return q + nq * (out + lift)
        pts = []
        for k in range(8):
            a = -0.25 * math.pi * k
            r = 1.0 if k % 2 == 0 else waist
            pts.append((rx * r * math.cos(a), ry * r * math.sin(a)))
        self.grid([[lay(a, b, -0.0014) for a, b in pts], [lay(a, b, 0.0009) for a, b in pts], [lay(0.0, 0.0, height)] * 8],
                  pal=pal, mat=mat, closed=True, pole_last=True, sharp_rows=(1,), sharp_cols=range(8))

    def wing(self, at, normal, size, tiers, out=0.004, base=14.0, sweep=60.0, flare=0.16):
        """The feathered wing of the shoe kit without its boss: the plate of the garment hides the roots of the feathers."""
        n = unit(normal)
        up, back = np.array([0.0, 0.0, 1.0]), np.array([0.0, -1.0, 0.0])
        for m, reach, lift, pal in tiers:
            for k in range(m):
                f = k / max(1, m - 1)
                a = math.radians(base + sweep * f)
                d = back * math.cos(a) + up * math.sin(a) + n * flare * (1.35 - 0.70 * f)
                root = at + n * (out + lift + 0.0005 * k) + (up * (f - 0.45) - back * (0.35 * f)) * 0.13 * size
                length = size * reach * (0.62 + 0.38 * f ** 0.8)
                self.feather(root, d, n - d * np.dot(n, d) / np.dot(d, d), length, size * 0.205 * (0.70 + 0.30 * reach),
                             bend=-0.13, lift=0.06 * size, pal=pal)

    def finish(self, edge, pal=TRIM, radius=0.0021, lip=SECONDARY, depth=0.009, **more):
        """Turned hem with a cord along the edge."""
        self.lip(edge, pal=lip, depth=depth)
        self.piping(edge, radius, pal, **more)

    def laces(self, left, right, radius=0.0014, pal=TRIM, mat="mat_cloth", rise=0.0016, eyelet=0.0032):
        """Crossed laces between two rows of holes, from the first pair to the last one."""
        left, right = np.asarray(left, dtype=float), np.asarray(right, dtype=float)
        up = lambda x: self.base.project(x)[1]
        for row in (left, right):
            for x in row:
                if eyelet:
                    self.gem(x, up(x), (0.0, 0.0, 1.0), eyelet, eyelet, 0.0012, pal=pal, segs=6, bezel=None, facet=False)
        for i in range(len(left) - 1):
            for k, (a, b) in enumerate(((left[i], right[i + 1]), (right[i], left[i + 1]))):
                n = unit(up(a) + up(b))
                path = [a + n * radius, a * 0.72 + b * 0.28 + n * (radius + rise), 0.5 * (a + b) + n * (radius + rise * (1.2 + 1.5 * k)),
                        a * 0.28 + b * 0.72 + n * (radius + rise), b + n * radius]
                self.rope(path, n, radius, pal, mat, 4)
        n = unit(up(left[0]) + up(right[0]))
        self.rope([left[0] + n * radius, 0.5 * (left[0] + right[0]) + n * (radius + rise), right[0] + n * radius], n, radius, pal, mat, 4)

    @shoe_lasts._ornament
    def badge(self, at, normal, up, outline, height, pal=TRIM, mat="mat_metal", rim=0.72, rows=2):
        """Raised plate with the outline [(a, b)] (a to its right, b up, metres): hearts, shields, crests."""
        n = unit(normal)
        y = unit(np.asarray(up, dtype=float) - n * np.dot(up, n))
        x = np.cross(y, n)
        o = np.asarray(outline, dtype=float)
        o = o if (o[:, 0] * np.roll(o[:, 1], -1) - np.roll(o[:, 0], -1) * o[:, 1]).sum() < 0.0 else o[::-1]
        c = o.mean(0)

        def ring(k, h):
            return [at + x * a + y * b + n * h for a, b in c + (o - c) * k]
        self.grid([ring(1.0, -0.0012), ring(1.0, height * 0.45), ring(0.93, height * 0.8), ring(rim, height), ring(0.0, height * 1.12)],
                  pal=pal, mat=mat, closed=True, pole_last=True, sharp_rows=(1,))

    def u_around(self, q, s):
        """Texture u around the body, 0.5 in front, with the join at the back."""
        cy = np.interp(q[..., 2], (0.80, 0.90, 1.00, 1.10, 1.22, 1.32, 1.36), (-0.002, -0.004, 0.026, 0.040, 0.026, -0.006, -0.012))
        a = np.arctan2(np.maximum(q[..., 0] * s, 0.0), q[..., 1] - cy)
        return 0.5 + s * a / (2.0 * math.pi)

    @staticmethod
    def v_of(dn, dh, top_band=None, low_band=None):
        """Texture v from the distances to the upper and the lower edge."""
        full = np.maximum(dn + dh, 1e-6)
        a = np.minimum((top_band or 0.0) / full, 0.45)
        b = 1.0 - np.minimum((low_band or 0.0) / full, 0.45)
        m = dn / full
        lo, hi = (0.23 if top_band else 0.24), (0.84 if low_band else 0.83)
        v = lo + (hi - lo) * (m - a) / np.maximum(b - a, 1e-6)
        if top_band:
            v = np.where(m < a, 0.23 * m / np.maximum(a, 1e-6), v)
        if low_band:
            v = np.where(m > b, 1.0 - 0.16 * (1.0 - m) / np.maximum(1.0 - b, 1e-6), v)
        return v

    def lip(self, edge, thick=0.0022, depth=0.009, pal=SECONDARY, mat="mat_cloth", v=-0.40, fold=False):
        """Turned hem: the cloth runs a little way back inside. fold: with a visible edge, for hems without a cord."""
        d, n = edge.way, edge.n
        room = np.maximum(((edge.p - edge.q) * n).sum(1, keepdims=True) - 0.0012, 0.0006)
        thick = np.minimum(thick, room)
        b = edge.p - n * thick + d * 0.0004
        rows, out = [edge.p, b, b - d * depth], [d, unit(d - n), -n]
        if not fold:
            rows, out = [rows[0], rows[2]], [out[1], out[2]]
        q, m, _, _ = self.base.skin.near(rows[-1])          # it stays below the cloth where that curves inwards
        high = ((rows[-1] - q) * m).sum(1) - self.base.off
        rows[-1] = rows[-1] - m * np.clip(high + 0.0011, 0.0, 0.004)[:, None]
        q, m, _, _ = self.form.whole.near(rows[-1])
        rows[-1] = rows[-1] + m * np.maximum(0.0016 - ((rows[-1] - q) * m).sum(1), 0.0)[:, None]
        feet = [edge.q] + list(rows[1:])
        rows, out, feet = (np.stack([edge.ring(x) for x in seq]) for seq in (rows, out, feet))
        uv = np.stack(np.broadcast_arrays(np.linspace(0.0, 1.0, rows.shape[1])[None], v - 0.012 * np.arange(len(rows))[:, None]), axis=-1)
        return self.cloth(rows, uv, out, pal, mat, foot=feet, keep=False)

    def piping(self, edge, radius=0.0021, pal=TRIM, mat="mat_cloth", sides=4, lift=0.25, back=0.0, fine=None):
        """Round cord sewn along an edge. fine: its points per point of the edge; None: two where it bends."""
        p, n, q = edge.p + edge.n * radius * lift - edge.way * back, edge.n, edge.q
        fine = bends(p, edge.closed) if fine is None else fine
        if np.max(fine) > 1:
            p, n, q = fair(p, edge.closed, fine, n, q)
        return self.rope(p, n, radius, pal, mat, sides, edge.closed, q)

    def rope(self, path, normal, radius, pal=TRIM, mat="mat_cloth", sides=5, closed=False, foot=None, flat=1.0):
        """Cord along free points. foot: the points on the form it follows."""
        p = np.asarray(path, dtype=float)
        n = np.broadcast_to(np.asarray(normal, dtype=float), p.shape)
        if closed:
            t = unit(np.roll(p, -1, 0) - np.roll(p, 1, 0))
        else:
            t = np.empty_like(p)
            t[1:-1], t[0], t[-1] = p[2:] - p[:-2], p[1] - p[0], p[-1] - p[-2]
            t = unit(t)
        n = unit(n - t * (n * t).sum(1, keepdims=True))
        b = np.cross(t, n)
        r = np.broadcast_to(np.asarray(radius, dtype=float), (len(p),))[:, None]
        ang = 2.0 * math.pi * (np.arange(sides + 1) % sides + 0.5) / sides
        rows = np.stack([p + r * (math.cos(a) * b + flat * math.sin(a) * n) for a in ang])
        out = np.stack([math.cos(a) * b + math.sin(a) * n for a in ang])
        foot = np.stack([p if foot is None else np.asarray(foot, dtype=float)] * (sides + 1))
        if closed:
            rows, out, foot = (np.concatenate([x, x[:, :1]], axis=1) for x in (rows, out, foot))
        u, w = np.linspace(0.0, PLAIN_SIZE, rows.shape[1]), np.linspace(0.0, PLAIN_SIZE * 0.2, sides + 1)
        uv = np.stack(np.broadcast_arrays(PLAIN[0] + u[None], PLAIN[1] + w[:, None]), axis=-1)
        return self._loop(rows, uv, out, pal, mat, foot)

    def _loop(self, p, uv, out, pal, mat, foot):
        """Cloth of its own whose first and last row, and first and last column, may be the same points."""
        rows, cols = p.shape[:2]
        same_r = np.abs(p[0] - p[-1]).max() < 1e-9
        same_c = np.abs(p[:, 0] - p[:, -1]).max() < 1e-9
        ids = np.empty((rows, cols), dtype=object)
        for r in range(rows):
            for c in range(cols):
                rr, cc = (0 if same_r and r == rows - 1 else r), (0 if same_c and c == cols - 1 else c)
                ids[r, c] = ids[rr, cc] if (rr, cc) != (r, c) else self._vert(p[r, c], foot[r][c])
        a, b = p[1:, 1:] - p[:-1, :-1], p[:-1, 1:] - p[1:, :-1]
        turn = (np.cross(a, b) * (out[:-1, :-1] + out[1:, 1:])).sum() < 0.0
        for r in range(rows - 1):
            for c in range(cols - 1):
                at = [(r, c), (r + 1, c), (r + 1, c + 1), (r, c + 1)]
                at = at[::-1] if turn else at
                self._face([ids[x] for x in at], [uv[x] for x in at], mat, pal(r, c) if callable(pal) else pal)
        return ids

    # -- tubes: sleeves, stockings, strapless tops ----------------------------

    def tube(self, p, n, q, pal=PRIMARY, mat="mat_cloth", turns=1.0, v=(-0.76, -0.17), at=None, u0=0.0, crisp=True):
        """
        Closed cloth around a limb or the body: p[row][col] without a repeated column, n outward, q on the
        form. v at the first and last row, spread by the length of the cloth, or `at` with one v per row.
        Returns the first and the last edge.
        """
        p, n, q = (np.asarray(x, dtype=float) for x in (p, n, q))
        if at is None:
            way = arc(p.mean(1) + 1e-9 * np.arange(len(p))[:, None]) if len(p) > 1 else np.zeros(1)
            step = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=2).mean(1))])
            at = v[0] + (v[1] - v[0]) * step / max(step[-1], 1e-9)
        at = np.asarray(at, dtype=float)
        if crisp:
            p0 = p
            p, n, q, w = tighten(p0, 0, False, (n, q, np.repeat(at[:, None, None], p.shape[1], axis=1)))
            p, n, q, w = tighten(p, 0, True, (n, q, w))
            at = w[:, :, 0].mean(1)
            first = pal if callable(pal) else None
            if first is not None:
                last = len(p0) - 2
                pal = lambda r, c: first(min(max(r - 1, 0), last), c)
            fm = mat if callable(mat) else None
            if fm is not None:
                last = len(p0) - 2
                mat = lambda r, c: fm(min(max(r - 1, 0), last), c)
        wrap = lambda x: np.concatenate([x, x[:, :1]], axis=1)
        u = u0 + turns * np.linspace(0.0, 1.0, p.shape[1] + 1)
        uv = np.stack(np.broadcast_arrays(u[None], at[:, None]), axis=-1)
        self.cloth(wrap(p), uv, wrap(n), pal, mat, foot=wrap(q))
        return Edge(p[0], p[1], unit(n[0]), q[0], True), Edge(p[-1], p[-2], unit(n[-1]), q[-1], True)

    def sleeve(self, s, cut, off, puff=None, folds=None):
        """
        Points of the sleeve of a Cut on the side s. off: distance to the arm, a number or a function of the
        share of the sleeve. puff(w, top) adds width: w runs 0..1 down the sleeve, top 0..1 from under the
        arm to its upper side. folds: (number, depth(w)) of the gathers.
        Returns points, normals and points on the form.
        """
        k = "sr" if s > 0 else "sl"
        n, q = cut.n[k][:, :-1], cut.q[k][:, :-1]
        m = q.shape[1]
        way = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=2).mean(1))])
        w = way / way[-1]
        f = arc(cut.q[k][-1])
        ang = 2.0 * math.pi * f[:-1] / f[-1]
        top = 0.5 - 0.5 * np.cos(ang)
        d = np.array([float(off(x)) if callable(off) else off for x in w])[:, None] + np.zeros((1, m))
        start = cut.off[k][0, :-1]
        for i in range(cut.cap + 1):
            g = float(smooth(0.0, 1.0, i / (cut.cap + 1.0)))
            d[i] = start * (1.0 - g) + d[i] * g
        if puff is not None:
            for i, x in enumerate(w):
                d[i] += np.asarray(puff(x, top), dtype=float) * (i > 0)
        if folds is not None:
            count, depth = folds
            for i, x in enumerate(w):
                d[i] += (i > 0) * float(depth(x)) * (0.35 + 0.65 * top) * np.cos(count * ang)
        return q + n * d[..., None], n, q

    def cuff(self, s, a0, a1, off, thick, n=16, pal=TRIM, mat="mat_cloth", flare=0.0, tilt=0.0, rows=1):
        """Raised band around an arm between two lengths, with rounded edges."""
        with self.on("shirt"):
            return self.belt(self.form.arm_ring(s, a0, n, tilt), self.form.arm_ring(s, a1, n, tilt), off, thick, pal, mat, flare, rows)

    def belt(self, r0, r1, off, thick, pal=TRIM, mat="mat_cloth", flare=0.0, rows=1):
        """Raised band between two rings (points, outward). flare opens its second edge."""
        q, n, h = [], [], []
        edge = 0.0016 / max(np.linalg.norm(r1[0] - r0[0], axis=1).mean(), 1e-6)
        fs = [(0.0, 0.0), (0.0, 0.7), (edge, 1.0)] + [(k / (rows + 1.0), 1.0) for k in range(1, rows + 1)] + [(1.0 - edge, 1.0), (1.0, 0.7), (1.0, 0.0)]
        for f, t in fs:
            q.append(r0[0] + (r1[0] - r0[0]) * f)
            n.append(unit(r0[1] + (r1[1] - r0[1]) * f))
            h.append(off + thick * t - 0.0006 * (t == 0.0) + flare * f)
        q, n = np.array(q), np.array(n)
        p = q + n * np.array(h)[:, None, None]
        wrap = lambda x: np.concatenate([x, x[:, :1]], axis=1)
        u = np.linspace(0.0, PLAIN_SIZE, p.shape[1] + 1)
        w = np.linspace(0.0, PLAIN_SIZE * 0.4, len(p))
        uv = np.stack(np.broadcast_arrays(PLAIN[0] + u[None], PLAIN[1] + w[:, None]), axis=-1)
        self._loop(wrap(p), uv, wrap(n), pal, mat, wrap(q))
        return p

    def frill(self, path, normal, down, length, waves, depth, rows=4, per_wave=6, pal=PRIMARY, mat="mat_cloth",
              closed=False, foot=None, gather=0.18, flare=0.35, edge_pal=None, v=(-0.70, -0.20), phase=0.0, u=1.0, rest=False, away=None):
        """
        Gathered ruffle that hangs from a line. normal: away from the body, down: where it falls.
        waves: number of folds along the line, depth: their height at the free edge.
        length may be a function of the share of the line. The last 12 % take edge_pal. rest: it lies on the
        cloth where that stands out. away: (skin, distance) it keeps from the second row on, too.
        """
        path, rest = np.asarray(path, dtype=float), rest or down is None
        if down is None:
            long = length if np.isscalar(length) else length(0.5)
            ends = [self.base.project(x + np.array([0.0, 0.0, -long]))[0] - x for x in path]
            down = unit(np.array(ends))
        path, normal, down = (np.asarray(x, dtype=float) for x in (path, normal, down))
        n = max(4, int(round(waves * per_wave))) + 1
        line = np.vstack([path, path[:1]]) if closed else path
        share = arc(line) / arc(line)[-1]
        x = np.linspace(0.0, 1.0, n)
        at = lambda a: np.stack([np.interp(x, share, (np.vstack([a, a[:1]]) if closed else a)[:, k]) for k in range(3)], 1)
        full = lambda a: np.broadcast_to(a, path.shape)
        p0, nn, dd = at(path), unit(at(full(normal))), unit(at(full(down)))
        ff = at(path if foot is None else np.asarray(foot, dtype=float))
        t = unit(np.gradient(p0, axis=0))
        if closed:
            t[0] = t[-1] = unit(t[0] + t[-1])
        fs = list(np.linspace(0.0, 1.0, rows + 1))
        if edge_pal is not None:
            fs = fs[:-1] + [0.86, 1.0]
        ang = 2.0 * math.pi * waves * x + phase
        long = np.array([length(a) if callable(length) else length for a in x])
        p, out = [], []
        for f in fs:
            swell = gather * depth + (1.0 - gather) * depth * f ** 0.8
            side = 0.30 * depth * f * np.sin(2.0 * ang)
            h = 0.0012 + swell * (0.55 + 0.55 * np.cos(ang)) + flare * long * f * f
            p.append(p0 + dd * (long * f)[:, None] + nn * h[:, None] + t * side[:, None])
            slope = -swell * 0.55 * np.sin(ang)
            out.append(nn)
        p, out = np.array(p), np.array(out)
        if rest:                                    # it rests on what stands out below it
            q, m, _, _ = self.base.skin.near(p[1:])
            deep = 0.0016 + self.base.off + 0.6 * ((p[1:] - p0 - dd[None] * (long * np.array(fs)[1:, None])[..., None]) * nn[None]).sum(2).ravel()
            high = ((p[1:].reshape(-1, 3) - q) * m).sum(1)
            p[1:] += (m * np.maximum(deep - high, 0.0)[:, None]).reshape(p[1:].shape)
        if away is not None:
            q, m, _, _ = away[0].near(p[1:])
            wave = 0.5 * ((p[1:] - p0 - dd[None] * (long * np.array(fs)[1:, None])[..., None]) * nn[None]).sum(2).ravel()
            p[1:] += (m * np.maximum(away[1] + wave - ((p[1:].reshape(-1, 3) - q) * m).sum(1), 0.0)[:, None]).reshape(p[1:].shape)
        if closed:
            p[:, -1] = p[:, 0]
        uu = np.linspace(0.0, u, n)
        vv = v[0] + (v[1] - v[0]) * np.array(fs)
        uv = np.stack(np.broadcast_arrays(uu[None], vv[:, None]), axis=-1)
        tone = pal
        if edge_pal is not None:
            tone = lambda r, c: edge_pal if r >= len(fs) - 2 else (pal(r, c) if callable(pal) else pal)
        foot = np.broadcast_to(ff, p.shape).copy()
        if rest:                                    # each fold follows the skin under it, not the seam above it
            foot[1:] = p[1:]
        self._loop(p, uv, out, tone, mat, foot)
        return p

    def button(self, at, normal, r, h=None, pal=TRIM, mat="mat_metal", segs=8):
        """Domed button."""
        self.gem(at, normal, (0.0, 0.0, 1.0), r, r, h or r * 0.62, pal=pal, mat=mat, segs=segs, bezel=None, facet=False)


# =============================================================================
# RIG
# =============================================================================

_forms = {}


def form_of(ref):
    """The dress form of this run."""
    if id(ref) not in _forms:
        _forms[id(ref)] = Form(ref)
    return _forms[id(ref)]


class Moves:
    """How the form moves with the body morphs, kept outside of the morphed body."""

    def __init__(self, form, stacks):
        self.form = form
        v, t, web = form.v, form.t, form.web
        lift = ((v - form.body) * form.body_n).sum(1)
        soft = smooth(0.002, 0.008, np.maximum(lift, np.linalg.norm(v - form.body, axis=1)))[:, None]
        live = np.nonzero((form.head_share < 0.5) & (form.body[:, 2] > 0.10) & (np.abs(form.body[:, 0]) < 0.46))[0]
        self.d = {}
        for k, d in form.morphs.items():
            d = d.copy()
            for _ in range(24):
                d += soft * (web.mean(d) - d)
            self.d[k] = d
        bodies = [(mix, Skin(form.body + sum(form.morphs[k] * mix[k] for k in mix), t)) for _, mix in stacks]
        for _ in range(4):
            for mix, skin in bodies:
                now = v + sum(self.d[k] * mix[k] for k in mix)
                q, n, _, _ = skin.near(now[live])
                short = np.maximum(0.0002 - ((now[live] - q) * n).sum(1), 0.0)
                if short.max() > 2e-5:
                    fix = np.zeros_like(v)
                    fix[live] = n * short[:, None]
                    share_out(0.6 * fix + 0.4 * web.mean(fix), self.d, mix)


def share_out(fix, delta, mix):
    """
    Change the morphs of a mix so that together they move the points by `fix` more: as little as possible,
    and mostly in the morphs that move the point anyway, hardly in the height.
    """
    keys = list(mix)
    size = np.stack([np.linalg.norm(delta[k], axis=1) for k in keys])
    size = size / (size + 0.002) + 1e-3
    a = np.array([mix[k] for k in keys])[:, None]
    size *= np.array([0.1 if k.startswith("Height") else 1.0 for k in keys])[:, None]
    total = (a * a * size).sum(0)
    for i, k in enumerate(keys):
        delta[k] = delta[k] + fix * (a[i] * size[i] / total)[:, None]


_moves = {}


def claim(obj, gb):
    """Read back which points of the finished mesh belong to the Tailor. None for other garments."""
    tailor = getattr(gb, "tailor", None)
    if tailor is None:
        return None
    me = obj.data
    ids = np.zeros(len(me.vertices), dtype=np.int32)
    me.attributes[FOOT].data.foreach_get("value", ids)
    me.attributes.remove(me.attributes[FOOT])
    co = np.empty(len(ids) * 3, dtype=np.float32)
    me.vertices.foreach_get("co", co)
    return {"id": ids, "co": co.reshape(-1, 3).astype(float), "tailor": tailor, "all": bool((ids > 0).all())}


GROWTH = {  # how much further than the skin a layer moves out with the body, so that layers stay apart
    "LEGWEAR": (0.015, 0.0001), "INNER_TOP": (0.030, 0.0003), "GLOVES": (0.075, 0.0007), "BOTTOM": (0.075, 0.0007),
    "MID_TOP": (0.165, 0.0018), "OUTER_COAT": (0.240, 0.0028),
}
OVER_A_CORSET = (0.200, 0.0024)                  # and what hangs over a corset
KEEP = {"MID_TOP": 0.0045, "OUTER_COAT": 0.0070, "BOTTOM": 0.0026}  # the least distance to the skin; others 1.6 mm


def rig(obj, ref, own, slot, morphs, stacks, tucks=()):
    """
    Weights, body morphs and tuck keys for the points of the Tailor; other points keep what they have.
    Every point follows the point of the form it is fixed to. Ornaments follow a single one.
    """
    form = form_of(ref)
    if id(ref) not in _moves:
        _moves[id(ref)] = Moves(form, stacks)
    moves = _moves[id(ref)].d
    me, tailor, ids, co = obj.data, own["tailor"], own["id"], own["co"]
    mine = np.nonzero(ids > 0)[0]
    k = ids[mine] - 1
    foot, rigid = np.array(tailor.foot)[k], np.array(tailor.rigid)[k]
    part, tucked = np.array(tailor.part)[k], ~np.array(tailor.free, dtype=bool)[k]
    n = len(mine)
    q, nrm, corner, share = np.empty((n, 3)), np.empty((n, 3)), np.empty((n, 3), dtype=int), np.empty((n, 3))
    skins = {"whole": form.whole, "torso": form.torso, "chest": form.chest, "arm+": form.arm[1], "arm-": form.arm[-1],
             "leg+": form.leg[1], "leg-": form.leg[-1], "shirt": form.shirt}
    for name in np.unique(part):
        i = np.nonzero(part == name)[0]
        q[i], nrm[i], corner[i], share[i] = skins[name].near(foot[i])

    # threads between soft points, to even out what they take from the body
    e = np.array([x.vertices[:] for x in me.edges], dtype=int).reshape(-1, 2)
    back = np.full(len(ids), -1)
    back[mine] = np.arange(n)
    e = back[e]
    e = e[(e >= 0).all(1)]
    e = e[~rigid[e].any(1)]
    a, b = np.concatenate([e[:, 0], e[:, 1]]), np.concatenate([e[:, 1], e[:, 0]])
    degree = np.maximum(np.bincount(a, minlength=n), 1)[:, None].astype(float)
    alone = (np.bincount(a, minlength=n) == 0) | rigid

    def even(x, rounds):
        for _ in range(rounds):
            m = np.stack([np.bincount(a, weights=x[b, j], minlength=n) for j in range(x.shape[1])], 1) / degree
            x = np.where(alone[:, None], x, 0.5 * x + 0.5 * m)
        return x

    base = co[mine]
    height = ((base - q) * nrm).sum(1)
    # The points of the form slid along the skin when it was pulled taut, and the rows of a stocking or trouser leg lie far
    # apart. The hollow of the knee and the ankle bend and swell within a few centimetres: there cloth follows the skin itself,
    # without evening out. Over the kneecap it stays even, or the bent knee comes through between two rows.
    hollow, ankle = smooth(0.70, 0.62, q[:, 2]) * smooth(-0.020, -0.050, q[:, 1]), smooth(0.30, 0.24, q[:, 2])
    leg = np.char.startswith(part, "leg")
    leg &= q[leg, 2].min(initial=1.0) < 0.50                             # not for shorts, bloomers and garters
    taut = np.where(leg, 1.0 - np.maximum(hollow, ankle), 1.0)[:, None]
    low = np.nonzero(taut[:, 0] < 1.0)[0]
    _, _, near, part_of = Skin(form.body, form.t).near(q[low])

    def follow(given, skin, rounds):
        x = even(given, rounds)
        x[low] = taut[low] * x[low] + (1.0 - taut[low]) * skin
        return x

    over = np.where(tucked, 0.0, smooth(0.003, 0.010, height))[:, None]
    grow_k, grow_b = (np.array(GROWTH[slot]) * (1.0 - over) + np.array(OVER_A_CORSET) * over).T
    delta = {}
    for name in morphs:
        d = np.einsum("ij,ijk->ik", share, moves[name][corner])
        d[low] = taut[low] * d[low] + (1.0 - taut[low]) * np.einsum("ij,ijk->ik", part_of, form.morphs[name][near])
        up = np.maximum((d * nrm).sum(1), 0.0)
        d = d + nrm * (grow_k * up + grow_b * smooth(0.0, 0.002, up))[:, None]
        delta[name] = follow(d, d[low], 3)

    weights = np.einsum("ij,ijk->ik", share, form.w[corner])
    weights = _strongest(follow(weights, np.einsum("ij,ijk->ik", part_of, form.w[near]), 2))
    tris = back[np.array([t.vertices[:] for t in _loop_triangles(me)], dtype=int).reshape(-1, 3)]
    tris = tris[(tris >= 0).all(1)]
    tris = tris[~rigid[tris].any(1)]
    groups = _groups(foot, rigid)
    keep = np.where(tucked, KEEP.get(slot, 0.0016), 0.0130)
    band = np.zeros(n, dtype=bool)
    for first, last in tailor.waists:
        band |= (k >= first) & (k < last)
    held = waist_layers.Layers(Skin(base, tris[band[tris].all(1)]), base[~band & ~rigid], np.nonzero(~band & ~rigid)[0], 0.015) if band.any() else None
    if held:
        weights[held.i] = held.mix(weights[held.i], weights)
        weights = _strongest(weights)
        for d in delta.values():
            d[held.i] = held.mix(d[held.i], d)
    before = base
    base = _wear(obj.name, form, stacks, base, delta, weights, q, tris, groups, (a, b, degree, alone), keep)
    if held:
        base = base.copy()
        base[held.i] = before[held.i] + held.mix((base - before)[held.i], base - before)
        for d in delta.values():
            d[held.i] = held.mix(d[held.i], d)
    sort = np.array(tailor.sort)[k]
    cloth = tris[(sort[tris] == CLOTH).all(1)]
    if slot in ("INNER_TOP", "MID_TOP"):         # close to the skin, with edges that are seen from near by
        _turn_in(form, base, nrm, e[(sort[e] == CLOTH).any(1) & (sort[e] == LINING).any(1)], sort, cloth)
    height = ((base - q) * nrm).sum(1)
    _weights(obj, form, mine, weights)

    if me.shape_keys is None:
        obj.shape_key_add(name="Basis", from_mix=False)
    blocks = me.shape_keys.key_blocks
    now = np.empty(len(ids) * 3, dtype=np.float32)
    me.vertices.foreach_get("co", now)
    now = now.reshape(-1, 3).copy()
    now[mine] = base
    me.vertices.foreach_set("co", now.reshape(-1))
    blocks["Basis"].data.foreach_set("co", now.reshape(-1))

    def write(name, d):
        key = blocks.get(name) or obj.shape_key_add(name=name, from_mix=False)
        x = np.empty(len(ids) * 3, dtype=np.float32)
        key.data.foreach_get("co", x)
        x = x.reshape(-1, 3)
        if name == "Tuck_Lower_Cuff":            # the ends of a sash hang over the boots
            x[ids <= 0] = now[ids <= 0]
        x[mine] = base + d
        key.data.foreach_set("co", x.reshape(-1))
        key.value = 0.0

    for name in morphs:
        write(name, delta[name])
    for name in tucks:
        knee = obj.name.startswith("bottom_04b")     # breeches leave room for stockings; under long trousers in boots the game shows none
        lining = sort == LINING
        d = _tuck(name, base, q, nrm, height, slot, 0.0042 if knee else 0.0036, lining)
        if name == "Tuck_Torso_Waist" and (~tucked).any():
            over_f = np.maximum(height[~tucked] - 0.0030, 0.0)
            want_f = np.minimum(np.maximum(height[~tucked], 0.0008), 0.0030) + 0.0006 * (1.0 - np.exp(-over_f / 0.0120))
            d[~tucked] = nrm[~tucked] * (want_f - height[~tucked])[:, None]
        else:
            d[~tucked] = 0.0
        gap = {"BOTTOM": 0.0036 if knee else 0.0026}.get(slot, 0.0012)
        d = _keep_clear(base, d, tris, form, np.broadcast_to(gap, len(form.body)))
        if name == "Tuck_Torso_Waist":           # an open vest or a harness shows it
            _stay_on_cloth(base, d, nrm, np.nonzero(tucked & (sort == TRIM_ON_CLOTH))[0], cloth)
        write(name, d)
    if held and (ids <= 0).any():
        metal = np.array(tailor.gb.last_slayers) == tailor.plates
        for others, how in ((~metal, {"rows": tailor.rows}), (metal, {"fade": 0.120, "wide": 0.120})):
            waist_layers.hang(obj, Skin(base, tris[band[tris].all(1)]), weights, delta, np.nonzero((ids <= 0) & others)[0], list(form.bone_names), **how)
    me.shape_keys.use_relative = True
    me.update()


def _turn_in(form, base, n, links, sort, cloth):
    """
    Lower turned-in edges that lie outside of their cloth: fitting moves each point by itself, and where the cloth
    curves inwards the straight way from the edge runs above it. Where the skin leaves no room they get shorter.
    links: pairs of a point of the edge and one of the lining.
    """
    if not len(links) or not len(cloth):
        return
    turned = sort[links[:, 0]] == LINING
    inner, edge = np.where(turned, links[:, 0], links[:, 1]), np.where(turned, links[:, 1], links[:, 0])
    i, skin, body = np.unique(inner), Skin(base, cloth), Skin(form.body, form.t)
    start = np.zeros_like(base)
    far = np.argsort(-np.linalg.norm(base[inner] - base[edge], axis=1))
    start[inner[far]] = base[edge[far]]              # the nearest point of the edge
    for last in (False, False, True):
        down = np.zeros(len(base))
        for share in (0.3, 0.5, 0.75, 1.0):
            at = base[edge] + (base[inner] - base[edge]) * share
            p, m, _, _ = skin.near(at)
            np.maximum.at(down, inner, ((at - p) * m).sum(1) / share + 0.0005)
        p, m, _, _ = body.near(base[i])
        room = np.maximum(((base[i] - p) * m).sum(1) - 0.0012, 0.0)           # closer the skin flickers through
        short = i[down[i] > room]
        if last or not len(short):
            break
        base[short] = start[short] + 0.45 * (base[short] - start[short])
    base[i] -= n[i] * np.minimum(down[i], room)[:, None]


def _stay_on_cloth(base, d, n, trim, cloth):
    """
    Trim that is laid flat keeps its place on the cloth below. Flat on the skin by itself it would sink into the
    cloth, which then shows through in patches. Changes the tuck d.
    """
    if not len(trim) or not len(cloth):
        return
    p, _, corner, share = Skin(base, cloth).near(base[trim])
    above = ((base[trim] - p) * n[trim]).sum(1)
    whole = np.where(base[trim, 2] < 0.985, 0.0003, 0.0012)          # a band as a whole, thicker parts flatter; hardly anything below a waistband
    rise = np.where(above > whole, whole + 0.0006 * (1.0 - np.exp(-(above - whole) / 0.0012)), above)
    lift = rise - above + ((np.einsum("ij,ijk->ik", share, d[corner]) - d[trim]) * n[trim]).sum(1)
    d[trim] += n[trim] * np.where(np.linalg.norm(base[trim] - p, axis=1) < 0.030, np.maximum(lift, 0.0), 0.0)[:, None]


def _tuck(name, base, q, n, height, slot, boots, lining=None):
    """Shrink under another layer: down to a thin layer on the form, moving only along n so lips and trim never collapse."""
    x, z = np.abs(base[:, 0]), base[:, 2]
    if name == "Tuck_Torso_Waist":           # under a corset or vest (stays above legwear at 2.2-2.6 mm, below MidUnderCoat at 4.2 mm)
        to, w = np.where(z < 0.985, 0.0030, 0.0028), smooth(1.236, 1.204, z) * smooth(0.66, 0.70, z) * smooth(0.215, 0.180, x)
    elif name == "Tuck_Waistband":           # under a skirt or trousers
        to, w = np.full(len(z), 0.0030), smooth(0.990, 0.960, z) * smooth(0.66, 0.70, z) * smooth(0.28, 0.24, x)
    elif name == "Tuck_Sleeves" and slot == "GLOVES":        # puffs, frills and bows under a coat sleeve, in their order
        to, w = np.minimum(0.0048 + 0.22 * (height - 0.0048), 0.0074), smooth(0.442, 0.405, x)
    elif name == "Tuck_Sleeves":             # under a coat sleeve or a glove (below 4.4-4.6 mm opera gloves)
        to, w = np.where(x < 0.36, 0.0032, 0.0030), smooth(0.145, 0.210, x) * (z > 0.85)
    elif slot == "LEGWEAR":                  # Tuck_Lower_Cuff: bands, bows and frills under trousers
        flat = 0.0024 + 0.0010 * smooth(0.440, 0.415, z)     # less flat below knee breeches, where they can be seen
        to, w = np.minimum(height, flat + 0.0014 * (1.0 - np.exp(-np.maximum(height - flat, 0.0) / 0.0030))), np.ones(len(z))
    else:                                    # Tuck_Lower_Cuff: trousers in boots (LegwearFoot._loosen releases breeches over low boots)
        breeches = boots > 0.004
        boots = boots + (0.0 if breeches else 0.0010) * smooth(0.445, 0.48, z) * smooth(0.60, 0.56, z)       # room for the bent kneecap
        over = np.maximum(height - boots, 0.0)
        to, w = boots + 0.0024 * (1.0 - np.exp(-over / 0.0035)) * smooth(0.012, 0.005, over), smooth(0.62, 0.58, z)
    if name == "Tuck_Sleeves":
        to = np.minimum(to, height)
    if lining is not None:
        to = np.where(lining, np.maximum(to - 0.0007, 0.0008), to)
    over = np.maximum(height - to, 0.0)
    reserve = np.where(lining, 0.0003, 0.0006) if lining is not None else 0.0006
    want = np.minimum(np.maximum(height, 0.0008), to) + reserve * (1.0 - np.exp(-over / 0.0080))
    return n * ((want - height) * w)[:, None]


_worn = {}


def _bodies(form, stacks):
    """The body in every shape the clothes are tried on in: morphs, bones, skin, faces that are not folded over."""
    if id(form) not in _worn:
        bones = body_shapes.Bones(body_shapes.base_glb(form.ref.cage_path))
        looks = [(name, mix, None) for name, mix in stacks]
        looks += [(x.name, x.mix, x.matrices(bones, form.bone_names)) for x in body_shapes.looks(dict(stacks)["extreme"], dict(stacks)["athletic_curvy"])]
        rest = np.cross(form.body[form.t[:, 1]] - form.body[form.t[:, 0]], form.body[form.t[:, 2]] - form.body[form.t[:, 0]])
        out = []
        for name, mix, bent in looks:
            v = form.body + sum(form.morphs[m] * x for m, x in mix.items())
            up = rest
            if bent is not None:
                v, turn = body_shapes.carry(v, form.w, bent)
                up = np.einsum("nij,nj->ni", turn[form.t[:, 0]], rest)
            face = np.cross(v[form.t[:, 1]] - v[form.t[:, 0]], v[form.t[:, 2]] - v[form.t[:, 0]])
            good = (face * up).sum(1) > 0.0
            flat = Skin(v, form.t, faces=np.nonzero(good)[0])
            out.append((name, mix, bent, Skin(v, form.t), (good, flat), ~form.web.near(np.isin(np.arange(len(v)), form.t[~good]), 2)))
        _worn[id(form)] = out
    return _worn[id(form)]


def _covered(v, n, cloth, tris, reach=0.040):
    """Which points of a body the cloth lies over."""
    tree = BVHTree.FromPolygons([Vector(p) for p in cloth], tris.tolist())
    lo, hi = cloth.min(0) - 0.02, cloth.max(0) + 0.02
    near = np.nonzero(((v > lo) & (v < hi)).all(1))[0]
    return near[[tree.ray_cast(Vector(v[i] + n[i] * 0.0001), Vector(n[i]), reach)[0] is not None for i in near]]


def _peeps(v, n, cloth, tris, gap, reach=0.040, deep=0.015):
    """
    Body points v with the outward directions n that lie less than `gap` below the outermost cloth, seen from
    outside: their numbers, how much is missing, the triangle over each one and the shares of its corners.
    """
    gap = np.broadcast_to(gap, len(v))
    tree = BVHTree.FromPolygons([Vector(p) for p in cloth], tris.tolist())
    who, short, face, at = [], [], [], []
    for i in range(len(v)):
        loc, _, f, d = tree.ray_cast(Vector(v[i] + n[i] * reach), Vector(-n[i]), reach + deep)
        if loc is not None and d > reach - gap[i]:
            who.append(i)
            short.append(d - reach + gap[i])
            face.append(f)
            at.append(loc[:])
    if not who:
        return np.zeros(0, dtype=int), np.zeros(0), np.zeros(0, dtype=int), np.zeros((0, 3))
    face = np.array(face)
    return np.array(who), np.array(short), face, shares(np.array(at), cloth[tris[face]])


def _wear(label, form, stacks, base, delta, weights, foot, tris, groups, threads, keep):
    """
    Try the cloth on in every shape of the body and push it out where it comes closer to the skin than `keep`,
    between its points as well. Changes the morphs in `delta`; returns the points for the rest shape.
    """
    a, b, degree, alone = threads
    n = len(base)
    skin = Skin(form.body, form.t)
    s, sn, _, _ = skin.near(base)
    clear = ((base - s) * sn).sum(1)
    least = np.minimum(keep, 0.72 * clear)
    gap = 0.5 * np.median(keep)
    under = _covered(form.body, form.body_n, base, tris)
    looks = _bodies(form, stacks)
    ask = [np.nonzero((clear > 0.0003) & (clear < 0.04))[0] for _ in looks]
    peep = [under for _ in looks]
    worst = {}
    for turn in range(16):
        busy = False
        for k, (name, mix, bent, skin, good, smooth_there) in enumerate(looks):
            now, twist = base + sum(delta[x] * w for x, w in mix.items()), None
            if bent is not None:
                now, twist = body_shapes.carry(now, weights, bent)
            i, u = ask[k], peep[k]
            u = u[smooth_there[u]]
            s, sn, c, share = skin.near(now[i])
            near = ((now[i] - s) * sn).sum(1)
            fold = np.nonzero(~good[0][skin.found])[0]
            if len(fold):                              # there the faces around decide
                s2, n2, c2, h2 = good[1].near(now[i][fold])
                other = ((now[i][fold] - s2) * n2).sum(1)
                better = other > near[fold]
                f = fold[better]
                s[f], sn[f], c[f], share[f], near[f] = (x[better] for x in (s2, n2, c2, h2, other))
            own = np.linalg.norm(np.einsum("ij,ijk->ik", share, form.body[c]) - foot[i], axis=1) < 0.030      # not the arm that lies against the ribs
            short = np.where(own & (np.linalg.norm(now[i] - s, axis=1) < 0.05), least[i] - near, 0.0)
            who, miss, face, part = _peeps(skin.v[u], skin.n[u], now, tris, gap + (0.0062 if turn == 0 else 0.0))
            if turn == 0:                              # the others never come close
                ask[k] = i[(near < least[i] + 0.006) & own]
                same = np.linalg.norm(np.einsum("ij,ijk->ik", part, foot[tris[face]]) - form.body[u[who]], axis=1) < 0.040
                peep[k] = u[who[same]]
                miss, face, part, who = (x[same & (miss > 0.0062)] for x in (miss, face, part, who))
                miss = miss - 0.0062
            some = miss < 0.0075                       # more than that is a crease between two parts of the body
            miss, face, part, who = miss[some], face[some], part[some], who[some]
            hit = np.nonzero(short > 2e-5)[0]
            worst[name] = max(short.max() if len(hit) else 0.0, miss.max() if len(miss) else 0.0)
            if worst[name] <= 2e-5:
                continue
            busy = True
            # what each point has to rise by: its own shortage, or its part in that of a face
            v = np.concatenate([i[hit], tris[face].ravel()])
            need = np.concatenate([short[hit], (np.minimum(miss, 0.006)[:, None] * part / np.maximum((part ** 2).sum(1, keepdims=True), 1e-6)).ravel()])
            d = np.concatenate([sn[hit], np.repeat(skin.n[u[who]], 3, axis=0)])
            order = np.argsort(need)
            fix = np.zeros((n, 3))
            fix[v[order]] = (d * need[:, None])[order]
            for g in groups:
                fix[g] = fix[g][np.argmax((fix[g] ** 2).sum(1))]
            around = np.stack([np.bincount(a, weights=fix[b, x], minlength=n) for x in range(3)], 1) / degree
            weak = ~alone & ((fix ** 2).sum(1) < 0.49 * (around ** 2).sum(1))
            fix[weak] = 0.7 * around[weak]                                      # no spikes
            if twist is not None:
                fix = np.linalg.solve(twist, fix[:, :, None])[:, :, 0]
            shape = {x: w for x, w in mix.items() if w > 0.1}
            if shape:
                share_out(fix, delta, shape)
            else:
                base = base + fix
        if not busy:
            break
    bad = {k: round(float(x) * 1000.0, 1) for k, x in worst.items() if x > 4e-4}
    if bad:
        print(f"[Tailoring] {label}: mm short of its distance to the body: {bad}")
    return base


def _strongest(w):
    """The four strongest bones of each point."""
    top = np.argsort(-w, axis=1)[:, :4]
    val = np.take_along_axis(w, top, axis=1)
    val = np.where(val > 0.004, val, 0.0)
    out = np.zeros_like(w)
    np.put_along_axis(out, top, val / val.sum(1, keepdims=True), axis=1)
    return out


def _loop_triangles(me):
    me.calc_loop_triangles()
    return me.loop_triangles


def _keep_clear(base, d, tris, form, gap):
    """Take back a tuck where the skin would come through the flat faces of the cloth."""
    depth = np.linalg.norm(d, axis=1)
    u = _covered(form.body, form.body_n, base, tris)
    v, n, gap, keep = form.body[u], form.body_n[u], gap[u], np.ones(len(base))
    who = _peeps(v, n, base, tris, gap)[0]
    fine = np.ones(len(u), dtype=bool)
    fine[who] = False                            # not where it is that close without the tuck
    v, n, gap = v[fine], n[fine], gap[fine]
    for _ in range(10):
        _, miss, face, _ = _peeps(v, n, base + d * keep[:, None], tris, gap)
        if not len(miss) or miss.max() < 1e-4:
            break
        back = np.zeros(len(base))
        np.maximum.at(back, tris[face].ravel(), np.repeat(miss, 3))
        keep = np.clip(keep - 1.4 * back / np.maximum(depth, 1e-5), 0.0, 1.0)
    return d * keep[:, None]


def _groups(foot, rigid):
    """Points of each ornament."""
    i = np.nonzero(rigid)[0]
    if not len(i):
        return []
    _, g = np.unique(np.round(foot[i], 6), axis=0, return_inverse=True)
    g = g.reshape(-1)
    return [i[g == k] for k in range(g.max() + 1)]


def _weights(obj, form, mine, w):
    top = np.argsort(-w, axis=1)[:, :4]
    val = np.take_along_axis(w, top, axis=1)
    for g in obj.vertex_groups:
        g.remove(mine.tolist())
    for i, v in enumerate(mine):
        for b, x in zip(top[i], val[i]):
            if x > 0.0:
                obj.vertex_groups[form.bone_names[b]].add([int(v)], float(x), "REPLACE")


class Unfolded:
    """
    A morphed body for the penetration test of the generator. A morph turns a few faces inside out, at the
    shoulders and at the armpits; points above them would count as below. There the faces around decide.
    Heavy thighs press through each other: what lies on one leg is then inside the other, where nobody sees it.
    """

    def __init__(self, name, verts, faces, rest, middle):
        """middle: on which side of the body each point belongs, 0 away from the thighs."""
        v = np.array([p[:] for p in verts])
        turned = np.cross(v[faces[:, 1]] - v[faces[:, 0]], v[faces[:, 2]] - v[faces[:, 0]])
        self.good = (turned * rest).sum(1) > 0.0
        self.all = BVHTree.FromPolygons(verts, faces.tolist())
        self.rest = BVHTree.FromPolygons(verts, faces[self.good].tolist())
        self.meet = bool((v[:, 0] * middle < -0.002).any())
        self.legs = [BVHTree.FromPolygons(verts, faces[self.good & (s * middle[faces].mean(1) > 0.0)].tolist()) for s in (1, -1)]
        print(f"[Tailoring] {name}: {int((~self.good).sum())} of {len(faces)} body faces are folded over")

    def find_nearest(self, p):
        hit = self.all.find_nearest(p)
        if hit[0] is None:
            return hit
        if self.meet and abs(p[0]) < 0.03 and 0.30 < p[2] < 0.84 and (p - hit[0]).dot(hit[1]) < 0.0:
            for leg in self.legs:
                mine = leg.find_nearest(p)
                if mine[3] < 0.030 and (p - mine[0]).dot(mine[1]) > 0.0:
                    return mine
        if hit[3] > 0.02 and abs((p - hit[0]).dot(hit[1])) < 0.2 * hit[3]:   # far off beside an edge of the cleft
            return hit[0], (p - hit[0]).normalized(), hit[2], hit[3]
        if self.good[hit[2]]:
            return hit
        other = self.rest.find_nearest(p)
        return other if (p - other[0]).dot(other[1]) > (p - hit[0]).dot(hit[1]) else hit


def test_bodies(ref):
    v, faces = np.array([p[:] for p in ref.verts]), np.array(ref.tris)
    rest = np.cross(v[faces[:, 1]] - v[faces[:, 0]], v[faces[:, 2]] - v[faces[:, 0]])
    middle = np.where((v[:, 2] > 0.30) & (v[:, 2] < 0.84) & (abs(v[:, 0]) > 0.002), np.sign(v[:, 0]), 0.0)
    return {name: Unfolded(name, verts, faces, rest, middle) for name, verts in (
        ("body_bvh", ref.verts), ("extreme_bvh", ref.extreme_verts), ("tall_slender_bvh", ref.tall_slender_verts),
        ("athletic_curvy_bvh", ref.athletic_curvy_verts))}
