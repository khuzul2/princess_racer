"""
shoe_lasts.py - Footwear for the garment generator, built the way a shoemaker does it.

Every shoe starts from a last: a smooth closed form around the bare foot and leg, measured from
Princess_Body on each build, with a designed toe box. Upper, sole, heel, straps and ornaments are
then laid on that form, so they follow the foot and keep their distance to the skin by construction.
`fit_garment_to_princess.py` calls `build_shoe()` for the geometry and `rig_shoe()` for the body
morphs. Nothing here reads or changes the skeleton, and nothing runs on import.

Conventions
- Right-foot space: x points away from the other leg, +y to the toes, +z up. The left shoe is built
  from the left foot in the same space and mirrored when its vertices are written.
- On a last, `u` runs around the foot (0 toe, 0.25 outer side, 0.5 heel, 0.75 inner side) and
  `t` runs up (0 sole edge, 1 ankle, 2 top of the shaft).
- The bare foot stands on its toes: the heel is 24 mm off the ground. Heels fill exactly that space,
  so no shoe needs another foot pose.
- The body morphs do not move the foot (z < 0.11), only the leg above it.
"""

import functools
import math

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ANKLE_Z = 0.120          # t = 1: from here the rings of a last are level
UV_METERS = 0.06         # size of one UV unit: fine enough that leather shows no cloth threads up close
MIDLINE_GAP = 0.0036     # smallest distance of any shoe vertex to x = 0
HOLD = "shoe_hold"       # vertex layer: the point of the leg an ornament is fixed to, zero for everything else
CARRIER = "shoe_carrier" # vertex layer: 1 on the shafts and greaves that straps, laces and ornaments lie on
QUIET = "shoe_quiet"     # face layer: 1 on the undersides of rims that stand off, they are drawn without outline

PRIMARY = (0.0, 0.0)
SECONDARY = (1.0, 0.0)
TRIM = (0.0, 1.0)


# =============================================================================
# CURVES
# =============================================================================

def _smoothstep(a, b, x):
    """0 at a, 1 at b, smooth between them; a may be larger than b."""
    s = np.clip((np.asarray(x, dtype=float) - a) / (b - a), 0.0, 1.0)
    return s * s * (3.0 - 2.0 * s)


def _curve(points, x):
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


def _arc(points):
    """Cumulative length along a polyline."""
    p = np.asarray(points, dtype=float)
    return np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])


def _resample(points, n):
    """Polyline with n points at equal distances, or with points at the given fractions of its length."""
    p = np.asarray(points, dtype=float)
    a = _arc(p)
    s = (np.linspace(0.0, 1.0, n) if np.isscalar(n) else np.asarray(n, dtype=float)) * a[-1]
    return np.stack([np.interp(s, a, p[:, k]) for k in range(p.shape[1])], axis=1)


def _spline(points, n):
    """Smooth curve with n points through a few 3D control points (centripetal Catmull-Rom)."""
    p = np.asarray(points, dtype=float)
    if len(p) == 2:
        return _resample(p, n)
    p = np.vstack([2.0 * p[0] - p[1], p, 2.0 * p[-1] - p[-2]])
    out = []
    for i in range(1, len(p) - 2):
        p0, p1, p2, p3 = p[i - 1], p[i], p[i + 1], p[i + 2]
        t1 = max(1e-6, np.linalg.norm(p1 - p0) ** 0.5)
        t2 = t1 + max(1e-6, np.linalg.norm(p2 - p1) ** 0.5)
        t3 = t2 + max(1e-6, np.linalg.norm(p3 - p2) ** 0.5)
        for t in np.linspace(t1, t2, 16, endpoint=False):
            a1 = (t1 - t) / t1 * p0 + t / t1 * p1
            a2 = (t2 - t) / (t2 - t1) * p1 + (t - t1) / (t2 - t1) * p2
            a3 = (t3 - t) / (t3 - t2) * p2 + (t - t2) / (t3 - t2) * p3
            b1 = (t2 - t) / t2 * a1 + t / t2 * a2
            b2 = (t3 - t) / (t3 - t1) * a2 + (t - t1) / (t3 - t1) * a3
            out.append((t2 - t) / (t2 - t1) * b1 + (t - t1) / (t2 - t1) * b2)
    out.append(p[-2])
    return _resample(np.array(out), n)


def _pick_rows(rows, n):
    """
    The n rows of a long band that describe it best: both ends, then again and again the row that lies
    farthest from the flat strips between the rows picked so far.
    """
    way = _arc(rows.mean(1))
    picked = [0, len(rows) - 1]
    while len(picked) < min(n, len(rows)):
        far, best = -1.0, None
        for i, j in zip(picked, picked[1:]):
            if j - i < 2:
                continue
            k = ((way[i + 1:j] - way[i]) / (way[j] - way[i]))[:, None, None]
            off = np.linalg.norm(rows[i + 1:j] - rows[i] * (1.0 - k) - rows[j] * k, axis=2).max(1)
            if off.max() > far:
                far, best = off.max(), i + 1 + int(off.argmax())
        picked = sorted(picked + [best])
    return picked


def _three_steps(line):
    """
    The two inner points that let three straight steps follow a line of points most closely, and how
    far the line still stands off from them.
    """
    way, last, best = _arc(line), len(line) - 1, (9.0, 0, 0)
    for i in range(3, last - 5):
        for j in range(i + 3, last - 2):
            off = 0.0
            for a, b in ((0, i), (i, j), (j, last)):
                k = ((way[a:b + 1] - way[a]) / (way[b] - way[a]))[:, None]
                off = max(off, np.linalg.norm(line[a:b + 1] - line[a] * (1.0 - k) - line[b] * k, axis=1).max())
            best = min(best, (off, i, j))
    return best


def _unit(v):
    v = np.asarray(v, dtype=float)
    n = np.linalg.norm(v, axis=-1, keepdims=True)
    return v / np.maximum(n, 1e-12)


# =============================================================================
# THE BARE LEG
# =============================================================================

def _flats(v, t):
    """Normals of triangles and their heights over the longest side."""
    a, b, c = (v[t[:, k]] for k in range(3))
    n = np.cross(b - a, c - a)
    longest = np.max([np.linalg.norm(e, axis=1) for e in (b - a, c - b, a - c)], axis=0)
    return _unit(n), np.linalg.norm(n, axis=1) / np.maximum(longest, 1e-9)


def _slivers(v, t, n):
    """
    Triangles less than half a millimetre high that stand across the skin. The body has a few of them;
    their own normal says nothing about where the outside is.
    """
    flat, height = _flats(v, t)
    return (height < 0.0005) & ((flat * _unit(n[t].sum(1))).sum(1) < 0.5)


class Leg:
    """One bare leg of Princess_Body in right-foot space."""

    def __init__(self, ref, side):
        self.side = -1 if side < 0 else 1
        verts = np.array([v[:] for v in ref.verts], dtype=float)
        norms = np.array([n[:] for n in ref.normals], dtype=float)
        tris = np.array(ref.tris, dtype=int)
        own = ((verts[tris][:, :, 0] * self.side) > 0.0).all(1) & (verts[tris][:, :, 2] < 0.70).all(1)
        used, inv = np.unique(tris[own], return_inverse=True)
        self.ids = used                      # their vertex numbers in Princess_Body
        self.v = verts[used]
        # The body mesh is split along its seams, with another normal on each side. One normal per place
        # keeps the skin closed when it is moved outwards; a gap would leave a last without its width.
        place = np.unique(np.round(self.v, 5), axis=0, return_inverse=True)[1].ravel()
        joint = np.zeros((place.max() + 1, 3))
        np.add.at(joint, place, _unit(norms[used]))
        self.n = _unit(joint[place])
        self.t = inv.reshape(-1, 3)
        if self.side < 0:
            self.v[:, 0] *= -1.0
            self.n[:, 0] *= -1.0
            self.t = self.t[:, ::-1]
        # Where the mesh bends, its flat faces stay behind the vertices that are moved outwards. `reach`
        # is how much further a vertex has to go for the faces around it to keep their distance.
        t = self.t[~_slivers(self.v, self.t, self.n)]
        lean = np.ones(len(joint))
        np.minimum.at(lean, place[t], (self.n[t] * _flats(self.v, t)[0][:, None]).sum(2))
        self.reach = 1.0 / np.clip(lean, 0.75, 1.0)[place]
        self.bvh = BVHTree.FromPolygons([Vector(p) for p in self.v], self.t.tolist())

    def section(self, verts, g):
        """Line segments (K, 2, 3) where the surface crosses g = 0."""
        gt = g[self.t]
        pos = gt > 0.0
        cnt = pos.sum(1)
        hit = np.nonzero((cnt == 1) | (cnt == 2))[0]
        if len(hit) == 0:
            return np.zeros((0, 2, 3))
        odd = np.where(cnt[hit] == 1, pos[hit].argmax(1), (~pos[hit]).argmax(1))
        ends = []
        a, ga = self.t[hit, odd], gt[hit, odd]
        for step in (1, 2):
            b, gb = self.t[hit, (odd + step) % 3], gt[hit, (odd + step) % 3]
            w = (ga / (ga - gb))[:, None]
            ends.append(verts[a] + (verts[b] - verts[a]) * w)
        return np.stack(ends, axis=1)


def _envelope(seg, ys):
    """Smallest and largest x of a section at every y, NaN where it has no point."""
    y0, y1 = seg[:, 0, 1][:, None], seg[:, 1, 1][:, None]
    x0, x1 = seg[:, 0, 0][:, None], seg[:, 1, 0][:, None]
    inside = (np.minimum(y0, y1) <= ys) & (np.maximum(y0, y1) >= ys)
    dy = np.where(np.abs(y1 - y0) < 1e-9, 1e-9, y1 - y0)
    x = x0 + (x1 - x0) * np.clip((ys - y0) / dy, 0.0, 1.0)
    lo = np.where(inside, x, np.inf).min(0) if len(seg) else np.full(len(ys), np.inf)
    hi = np.where(inside, x, -np.inf).max(0) if len(seg) else np.full(len(ys), -np.inf)
    return np.where(np.isfinite(lo), lo, np.nan), np.where(np.isfinite(hi), hi, np.nan)


# =============================================================================
# THE LAST
# =============================================================================

# Toe boxes. tip: (x, y, z) of the foremost point. top: (y, z) along the upper side from the tip to
# where the foot takes over. plan: exponents of the outline seen from above; lower is more pointed.
TOES = {
    "round": {
        "tip": (0.0425, 0.1350, 0.0115), "plan": (2.1, 2.0),
        "top": [(0.1335, 0.0168), (0.1285, 0.0212), (0.1190, 0.0247), (0.1070, 0.0275), (0.0950, 0.0304)],
    },
    "almond": {
        "tip": (0.0415, 0.1395, 0.0098), "plan": (1.80, 1.62),
        "top": [(0.1380, 0.0145), (0.1328, 0.0187), (0.1230, 0.0224), (0.1110, 0.0257), (0.0985, 0.0292)],
    },
    "pointed": {
        "tip": (0.0405, 0.1490, 0.0096), "plan": (1.62, 1.36),
        "top": [(0.1470, 0.0136), (0.1405, 0.0172), (0.1295, 0.0213), (0.1160, 0.0254), (0.1010, 0.0296)],
    },
    "bare": {            # no toe box: the skin itself, for straps
        "tip": (0.0400, 0.1255, 0.0105), "plan": (2.0, 1.9), "wide": 0.80, "heel": False,
        "top": [(0.1250, 0.0150), (0.1215, 0.0192), (0.1130, 0.0205), (0.1000, 0.0245), (0.0900, 0.0262)],
    },
    "open": {            # sole of a sandal, just longer than the toes
        "tip": (0.0405, 0.1275, 0.0085), "plan": (2.1, 1.9),
        "top": [(0.1262, 0.0170), (0.1220, 0.0215), (0.1140, 0.0245), (0.1030, 0.0275), (0.0920, 0.0300)],
    },
}

TOE_FROM_Y = 0.078       # the outline of the toe box starts here, over the ball of the foot
HEEL_LENGTH = 0.030      # length of the round end of the heel, seen from above


class Form:
    """Closed rings of points p[row][column] with a smooth outward normal at each."""

    def __init__(self, p):
        self.p = np.asarray(p, dtype=float)
        self._finish()

    def _finish(self):
        p = self.p
        du = np.roll(p, -1, 1) - np.roll(p, 1, 1)
        dv = np.empty_like(p)
        dv[1:-1] = p[2:] - p[:-2]
        dv[0], dv[-1] = p[1] - p[0], p[-1] - p[-2]
        self.nrm = _unit(np.cross(dv, du))
        rows, n = p.shape[:2]
        quads = []
        for r in range(rows - 1):
            for c in range(n):
                d = (c + 1) % n
                quads.append((r * n + c, (r + 1) * n + c, (r + 1) * n + d, r * n + d))
        self.bvh = BVHTree.FromPolygons([Vector(q) for q in p.reshape(-1, 3)], quads)

    def project(self, p):
        """Nearest point of the form and its smooth outward normal."""
        n = self.p.shape[1]
        loc, _, face, _ = self.bvh.find_nearest(Vector(p))
        r, c = divmod(face, n)
        d = (c + 1) % n
        ids = [(r, c), (r + 1, c), (r + 1, d), (r, d)]
        loc = np.array(loc)
        w = np.array([1.0 / (np.linalg.norm(self.p[i] - loc) + 1e-5) for i in ids])
        return loc, _unit(sum(self.nrm[i] * k for i, k in zip(ids, w)))


class Last(Form):
    """
    Smooth form around one foot and leg.

    gap_foot, gap_shaft: distance to the skin at the foot and on the leg.
    feather: height of the edge between upper and sole above the underside of the foot, or a curve
        of (y, height) points.
    toe_z: extra height of the toe box, for thick rubber or platform soles. It runs out on the instep.
    bridge: rows over which the form spans hollows, so that boots do not show the ankle bones.
    """

    N = 128              # points around
    FOOT_ROWS = 73

    def __init__(self, leg, toe="round", gap_foot=0.0032, gap_shaft=0.0068, z_top=0.20,
                 feather=0.0030, toe_z=0.0, toe_spring=0.0030, slouch=0.0, dome=2.2, bridge=0.0):
        self.leg = leg
        self.z_top = z_top
        self.bridge = bridge
        self._spread = None
        self.feather = [(-0.09, feather), (0.16, feather)] if np.isscalar(feather) else feather
        self.toe_spring = toe_spring
        toe_def = TOES[toe]
        self.tip = np.array(toe_def["tip"]) + np.array((0.0, 0.0, toe_z * 0.55))
        self.toe_z = toe_z
        self.toe_top = [(y, z + toe_z) for y, z in toe_def["top"]]
        self.plan = toe_def["plan"]
        self.wide = toe_def.get("wide", 1.0)
        self.round_heel = toe_def.get("heel", True)
        self.dome = dome

        gap = gap_foot + (gap_shaft - gap_foot) * _smoothstep(0.060, 0.150, leg.v[:, 2])
        if slouch > 0.0:
            gap = gap + slouch * np.exp(-((leg.v[:, 2] - 0.115) / 0.030) ** 2)
        self.skin = leg.v + leg.n * (gap * leg.reach)[:, None]
        self._measure_profiles()
        self._loft()

    # -- side view -----------------------------------------------------------

    def _measure_profiles(self):
        leg, skin = self.leg, self.skin
        # underside of the bare foot, measured at a few places so that the sole gets a clean sweep
        self._under = [
            (y, float(np.median([leg.section(leg.v, leg.v[:, 1] - y - d)[:, :, 2].min() for d in (-0.004, 0.0, 0.004)])))
            for y in (-0.045, -0.015, 0.006, 0.024, 0.042, 0.062, 0.080)
        ]
        self._under = [(-0.085, self._under[0][1] + 0.0016)] + self._under + [(0.155, self._under[-1][1])]

        # upper line of the foot, x of its ridge, and front and back line of the leg
        def crest(axis, value, other, sign, below=None):
            seg = leg.section(skin, skin[:, axis] - value).reshape(-1, 3)
            if below is not None:
                seg = seg[seg[:, 2] < below]
            q = seg[:, other] * sign
            w = np.exp((q - q.max()) / 0.0015)
            return q.max() * sign, float((seg[:, 0] * w).sum() / w.sum())

        ridge = [(y,) + crest(1, y, 2, 1.0, 0.45) for y in np.arange(0.120, 0.0405, -0.004)]
        zs = np.concatenate([np.arange(0.070, 0.20, 0.006), np.arange(0.20, self.z_top + 0.045, 0.012)])
        front = [(z,) + crest(2, z, 1, 1.0) for z in zs]
        zs_b = np.concatenate([np.arange(0.036, 0.20, 0.006), np.arange(0.20, self.z_top + 0.045, 0.012)])
        back = [(z,) + crest(2, z, 1, -1.0) for z in zs_b]
        self._ridge = sorted((y, z) for y, z, _ in ridge)
        self._front = [(z, y) for z, y, _ in front]

        # front line: nose, toe box, instep, shin
        tip = self.tip
        nose = [(tip[1] - 0.0016, self.feather_z(tip[1])), (tip[1], tip[2])]
        body = [(y, z + self.toe_z * float(_smoothstep(0.036, 0.095, y))) for y, z, _ in ridge if y < self.toe_top[-1][0] - 0.012]
        body += [(y, z) for z, y, _ in front]
        line = _spline(nose + self.toe_top + body[:3], 80)
        line = np.vstack([line, body[3:]])
        n = max(120, int(_arc(line)[-1] / 0.0016))
        line = _resample(line, n)
        soft = (0.05 + 0.95 * _smoothstep(0.126, 0.096, line[1:-1, 0]))[:, None]
        for k in range(60 if self.bridge <= 0.0 else 160):
            line[1:-1] += soft * (0.25 * line[:-2] - 0.5 * line[1:-1] + 0.25 * line[2:])
            if k % 6 == 5 or k > 50:
                self._keep_front(line, 0.0002)
        a = _arc(line)
        self._front_line, self._front_arc = line, a

        # back line: heel cup and calf
        b = [(self._heel_foot_y(z, back), z) for z in np.arange(self.feather_z(-0.077), 0.046, 0.004)]
        b += [(y - 0.0002, z) for z, y, _ in back if z > 0.0465]
        b = _resample(b, max(100, int(_arc(b)[-1] / 0.0016)))
        for _ in range(40):
            b[1:-1] = 0.25 * b[:-2] + 0.5 * b[1:-1] + 0.25 * b[2:]
        self._back_line, self._back_arc = b, _arc(b)

        # x of the crest lines
        cy = [(tip[1], tip[0]), (0.120, tip[0] + 0.0012), (0.100, 0.0448), (0.080, 0.0464)]
        cy += [(y, x) for y, _, x in ridge if y < 0.066]
        self._ridge_x = cy
        self._front_x = [(z, x) for z, _, x in front]
        self._back_x = [(0.024, back[1][2])] + [(z, x) for z, _, x in back]

    def _heel_foot_y(self, z, back):
        y_cup = min(y for zz, y, _ in back if zz < 0.06)
        return y_cup + 0.0016 * ((0.048 - z) / 0.02) ** 2 - 0.0002

    def _keep_front(self, line, eps):
        """Lift a front line out of the measured foot and shin."""
        foot = (line[:, 0] < 0.1185) & (line[:, 0] > 0.046)
        line[foot, 1] = np.maximum(line[foot, 1], _curve(self._ridge, line[foot, 0]) + eps)
        shin = (line[:, 0] <= 0.046) & (line[:, 1] > 0.072)
        line[shin, 0] = np.maximum(line[shin, 0], _curve(self._front, line[shin, 1]) + eps)

    def under(self, y):
        """Height of the bare foot's underside."""
        return _curve(self._under, y)

    def feather_z(self, y):
        """Height of the edge between upper and sole."""
        y = np.asarray(y, dtype=float)
        tip = self.tip[1]
        spring = self.toe_spring * np.clip((y - 0.090) / (tip - 0.090), 0.0, 1.2) ** 2
        return self.under(y) + _curve(self.feather, y) + 0.0010 * _smoothstep(-0.02, -0.06, y) + spring

    def front_at(self, arc):
        return np.array([np.interp(arc, self._front_arc, self._front_line[:, k]) for k in (0, 1)])

    def back_at(self, arc):
        return np.array([np.interp(arc, self._back_arc, self._back_line[:, k]) for k in (0, 1)])

    # -- rings ---------------------------------------------------------------

    def _loft(self):
        n = self.N
        phi = np.arange(n) * 2.0 * np.pi / n
        s = 0.5 * (1.0 - np.cos(phi))
        sn = np.sin(phi)
        away = np.maximum(np.abs(sn), 1e-6)

        up = np.nonzero(self._front_line[:, 1] >= ANKLE_Z)[0][0]
        fa = self._front_arc[up]
        ba = self._back_arc[np.nonzero(self._back_line[:, 1] >= ANKLE_Z)[0][0]]
        self.t = np.linspace(0.0, 1.0, self.FOOT_ROWS)
        n_leg = max(4, int(math.ceil((self.z_top - ANKLE_Z) / 0.006)))
        self.t = np.concatenate([self.t, np.linspace(1.0, 2.0, n_leg + 1)[1:]])
        f_y0, b_y0 = self._front_line[0, 0], self._back_line[0, 0]
        chord0 = np.polyfit([b_y0, f_y0], [self.feather_z(b_y0), self.feather_z(f_y0)], 1)

        rows = len(self.t)
        y_grid, z_grid = np.zeros((rows, n)), np.zeros((rows, n))
        c_grid = np.zeros((rows, n))
        need = np.full((rows, n), np.nan)
        plan = np.full((rows, n), np.nan)
        skin = self.skin
        for r, t in enumerate(self.t):
            if t <= 1.0:
                f, b = self.front_at(t * fa), self.back_at(t * ba)
                beta = max(0.0, 1.0 - t / 0.42) ** 2
                slope = (f[1] - b[1]) / (f[0] - b[0])

                def level(y, b=b, slope=slope, beta=beta):
                    y = np.clip(y, b_y0, f_y0)
                    return b[1] + slope * (y - b[0]) + beta * (self.feather_z(y) - np.polyval(chord0, y))
                cf = float(_curve(self._ridge_x, f[0])) if f[0] > 0.046 else float(_curve(self._front_x, f[1]))
                if 0.030 < f[0] <= 0.060:
                    w = float(_smoothstep(0.030, 0.060, f[0]))
                    cf = w * float(_curve(self._ridge_x, f[0])) + (1.0 - w) * float(_curve(self._front_x, max(0.070, f[1])))
            else:
                z = ANKLE_Z + (self.z_top - ANKLE_Z) * (t - 1.0)
                f = np.array([np.interp(z, self._front_line[up:, 1], self._front_line[up:, 0]), z])
                b = np.array([np.interp(z, self._back_line[:, 1], self._back_line[:, 0]), z])

                def level(y, z=z):
                    return np.full_like(np.asarray(y, dtype=float), z)
                cf = float(_curve(self._front_x, z))
            cb = float(_curve(self._back_x, b[1]))
            y = f[0] + (b[0] - f[0]) * s
            z = level(y)
            z[0], z[n // 2] = f[1], b[1]
            c = cf + (cb - cf) * s
            y_grid[r], z_grid[r], c_grid[r] = y, z, c

            seg = self.leg.section(skin, skin[:, 2] - level(skin[:, 1]))
            lo, hi = _envelope(seg, y)
            x_need = np.where(sn >= 0.0, hi - c, c - lo)
            ok = np.isfinite(x_need) & (x_need > 0.0) & (np.abs(sn) > 0.11)
            need[r, ok] = x_need[ok] / away[ok]
            plan[r] = np.fmax(self._toe_width(f, y, z, c, sn), self._heel_width(b, y)) / away

        base = np.fmax(need, plan)
        idx = np.arange(n)
        for r in range(rows):
            good = np.nonzero(np.isfinite(base[r]) & (np.abs(sn) > 0.11))[0]
            base[r] = np.interp(idx, np.concatenate([good - n, good, good + n]), np.tile(base[r, good], 3))
        if self.bridge > 0.0:
            wide = np.where(np.isfinite(base), base, 0.0)
            k = int(round(self.bridge / 0.0013))
            grow = np.max([np.roll(np.pad(wide, ((k, k), (0, 0)), "edge"), d, 0)[k:-k] for d in range(-k, k + 1)], axis=0)
            shut = np.min([np.roll(np.pad(grow, ((k, k), (0, 0)), "edge"), d, 0)[k:-k] for d in range(-k, k + 1)], axis=0)
            mix = _smoothstep(0.45, 0.65, self.t)[:, None]
            base = base * (1.0 - mix) + shut * mix
        h = base.copy()
        floor = np.where(np.isfinite(need), need, 0.0)
        for k in range(26):
            h = 0.5 * h + 0.25 * (np.roll(h, 1, 1) + np.roll(h, -1, 1))
            pad = np.vstack([2.0 * h[0] - h[1], h, 2.0 * h[-1] - h[-2]])
            h = 0.5 * h + 0.25 * (pad[:-2] + pad[2:])
            if k < 24:
                h = np.maximum(h, floor)
        self.p = np.stack([c_grid + h * sn, y_grid, z_grid], axis=2)
        self._finish()

    def _toe_width(self, f, y, z, c, sn):
        """Half width of the designed toe box at the points of one ring, NaN behind the ball."""
        _, tip_y, tip_z = self.tip
        a, b = self.plan
        shift = max(0.0, tip_y - f[0]) if f[1] <= tip_z else 0.0
        ye = y + shift
        tau = np.clip((ye - TOE_FROM_Y) / (tip_y - TOE_FROM_Y), 0.0, 1.0)
        outline = (1.0 - tau ** a) ** (1.0 / b)
        c_plan = _curve(self._ridge_x, np.maximum(y, 0.046))
        w = np.where(sn >= 0.0, 0.0418, 0.0346) * outline * self.wide
        top = _curve([(p[0], p[1]) for p in self._front_line[::-1] if p[1] >= tip_z and p[0] > 0.030], y)
        rise = np.clip((z - tip_z) / np.maximum(top - tip_z, 1e-5), 0.0, 1.0)
        w = w * (1.0 - rise ** self.dome) ** (1.0 / self.dome)
        under = np.clip((tip_z - z) / 0.012, 0.0, 1.0)
        w = w * (1.0 - 0.10 * under ** 2)
        w = w * (0.45 + 0.55 * _smoothstep(0.060, 0.082, y))
        out = np.where(sn >= 0.0, c_plan + w - c, c - (c_plan - w))
        return np.where(y > 0.060, np.maximum(out, 0.0), np.nan)

    def _heel_width(self, back, y):
        """
        Half width of the round heel at the points of one ring that starts at `back`, NaN in front of it
        and above the heel cup. The foot curves in under the cup, so near the sole its own section begins
        further in front, and a last that only followed it would end in a point.
        """
        if not self.round_heel or back[1] > 0.060:
            return np.full(len(y), np.nan)
        way = (y - back[0]) / HEEL_LENGTH
        wide = 0.0250 + 0.0020 * float(_smoothstep(0.028, 0.046, back[1]))
        return np.where(way < 1.0, wide * np.sqrt(np.clip(way * (2.0 - way), 0.0, 1.0)), np.nan)

    # -- lookups -------------------------------------------------------------

    def topline(self, front_y, line, inner=0.0):
        """
        Edge of an upper as a function u -> t: where the form meets a smooth line drawn on its side view.
        The line starts on the instep at front_y and runs through the (y, z) points to the back of the
        heel. On the inner side of the foot it lies `inner` metres higher.
        """
        y0, z0 = self.at(0.0, self.t_at_front(front_y))[0][1:]
        u = np.linspace(0.0, 1.0, 129)
        t = np.linspace(0.02, self.t[-1], 400)
        p = self.at(u[:, None], t[None, :])[0]
        over = p[:, :, 2] - _curve(list(line) + [(y0, z0)], p[:, :, 1])
        over -= inner * np.sin(math.pi * np.clip(2.0 * u - 1.0, 0.0, 1.0))[:, None]
        k = np.clip((over > 0.0).argmax(1), 1, len(t) - 1)
        a, b = over[np.arange(129), k - 1], over[np.arange(129), k]
        edge = t[k - 1] + (t[k] - t[k - 1]) * np.clip(-a / (b - a), 0.0, 1.0)
        for _ in range(3):
            edge = 0.25 * (np.roll(edge[:-1], 1)[np.arange(129) % 128] + np.roll(edge[:-1], -1)[np.arange(129) % 128]) + 0.5 * edge
        return lambda x: float(np.interp(x % 1.0, u, edge))

    def columns(self, n, t=0.0):
        """
        n places around the foot for a ring at height t, the same on the outer and the inner side. At
        the sole they stand closer where its outline turns more, up the leg they are evenly spread.
        """
        if self._spread is None:
            half = np.linspace(0.0, 0.5, 241)
            need = np.zeros(240)
            for s in (1.0, -1.0):
                p = self.at(s * half, 0.0)[0]
                p[:, 2] = self.under(p[:, 1]) * _smoothstep(0.070, 0.024, p[:, 1])
                step = np.diff(p, axis=0)
                course = _unit(step)
                turn = np.arccos(np.clip((course[1:] * course[:-1]).sum(1), -1.0, 1.0))
                turn = np.convolve(np.pad(turn, (10, 11), "edge"), np.full(21, 1.0 / 21.0), "valid")
                need += np.sqrt(turn * np.linalg.norm(step, axis=1))
            need = need / need.sum() + 0.40 / 240.0
            self._spread = half, np.concatenate([[0.0], np.cumsum(need)]) / need.sum()
        half, share = self._spread
        k = np.linspace(0.0, 1.0, n // 2 + 1)
        w = float(_smoothstep(0.15, 0.80, t))
        u = np.interp(k, share, half) * (1.0 - w) + (0.5 * k - 0.012 * np.sin(2.0 * math.pi * k)) * w
        return np.concatenate([u, 1.0 - u[-2:0:-1]])

    def across(self, t, d):
        """u of the place d metres to the outer side of the front line at height t."""
        u = np.linspace(0.0, 0.25, 60)
        return float(np.interp(d, _arc(self.at(u, t)[0]), u))

    def path(self, points, n):
        """Smooth line over the form through (u, t) points."""
        uu = _spline([(u, t, 0.0) for u, t in points], n)
        return self.at(uu[:, 0], uu[:, 1])[0]

    def at(self, u, t):
        """Points and outward normals of the form at (u, t); u wraps around."""
        u, t = np.broadcast_arrays(np.asarray(u, dtype=float), np.asarray(t, dtype=float))
        fu = (u % 1.0) * self.N
        i0 = np.floor(fu).astype(int) % self.N
        i1 = (i0 + 1) % self.N
        wu = (fu - np.floor(fu))[..., None]
        tt = np.clip(t, self.t[0], self.t[-1])
        r0 = np.clip(np.searchsorted(self.t, tt, side="right") - 1, 0, len(self.t) - 2)
        wt = ((tt - self.t[r0]) / (self.t[r0 + 1] - self.t[r0]))[..., None]

        def pick(g):
            return (g[r0, i0] * (1 - wu) + g[r0, i1] * wu) * (1 - wt) + (g[r0 + 1, i0] * (1 - wu) + g[r0 + 1, i1] * wu) * wt
        return pick(self.p), _unit(pick(self.nrm))

    def leg_t(self, z):
        """t of a level ring on the leg."""
        return 1.0 + (z - ANKLE_Z) / (self.z_top - ANKLE_Z)

    def t_at_z(self, u, z):
        """t of the height z on the line u."""
        line = self.at(np.full(len(self.t), u), self.t)[0][:, 2]
        return float(np.interp(z, np.maximum.accumulate(line), self.t))

    def t_at_front(self, y):
        """t of the point y on the upper line of the foot."""
        m = self.FOOT_ROWS
        line = self.at(np.zeros(m), self.t[:m])[0][:, 1]
        k = int(line.argmax())
        return float(np.interp(-y, -line[k:], self.t[k:m]))

    def over(self, y, n, low=-9.0, high=189.0, z=0.010):
        """
        Path of n points over the foot from the outer to the inner sole edge, or with points at the
        given fractions of it. y is a number or a function of the fraction along the path.
        """
        out = []
        for f in np.linspace(0.0, 1.0, 72):
            a = math.radians(low + (high - low) * f)
            yy = y(f) if callable(y) else y
            hit, _, _, _ = self.bvh.ray_cast(Vector((float(_curve(self._ridge_x, max(yy, 0.046))), yy, z)), Vector((math.cos(a), 0.0, math.sin(a))), 0.2)
            if hit is not None:
                out.append(tuple(hit))
        return _resample(out, n)

    def below(self, x, y):
        """Point of the form straight below (x, y), x measured from the crest line of the foot."""
        hit, _, _, _ = self.bvh.ray_cast(Vector((float(_curve(self._ridge_x, y)) + x, y, 0.30)), Vector((0.0, 0.0, -1.0)))
        return np.array(hit)


# =============================================================================
# PARTS
# =============================================================================

def _span(n):
    return np.arange(n) / float(n)


def _noise(i, j=0):
    """Repeatable noise in -1..1."""
    v = math.sin(i * 127.1 + j * 311.7 + 74.7) * 43758.5453
    return 2.0 * (v - math.floor(v)) - 1.0


def _ornament(build):
    """
    Marks a part that keeps its shape: all of it follows the point `at` of the leg, its first argument,
    in body morphs and in poses. A part made of others passes its own point on to them.
    """
    @functools.wraps(build)
    def wrapped(self, at, *args, **kwargs):
        outermost = self._hold is None
        if outermost:
            self._hold = Vector((float(at[0]) * self.side, float(at[1]), float(at[2])))
        build(self, np.asarray(at, dtype=float), *args, **kwargs)
        if outermost:
            self._hold = None
    return wrapped


class Kit:
    """Writes the parts of one shoe into the garment builder's mesh."""

    def __init__(self, gb, last, uv=UV_METERS, plain=None):
        """uv: metres per UV unit. plain: a palette entry whose parts stay clear of the brocade's gold bands."""
        self.gb, self.bm, self.last, self.uv, self.plain = gb, gb.bm, last, uv, plain
        self.base = last                     # what straps and plates lie on; the upper once it is built
        self._upper, self._cover = [], []    # vertices of the upper, and of the sheets laid over it
        self.side = last.leg.side
        gb.has_unilateral_sides = True
        layers = self.bm.verts.layers
        self.hold_layer = layers.float_vector.get(HOLD) or layers.float_vector.new(HOLD)
        self.carrier_layer = layers.int.get(CARRIER) or layers.int.new(CARRIER)
        sheets = self.bm.faces.layers.int
        self.quiet_layer = sheets.get(QUIET) or sheets.new(QUIET)
        self._hold = None

    def _seat(self, p, n, out):
        """Points `out` above the built upper, or above the last where there is no upper next to them."""
        lift = np.zeros(len(p))
        for i in range(len(p)):
            d = self.base.project(p[i])[0] - p[i]
            if np.dot(d, d) < 0.0045 ** 2:
                lift[i] = np.dot(d, n[i])
        return p + n * (lift + out)[:, None]

    # -- mesh ----------------------------------------------------------------

    def _vert(self, p):
        v = self.bm.verts.new((max(float(p[0]), MIDLINE_GAP) * self.side, float(p[1]), float(p[2])))
        v[self.gb.side_tag] = self.side
        if self._hold is not None:
            v[self.hold_layer] = self._hold
        return v

    def _face(self, verts, uvs, mat, pal):
        if self.side < 0:
            verts, uvs = verts[::-1], uvs[::-1]
        if len(set(verts)) < 3:
            return None
        f = self.bm.faces.new(verts)
        f.material_index = self.gb.mat_idx(mat)
        f.smooth = True
        for loop, uv in zip(f.loops, uvs):
            loop[self.gb.uv0].uv = (float(uv[0]), min(float(uv[1]), 0.0))
            loop[self.gb.uv1].uv = pal
        return f

    def grid(self, p, pal=PRIMARY, mat="mat_cloth", closed=False, uv=None,
             sharp_rows=(), sharp_cols=(), pole_first=False, pole_last=False, split=None, quiet=False):
        """
        Quads over points p[row][col]; the outside is where row direction x column direction points.
        pal is one palette entry or a function (row, col) -> entry. Sharp rows and columns keep a
        hard edge. A pole collapses the first or last row into one vertex. split(row, col) cuts a
        quad into two triangles: true along the diagonal from its first corner, false along the other.
        None leaves it whole: the export then takes the first one on the right foot and the other one
        on the left foot, whose corners run backwards.
        quiet: the quads between the first two rows get no outline.
        """
        p = np.asarray(p, dtype=float)
        rows, cols = p.shape[:2]
        if uv is None:
            uv = sheet_uv(p, closed, self.uv)
        vs = []
        for r in range(rows):
            if (r == 0 and pole_first) or (r == rows - 1 and pole_last):
                vs.append([self._vert(p[r].mean(0))] * cols)
            else:
                vs.append([self._vert(q) for q in p[r]])
        steps = cols if closed else cols - 1
        for r in range(rows - 1):
            for c in range(steps):
                d = (c + 1) % cols
                quad = [vs[r][c], vs[r + 1][c], vs[r + 1][d], vs[r][d]]
                quv = [uv[r][c], uv[r + 1][c], uv[r + 1][c + 1], uv[r][c + 1]]
                keep = [i for i in range(4) if quad[i] is not quad[i - 1]]
                tone = pal(r, c) if callable(pal) else pal
                if tone == self.plain:       # the bands lie at v 0.02-0.15 and 0.78-0.97 of every unit
                    high, low = max(q[1] for q in quv), min(q[1] for q in quv)
                    fit = min(1.0, 0.59 / max(high - low, 1e-6))
                    quv = [(q[0], (q[1] - high) * fit - 0.17) for q in quv]
                parts = [keep]
                first = split(r, c) if split is not None and len(keep) == 4 else None
                if first is not None:
                    parts = [(0, 1, 2), (0, 2, 3)] if first else [(0, 1, 3), (1, 2, 3)]
                for part in parts:
                    f = self._face([quad[i] for i in part], [quv[i] for i in part], mat, tone)
                    if quiet and r == 0 and f is not None:
                        f[self.quiet_layer] = 1
        for r in sharp_rows:
            for c in range(steps):
                self._sharp(vs[r][c], vs[r][(c + 1) % cols])
        for c in sharp_cols:
            for r in range(rows - 1):
                self._sharp(vs[r][c % cols], vs[r + 1][c % cols])
        return vs

    def _sharp(self, a, b):
        e = self.bm.edges.get((a, b)) if a is not b else None
        if e is not None:
            e.smooth = False

    def cap(self, ring, points, pal, mat="mat_cloth", up=False):
        """Close a ring that is symmetrical front to back with a ladder of quads."""
        n = len(ring)
        half = n // 2
        uv = [(q[0] / self.uv, -0.2 - q[1] / self.uv) for q in points]
        if pal == self.plain:                # between the gold bands, see grid(), with the pattern turned a quarter
            x0, x1 = min(q[0] for q in points), max(q[0] for q in points)
            fit = min(1.0 / self.uv, 0.59 / (x1 - x0))
            uv = [(q[1] * fit, -0.465 + (q[0] - 0.5 * (x0 + x1)) * fit) for q in points]
        for j in range(half):
            ids = [j, j + 1, n - j - 1, (n - j) % n]
            ids = [k for i, k in enumerate(ids) if k not in ids[:i]]
            if up:
                ids = ids[::-1]
            self._face([ring[k] for k in ids], [uv[k] for k in ids], mat, pal)

    # -- upper ---------------------------------------------------------------

    def upper(self, rows, top, cols=32, pal=PRIMARY, mat="mat_cloth", lip=0.0016, lip_pal=None,
              lining=SECONDARY, lining_depth=0.05, tuck=True, sink=0.0):
        """
        Upper from the sole edge to the line top(u). rows are fractions between both. The top edge
        is rolled over by `lip` and runs `lining_depth` down inside. None is for a slanted edge over a
        joint: the upper rows are cut along the shorter diagonals, which follow the bent knee, and the
        lining ends at the last row below the edge and is cut in the same way, so that neither the knee
        nor the lining comes out. sink: how far the top edge lies further in, for leather that ends
        under a plate and would come through it when the foot bends. pal is one palette entry or a
        function (fraction, k), k = 0, 1, 2 ... from the front line to the heel on both sides.
        """
        last = self.last
        high = float(np.mean([top(x) for x in _span(16)]))

        def ring(f):
            u = last.columns(cols, f * high)
            return u, np.array([top(x) for x in u])
        pts, fr = [], []
        for f in rows:
            u, tt = ring(f)
            p, n = last.at(u, tt * f)
            pts.append(p - n * sink if f == rows[-1] else p)
            fr.append(f)
        self.base = Form(pts)
        if tuck:
            p, n = last.at(ring(0.0)[0], 0.0)
            inner = p - n * 0.0016
            inner[:, 2] -= 0.0012
            pts.insert(0, inner)
            fr.insert(0, 0.0)
        body = len(pts) - 1
        if lip > 0.0:
            u, tt = ring(1.0)
            p, n = last.at(u, tt)
            up = _unit(p - last.at(u, tt - 0.02)[0])
            pts.append(p + up * lip * 0.55 - n * lip * 0.42)
            pts.append(p - up * lip * 0.10 - n * lip)
            if lining_depth is None:
                u, tt = ring(rows[-2])
                p, n = last.at(u, tt * rows[-2])
                pts.append(p - n * lip * 1.6)
            else:
                pts.append(last.at(u, np.maximum(tt - lining_depth, 0.02))[0] - n * lip * 1.05)
        lip_pal = lip_pal if lip_pal is not None else (pal(1.0, 0) if callable(pal) else pal)

        def paint(r, c):
            if r >= body + 2:
                return lining
            if r >= body:
                return lip_pal
            return pal(0.5 * (fr[r] + fr[r + 1]), min(c, cols - 1 - c)) if callable(pal) else pal

        level = [float(np.mean(q[:, 2])) for q in pts]

        def cut(r, c):
            if level[r] > 0.065 and level[r + 1] < 0.17 and r + 1 < body:
                return c >= cols // 2        # around the ankle all cuts rise towards the front, or skin comes out by the heel
            if lining_depth is not None:
                return None
            if r == body + 2:                # the lining runs downwards: the same diagonal is the other one here
                return not cut(body - 1, c)
            if not body - 3 <= r < body:
                return None
            d = (c + 1) % cols
            return bool(np.linalg.norm(pts[r][c] - pts[r + 1][d]) < np.linalg.norm(pts[r + 1][c] - pts[r][d]))
        self._upper = self.grid(pts, pal=paint, mat=mat, closed=True, split=cut)
        self._carry(self._upper[1 if tuck else 0:body + 1])

    def form(self, vs):
        """Form of a closed sheet that was built before, for ornaments that lie on it."""
        return Form([[(v.co.x * self.side, v.co.y, v.co.z) for v in row] for row in vs])

    def _carry(self, rows):
        for row in rows:
            for v in row:
                v[self.carrier_layer] = 1

    def settle(self, depth=0.0018):
        """Lower the foot part of the upper wherever plates or caps cover it, so that it never shows through."""
        points, quads = [], []
        for vs in self._cover:
            for a, b in zip(vs, vs[1:]):
                for k in range(len(a) - 1):
                    quads.append(range(len(points), len(points) + 4))
                    points += [v.co.copy() for v in (a[k], b[k], b[k + 1], a[k + 1])]
        cover = BVHTree.FromPolygons(points, quads)
        flip = Vector((self.side, 1.0, 1.0))
        for v in {v for row in self._upper for v in row if v.co.z < 0.110}:
            n = Vector(self.last.project(v.co * flip)[1]) * flip
            if cover.ray_cast(v.co - n * 0.003, n, 0.015)[0] is not None:
                v.co -= n * depth

    def shell(self, rows, u, pal=PRIMARY, mat="mat_cloth", closed=False, sharp_rows=(), sharp_cols=(), carrier=False, quiet=False):
        """
        Sheet that follows the form at a distance. rows: (t, distance) from bottom to top, each a
        number or a function of u. Used for cuffs, plates, toe caps and counters. carrier: ornaments
        lie on it.
        """
        u = np.asarray(u, dtype=float)
        pts = []
        for t, out in rows:
            tt = np.array([t(x) if callable(t) else t for x in u])
            oo = np.array([out(x) if callable(out) else out for x in u])
            pts.append(self._seat(*self.last.at(u, tt), oo))
        vs = self.grid(pts, pal=pal, mat=mat, closed=closed, sharp_rows=sharp_rows, sharp_cols=sharp_cols, quiet=quiet)
        if carrier:
            self._carry(vs)
        return vs

    def toe_cap(self, front_y, reach, rows=(0.0, 0.10, 0.24, 0.44, 0.70, 1.0), n=15, out=0.0010, pal=SECONDARY,
                mat="mat_cloth", peak=0.0, edge=None, sharp_mid=False):
        """
        Cap over the toe box. It ends on the vamp at front_y and meets the sole at u = +-reach;
        peak draws the middle of its edge up into a wing tip. out may be a function of u.
        """
        last = self.last
        u = np.linspace(-reach, reach, n)
        t_front = last.t_at_front(front_y)
        k = np.clip(1.0 - (np.abs(u) / reach), 0.0, 1.0)
        line = 0.006 + t_front * np.sin(0.5 * math.pi * k) ** 0.80 + peak * np.maximum(0.0, k - 0.72) / 0.28
        rise = np.array([out(x) if callable(out) else out for x in u])
        lines = [0.004 + (line - 0.004) * f for f in rows]
        if edge is not None:                 # beside the sole, where the rows close up, halfway to the row before
            lines.insert(-1, np.maximum(line - 0.012, 0.5 * (lines[-2] + line)))
        pts = [self._seat(*last.at(u, t), rise) for t in lines]
        pts[0][:, 2] -= 0.0012 * _smoothstep(0.03, 0.08, np.abs(u))      # behind the tip it reaches into the rim of the sole
        pts.append(self._seat(*last.at(u, line + 0.003), -0.0016))
        m = len(pts)
        self._cover.append(self.grid(pts, pal=lambda r, c: edge if (edge is not None and r >= m - 3) else pal, mat=mat,
                                     sharp_rows=(m - 2,), sharp_cols=(n // 2,) if sharp_mid else ()))

    def lame(self, front, back, out=0.0030, n=13, band=0.0024, pal=PRIMARY, edge=TRIM, mat="mat_metal", closed=0):
        """
        Armour plate across the foot from sole edge to sole edge. front and back give the y of its two
        edges along the way across (0 outer, 1 inner side); the front edge stands off and is gilded,
        less so beside the sole. The rear edge lies under the next plate. If none follows, it is closed,
        and `closed` more rows between both edges let the plate follow the hollow of the instep, and two
        more columns let it follow the foot down to the sole; back may then also be a line on the form.
        """
        way = np.linspace(0.0, 1.0, n)
        if closed:
            way = np.insert(way, [1, n - 1], [0.4 / (n - 1), 1.0 - 0.4 / (n - 1)])
        flat = 1.0 - 0.65 * _smoothstep(0.16, 0.0, np.minimum(way, 1.0 - way))

        def row(p, d):
            hits = [self.last.project(q) for q in p]
            line = self._seat(np.array([h[0] for h in hits]), np.array([h[1] for h in hits]), d * flat)
            line[[0, -1], 2] -= 0.0012       # both ends reach into the rim of the sole
            return line
        rim = self.last.over(front, way)
        rear = self.last.over(back, way) if callable(back) else _resample(back, way)
        rows = [row(rear, 0.0014), row(self.last.over(lambda f: front(f) - band, way), out), row(rim, out), row(rim, 0.0)]
        if closed:
            between = [k / (closed + 1.0) for k in range(1, closed + 1)]
            rows[:1] = [row(rear, -0.0016), row(rear, 0.0026)] + [row(rear + (rim - rear) * k, 0.0024 + (out - 0.0024) * k) for k in between]
        m = len(rows)
        self._cover.append(self.grid(rows, pal=lambda r, c: edge if r >= m - 3 else pal, mat=mat, sharp_rows=((1,) if closed else ()) + (m - 3, m - 2), sharp_cols=(len(way) // 2,)))

    def lacing(self, t_from, t_to, half, crosses, radius=0.0015, pal=TRIM):
        """
        One lace: straight across at the bottom, then up the front in evenly spaced crosses between
        u = -half(t) and +half(t). The end that sets out from the outer side always lies on top.
        """
        last, base = self.last, self.base
        tt = np.linspace(t_from, t_to, 80)
        arc = _arc(last.at(np.zeros(80), tt)[0])
        ts = np.interp(np.linspace(0.0, arc[-1], crosses + 1), arc, tt)
        ends = {s: [last.at(s * (-1.0) ** k * half(ts[k]), ts[k])[0] for k in range(crosses + 1)] for s in (-1.0, 1.0)}
        holes = ends[-1.0][::-1] + ends[1.0]
        path, lift = [], []
        for k, (a, b) in enumerate(zip(holes, holes[1:])):
            line = np.array([base.project(a + (b - a) * f)[0] for f in np.linspace(0.0, 1.0, 25)])
            high = 0.0002 if k <= crosses else 0.0011
            if k == crosses:                 # the straight piece bends once, over the crest of the foot
                off, steps = 0.0, [0, _pick_rows(line[:, None], 3)[1]]
            else:
                off, i, j = _three_steps(line)
                steps = [0, i, j]
            path += [line[i] for i in steps]
            lift += [high] + [high + 0.5 * off] * (len(steps) - 1)
        path, lift = np.array(path + [base.project(holes[-1])[0]]), np.array(lift + [0.0011])

        # one cross-section at every point, at the holes halfway between both directions like a mitre
        step = _unit(np.diff(path, axis=0))
        away = np.vstack([step, step[-1:]])
        t = _unit(away + np.vstack([step[:1], step]))
        n = np.array([base.project(q)[1] for q in path])
        side = _unit(np.cross(n, t)) / np.maximum((t * away).sum(1), 0.65)[:, None]
        rows = np.stack([path - side * math.cos(a) * radius + n * (lift + math.sin(a) * radius)[:, None]
                         for a in np.linspace(-0.12 * math.pi, 1.12 * math.pi, 4)], axis=1)
        turns = [3 * k for k in range(1, crosses + 1)]
        turns += [turns[-1] + 2 + 3 * k for k in range(crosses)]
        vs = self.grid(rows, pal=pal, sharp_rows=[0] + turns + [len(rows) - 1])
        for ring in (vs[0], vs[-1][::-1]):
            self._face(ring, [(0.0, 0.0)] * 4, "mat_cloth", pal)

    def fur(self, t0, t1, out, tiers=((13, 0.34, 0.40), (9, 0.55, 0.78), (10, 0.76, 0.78), (11, 0.94, 0.78)), pal=SECONDARY):
        """
        Shearling cuff: a soft roll under overlapping plump locks that hang down and lean every which
        way. tiers: (number of locks, height of their roots, how far their tips stand off) from the
        lowest row to the top.
        """
        last = self.last
        u = _span(16)
        roll = [last.at(u, t0 + (t1 - t0) * f) for f in (0.02, 0.16, 0.84, 0.98, 0.90)]
        self.grid([p + n * out * k for (p, n), k in zip(roll, (-0.05, 0.66, 0.74, 0.20, -0.35))], pal=pal, closed=True)
        i = 0
        for locks, top, tip in tiers:
            for k in range(locks):
                i += 1
                mid = (k + 0.37 * i % 1.0 * 0.5 + 0.22 * _noise(i, 1)) / locks
                root = top - 0.05 * abs(_noise(i, 5))
                drop = 0.50 + 0.12 * _noise(i, 2)
                lean = 0.60 * _noise(i, 3) / locks
                wide = (1.12 + 0.22 * _noise(i, 4)) / locks
                rows = []
                for f, w, h in ((0.0, 0.62, 0.42), (0.40, 1.00, 1.06), (0.76, 0.66, 0.45 + 0.60 * tip), (1.0, 0.0, tip)):
                    p, n = last.at(mid + lean * f ** 1.8 + wide * w * np.array([-0.5, 0.0, 0.5]), t0 + (t1 - t0) * (root - drop * f))
                    rows.append(p + n * (out * h * np.array([0.55, 1.0, 0.55]))[:, None])
                self.grid(rows[::-1], pal=pal, pole_first=True)

    def by_y(self, points):
        """Function of u that follows the y of the sole edge, for welts of changing width."""
        return lambda u: _curve(points, self.last.at(u, 0.0)[0][:, 1])

    # -- sole and heel -------------------------------------------------------

    def rim(self, u, out):
        """Points of the sole edge moved `out` metres outwards in plan view."""
        u = np.asarray(u, dtype=float)
        p = self.last.at(u, 0.0)[0]
        a, b = self.last.at(u - 0.008, 0.0)[0], self.last.at(u + 0.008, 0.0)[0]
        m = np.stack([a[:, 1] - b[:, 1], b[:, 0] - a[:, 0]], axis=1)
        q = p.copy()
        q[:, :2] += _unit(m) * np.broadcast_to(np.asarray(out, dtype=float), (len(u),))[:, None]
        return q

    def sole_z(self, y, shank=0.0028, floor=-0.0035, spring=0.0055, flat_from=0.070):
        """Underside of a sole that stands on the ball, rises under the arch and carries a heel."""
        y = np.asarray(y, dtype=float)
        tip = self.last.tip[1]
        ground = floor + spring * np.clip((y - 0.098) / (tip - 0.098), 0.0, 1.1) ** 2
        w = _smoothstep(flat_from - 0.046, flat_from, y)
        return (self.last.under(y) - shank) * (1.0 - w) + ground * w

    def sole(self, z, welt=0.0008, bevel=0.0006, cols=32, pal=SECONDARY, bottom=None, mat="mat_cloth",
             bands=(), top_pal=None, footbed=None):
        """
        Sole with a closed underside, and with a closed upper side if a footbed palette is given. z(y)
        is its lower side, welt how far it stands out. bands: (fraction, extra) rows between upper edge
        and underside, for grooves and stripes; pal may be a function of the band index.
        """
        u = self.last.columns(cols)
        out = welt(u) if callable(welt) else np.full(cols, welt)
        inner = self.rim(u, -0.0022)
        inner[:, 2] += 0.0010 if footbed is None else -0.0004
        edge = self.rim(u, out)
        edge[:, 2] += 0.0003
        low = self.rim(u, out - bevel)
        low[:, 2] = z(low[:, 1])
        pts = [low]
        for f, extra in sorted(bands, reverse=True):
            q = self.rim(u, out + extra)
            q[:, 2] = edge[:, 2] + (low[:, 2] - edge[:, 2]) * f
            pts.append(q)
        pts += [edge, inner]
        n_side = len(pts) - 2

        def paint(r, c):
            if r > n_side:
                return top_pal if top_pal is not None else paint(n_side, c)
            return pal(n_side - r) if callable(pal) else pal
        vs = self.grid(pts, pal=paint, mat=mat, closed=True, sharp_rows=(0, len(pts) - 2))
        self.cap(vs[0], low, bottom if bottom is not None else paint(0, 0), mat)
        if footbed is not None:
            self.cap(vs[-1], inner, footbed, mat, up=True)
        self._sole_edge = low
        return vs

    def heel(self, breast_y, tip, back_y, blend, floor=-0.0035, pal=SECONDARY, lift=0.0024, lift_pal=TRIM,
             mat="mat_cloth", inset=0.0009, corner=2.6, rows=(0.0, 0.18, 0.40, 0.65, 1.0), stack=None):
        """
        Heel between the sole and the floor. tip: (half width, depth) at the floor, back_y: rear end of
        the tip. blend(q): 0 = shape of the seat, 1 = shape of the tip, for q from the seat to the floor.
        lift: height of the top piece it stands on. stack(k) -> palette entry of its k-th layer.
        """
        low = self._sole_edge
        back = np.nonzero(low[:, 1] < breast_y - 0.002)[0]
        ends = [low[a] + (low[b] - low[a]) * (breast_y - low[a][1]) / (low[b][1] - low[a][1])
                for a, b in ((back[0] - 1, back[0]), (back[-1] + 1, back[-1]))]
        curve = np.vstack([ends[0], low[back], ends[1]])
        m = len(curve)
        cx = 0.5 * (curve[:, 0].min() + curve[:, 0].max()) + 0.0005
        middle = np.array([cx, 0.5 * (curve[:, 1].min() + breast_y), 0.0])
        curve = curve - _unit((curve - middle) * (1.0, 1.0, 0.0)) * inset
        turn = _arc(curve[:, :2])
        a, b = curve[-1], curve[0]
        seat = np.vstack([curve, [a + (b - a) * f + np.array([0.0, -0.0030 * math.sin(math.pi * f), 0.0]) for f in (0.25, 0.5, 0.75)]])
        w, d = tip
        ang = math.pi * turn / turn[-1]
        ca, sa = np.cos(ang), np.sin(ang)
        e = 2.0 / corner
        foot = np.stack([cx + w * np.sign(ca) * np.abs(ca) ** e, back_y + d * (1.0 - np.abs(sa) ** e)], axis=1)
        a, b = foot[-1], foot[0]
        foot = np.vstack([foot, [a + (b - a) * f + np.array([0.0, -0.0010 * math.sin(math.pi * f)]) for f in (0.25, 0.5, 0.75)]])
        z_seat = seat[:, 2] + 0.0007
        total = float(z_seat.mean() - floor)
        qs = [q * (1.0 - lift / total) for q in rows]
        qs.append(1.0)
        pts = []
        for q in qs:
            k = float(blend(q))
            pts.append(np.column_stack([seat[:, :2] * (1.0 - k) + foot * k, z_seat * (1.0 - q) + floor * q]))
        n = len(pts)

        def paint(r, c):
            if r == 0:
                return lift_pal
            return stack(n - 2 - r) if stack is not None else pal
        pts = pts[::-1]
        vs = self.grid(pts[:2], pal=lift_pal, mat=mat, closed=True, sharp_rows=(0, 1), sharp_cols=(0, m - 1))
        self.grid(pts[1:], pal=(lambda r, c: paint(r + 1, c)), mat=mat, closed=True, sharp_cols=(0, m - 1), sharp_rows=(0,))
        ring = vs[0]
        uv = [(q[0] / self.uv, -0.2 - q[1] / self.uv) for q in pts[0]]
        rear, n = (m - 1) // 2, len(ring)    # from here every other point is in sight: the breast is hollow
        for k in range(1, n - 1):
            ids = [rear, (rear + k) % n, (rear + k + 1) % n]
            self._face([ring[i] for i in ids], [uv[i] for i in ids], mat, lift_pal)

    # -- straps, cords and seams ----------------------------------------------

    def _frames(self, path, closed, surface):
        """Tangent, normal and side direction along a path, normals taken from the surface."""
        p = np.asarray(path, dtype=float)
        if surface is not None:
            hits = [surface.project(q) for q in p]
            p = np.array([h[0] for h in hits])
            n = np.array([h[1] for h in hits])
        else:
            n = None
        if closed:
            t = _unit(np.roll(p, -1, 0) - np.roll(p, 1, 0))
        else:
            t = np.empty_like(p)
            t[1:-1] = p[2:] - p[:-2]
            t[0], t[-1] = p[1] - p[0], p[-1] - p[-2]
            t = _unit(t)
        return p, t, n

    def strap(self, path, width, thick=0.0016, base=-0.0004, crown=0.0003, closed=False, pal=PRIMARY,
              surface=None, lean=None, keep=None):
        """
        Flat band that lies on a surface. width may vary along the path (fraction -> metres).
        lean: extra distance to the surface as a function of the fraction, to bring the ends out to the
        edge of a sole, or to flatten them below the edge of a shoe.
        keep: number of rows to pick from a finely divided path.
        """
        surface = surface or self.base
        p, t, n = self._frames(path, closed, surface)
        m = len(p)
        fr = np.linspace(0.0, 1.0, m)
        ww = np.array([width(f) for f in fr]) if callable(width) else np.full(m, width)
        shape = [(-0.5, base), (-0.46, thick), (0.0, thick + crown), (0.46, thick), (0.5, base)]
        if crown <= 0.0:
            del shape[2]
        k = len(shape)
        rows = []
        for i in range(m):
            b = np.cross(n[i], t[i])
            more = 0.0 if lean is None else float(lean(fr[i]))
            row = []
            for a, h in shape:
                q, nq = surface.project(p[i] + b * a * ww[i])
                row.append(q + nq * max(h + more, base))
            rows.append(row)
        rows = np.array(rows)
        if keep is not None:
            chosen = _pick_rows(rows, keep)
            rows, t, n = rows[chosen], t[chosen], n[chosen]
        if not closed:
            first = rows[0] - t[0] * 0.0004
            final = rows[-1] + t[-1] * 0.0004
            for row, i in ((first, 0), (final, -1)):
                row[1:k - 1] -= n[i] * (thick - base)
            rows = np.concatenate([first[None], rows, final[None]])
        if closed:                           # the sheet closes along the strap, not across it
            across = np.transpose(rows, (1, 0, 2))
            return self.grid(across[::-1], pal=pal, closed=True, uv=sheet_uv(across, True, self.uv)[::-1], sharp_rows=(1, k - 2))
        return self.grid(rows, pal=pal, sharp_cols=(1, k - 2), sharp_rows=(1, len(rows) - 2))

    def bead(self, path, radius, pal=TRIM, lift=0.0, sides=4):
        """Half-round piping on the shoe."""
        p, t, n = self._frames(path, False, self.base)
        ang = np.linspace(-0.12 * math.pi, 1.12 * math.pi, sides + 1)
        rows = np.array([
            [p[i] + np.cross(n[i], t[i]) * (-math.cos(a) * radius) + n[i] * (lift + math.sin(a) * radius) for a in ang]
            for i in range(len(p))
        ])
        return self.grid(rows, pal=pal)

    def cord(self, path, radius, normal, sides=5, pal=TRIM, mat="mat_cloth"):
        """Round cord along free points; `normal` fixes its roll."""
        p, t, _ = self._frames(path, False, None)
        b = _unit(np.cross(np.broadcast_to(np.asarray(normal, dtype=float), p.shape), t))
        n = _unit(np.cross(t, b))
        ang = _span(sides) * 2.0 * math.pi
        rows = np.array([[p[i] + radius * (-math.cos(a) * b[i] + math.sin(a) * n[i]) for a in ang] for i in range(len(p))])
        return self.grid(rows, pal=pal, mat=mat, closed=True)

    # -- metalwork and ornaments ---------------------------------------------

    @_ornament
    def buckle(self, at, along, w, h, bar=0.0020, thick=0.0020, lift=0.0014, corner=0.34, pal=TRIM, mat="mat_metal",
               surface=None, prong=True, points=12):
        """Rounded frame buckle that bends with the surface. w runs along the strap, h across it."""
        surface = surface or self.base
        c, n = surface.project(at)
        x = _unit(np.asarray(along, dtype=float) - n * np.dot(along, n))
        y = np.cross(n, x)

        def lay(a, b, height):
            q, nq = surface.project(c + x * a + y * b)
            return q + (nq * 0.35 + n * 0.65) * (lift + height)
        ang = (_span(points) + 0.5 / points) * 2.0 * math.pi
        e = corner * 2.0
        ring = np.stack([np.sign(np.cos(ang)) * np.abs(np.cos(ang)) ** e, -np.sign(np.sin(ang)) * np.abs(np.sin(ang)) ** e], axis=1)
        rows = []
        for d, height in ((0.0, -0.0012), (0.0, thick * 0.62), (bar * 0.5, thick), (bar, thick * 0.62), (bar, -0.0012)):
            rows.append([lay(px * (0.5 * w - d), py * (0.5 * h - d), height) for px, py in ring])
        self.grid(rows, pal=pal, mat=mat, closed=True)
        if prong:
            pts = [lay(a, 0.0, height) for a, height in ((-0.5 * w + bar * 0.4, thick * 0.9), (0.0, thick * 0.55), (0.5 * w - bar * 0.3, thick * 1.25))]
            self.cord(pts, bar * 0.42, n, sides=4, pal=pal, mat=mat)

    @_ornament
    def gem(self, at, normal, up, rx, ry, height, pal=SECONDARY, mat="mat_metal", segs=10, bezel=TRIM, facet=True):
        """Cut stone in a metal setting."""
        n = _unit(normal)
        y = _unit(np.asarray(up, dtype=float) - n * np.dot(up, n))
        x = np.cross(y, n)
        ang = _span(segs) * 2.0 * math.pi

        def ring(k, h):
            return [at + x * rx * k * math.cos(a) - y * ry * k * math.sin(a) + n * h for a in ang]
        rows = [ring(1.0, height * 0.20), ring(0.96, height * 0.62), ring(0.58, height), ring(0.0, height * (1.0 if facet else 1.12))]
        if bezel is not None:
            self.grid([ring(1.28, -0.0010), ring(1.28, height * 0.34), ring(1.10, height * 0.52), ring(0.96, height * 0.36)],
                      pal=bezel, mat="mat_metal", closed=True)
        self.grid(rows, pal=pal, mat=mat, closed=True, pole_last=True, sharp_rows=(1, 2) if facet else ())

    @_ornament
    def bow(self, at, normal, up, size, pal=PRIMARY, knot=None, tails=0.0, mat="mat_cloth", perk=0.14, spread=0.55, knot_mat=None):
        """Ribbon bow: two loops that stand open, a gathered knot and optional swallow tails."""
        n = _unit(normal)
        y = _unit(np.asarray(up, dtype=float) - n * np.dot(up, n))
        x = np.cross(y, n)

        def place(a, b, h):
            return at + x * a * size + y * b * size + n * h * size
        # the ribbon from the knot out and back: distance from the middle, height, half width
        loop = ((0.04, 0.15, 0.12), (0.20, 0.27, 0.20), (0.45, 0.38, 0.33), (0.74, 0.37, 0.41), (0.95, 0.26, 0.43),
                (1.00, 0.13, 0.42), (0.82, 0.03, 0.38), (0.45, 0.00, 0.27), (0.06, 0.02, 0.11))
        for s in (-1.0, 1.0):
            rows = []
            for a, h, w in loop:
                row = []
                for v in (-1.0, -0.52, 0.0, 0.52, 1.0):
                    fold = 0.10 * max(0.0, 1.0 - a) ** 1.4 * math.cos(math.pi * v / 0.52)
                    b = v * w * (1.0 + 0.06 * v) + perk * a * a
                    row.append(place(s * a * (1.0 - 0.07 * v * v), b, h - 0.05 * v * v - (fold if h > 0.10 else 0.0)))
                rows.append(row if s > 0 else row[::-1])
            self.grid(rows, pal=pal, mat=mat)
            if tails > 0.0:
                strip = []
                for k, f in enumerate((0.0, 0.30, 0.65, 1.0)):
                    wide = 0.11 + 0.13 * f
                    ca, cb = s * (0.05 + spread * f * tails), -0.05 - 0.95 * tails * f
                    side = np.array([math.cos(0.30), -math.sin(0.30) * s])
                    notch = 0.12 if k == 3 else 0.0
                    lift = 0.10 + 0.08 * math.sin(1.6 * math.pi * f) - 0.03 * f
                    strip.append([
                        place(ca - side[0] * wide, cb + side[1] * -wide, lift - 0.02),
                        place(ca, cb + notch, lift + 0.03),
                        place(ca + side[0] * wide, cb + side[1] * wide, lift - 0.02),
                    ])
                self.grid(strip, pal=pal, mat=mat)
        rows = []
        for f in (-1.0, -0.62, 0.0, 0.62, 1.0):
            r = math.sqrt(max(0.0, 1.0 - abs(f) ** 2.6))
            rows.append([place(0.125 * r * math.cos(a), 0.165 * f, 0.13 + 0.17 * r * math.sin(a)) for a in _span(8) * 2.0 * math.pi])
        self.grid(rows, pal=knot if knot is not None else pal, mat=knot_mat or mat, closed=True,
                  pole_first=True, pole_last=True)

    def star(self, plate, at, normal, up, rx, ry, height, waist=0.30, pal=TRIM, mat="mat_metal"):
        """
        Four-pointed star with raised ridges on a plate. It bends with the plate, and as its edges are
        straight, it is lifted until they lie clear of it. Returns the middle of the star and its direction.
        """
        n = _unit(normal)
        y = _unit(np.asarray(up, dtype=float) - n * np.dot(up, n))
        x = np.cross(y, n)
        at = plate.project(at)[0]
        pts = []
        for k in range(8):
            a = -0.25 * math.pi * k
            r = 1.0 if k % 2 == 0 else waist
            pts.append(plate.project(at + x * (rx * r * math.cos(a)) + y * (ry * r * math.sin(a))))
        q, nq = (np.array(row) for row in zip(*pts))
        rise = 0.0
        for f in np.linspace(0.1, 0.9, 9):
            for edge in q * (1.0 - f) + np.roll(q, -1, 0) * f:
                under, out = plate.project(edge)
                rise = max(rise, float(np.dot(under - edge, out)))
        top, out = at + n * (height + rise), nq * (rise + 0.0006)
        self.grid([q - nq * 0.0014, q + out, [top] * 8], pal=pal, mat=mat, closed=True, pole_last=True, sharp_rows=(1,), sharp_cols=range(8))
        return top, n

    @_ornament
    def feather(self, at, along, normal, length, width, bend=0.0, lift=0.0, pal=TRIM, mat="mat_metal", tip=0.34):
        """One feather: a slim curved blade with a raised quill. Its last part, `tip`, is rounded."""
        n = _unit(normal)
        t = _unit(np.asarray(along, dtype=float) - n * np.dot(along, n))
        b = np.cross(n, t)
        rows = []
        for f in (0.0, 0.30, 1.0 - tip, 1.0 - 0.45 * tip, 1.0 - 0.12 * tip, 1.0):
            w = width * (0.40 + 0.60 * float(_smoothstep(0.0, 0.55, f)))
            w *= max(0.05, math.sqrt(max(0.0, 1.0 - max(0.0, (f - 1.0 + tip) / tip) ** 2)))
            c = at + t * length * f + b * bend * length * f * f + n * (lift * math.sin(0.5 * math.pi * f))
            rows.append([c - b * w * 0.5, c + n * (0.16 * w + 0.0003) - b * w * 0.06, c + b * w * 0.5])
        self.grid(np.array(rows), pal=pal, mat=mat, closed=True, sharp_cols=(0, 2))

    @_ornament
    def wing(self, at, normal, size, tiers, boss, out=0.004, base=14.0, sweep=60.0, flare=0.16):
        """
        Feathered wing that sweeps back and up. The feathers grow out of a round boss of radius `boss`
        that is set into the shoe and hides their open ends. The wing stands off the leg by `flare`, the
        low feathers more than the high ones. tiers: (feathers, reach, lift, palette), from the long
        feathers at the back to the short ones in front.
        """
        n = _unit(normal)
        up, back = np.array([0.0, 0.0, 1.0]), np.array([0.0, -1.0, 0.0])
        for m, reach, lift, pal in tiers:
            for k in range(m):
                f = k / max(1, m - 1)
                a = math.radians(base + sweep * f)
                d = back * math.cos(a) + up * math.sin(a) + n * flare * (1.35 - 0.70 * f)
                root = at + n * (out + lift + 0.0005 * k) + (up * (f - 0.45) - back * (0.35 * f)) * 0.4 * boss
                length = size * reach * (0.62 + 0.38 * f ** 0.8)
                self.feather(root, d, n - d * np.dot(n, d) / np.dot(d, d), length, size * 0.205 * (0.70 + 0.30 * reach),
                             bend=-0.13, lift=0.06 * size, pal=pal)
        self.gem(at - n * 0.0018, n, up, boss, boss, boss * 1.4, pal=TRIM, bezel=None, segs=8, facet=False)


def sheet_uv(p, closed, size):
    """UVs with one unit per `size` metres and whole repeats around a closed sheet. v is never above 0."""
    p = np.asarray(p, dtype=float)
    q = np.concatenate([p, p[:, :1]], axis=1) if closed else p
    du = np.linalg.norm(np.diff(q, axis=1), axis=2)
    u = np.concatenate([[0.0], np.cumsum(du.mean(0))]) / size
    if closed and u[-1] > 0.0:
        turns = max(1, int(round(u[-1])))
        u = u / u[-1] * turns if u[-1] > 0.5 else u
    dv = np.linalg.norm(np.diff(q, axis=0), axis=2)
    v = np.concatenate([np.zeros((1, q.shape[1])), np.cumsum(dv, axis=0)], axis=0) / size
    v = v - v[-1:]
    return np.stack([np.broadcast_to(u, v.shape), v], axis=2)


# =============================================================================
# THE TWELVE SHOES
# =============================================================================

def _louis(q):
    """Curved heel: quickly slim below the seat, slimmest above the floor."""
    return 1.10 * (1.0 - (1.0 - q) ** 2.3) - 0.10 * float(_smoothstep(0.62, 1.0, q))


def _stiletto(q):
    return 1.0 - (1.0 - q) ** 2.7


def _block(q):
    return q


FOOT_ROWS = (0.0, 0.035, 0.09, 0.17, 0.28, 0.42, 0.60, 0.80, 1.0)
PUMP_ROWS = (0.0, 0.08, 0.20, 0.36, 0.56, 0.78, 1.0)
WELT = [(-0.08, 0.0014), (-0.03, 0.0008), (0.02, 0.0008), (0.07, 0.0020), (0.14, 0.0024)]


def _off(u):
    """Distance of u from the front line, 0 to 0.5."""
    u = u % 1.0
    return min(u, 1.0 - u)


def _boot_rows(last, heights, top):
    """
    Row fractions of a boot: the foot, then level rings at the given heights. From the ankle to z = 0.34
    the leg is nearly straight. The calf bulges above that, and needs its rings between 0.34 and 0.41.
    The first ring belongs just above the ankle, or the skin comes through where the foot bends in a run.
    """
    return [t / top for t in FOOT_ROWS] + [last.leg_t(z) / top for z in heights] + [1.0]


def _keel(h, w=0.055):
    """Raised front edge of a plate as a function of u."""
    return lambda u: h * math.exp(-(_off(u) / w) ** 1.4)


def _swept(y, back, p=1.6):
    """Edge across the foot that runs back by `back` towards both sides, for armour plates."""
    return lambda f: y - back * abs(2.0 * f - 1.0) ** p


def _tongue(last, side, z, square=2.6):
    """Rear edge of the last plate: level at the height z in front, then down to the sole at u = +-side."""
    a = np.linspace(0.0, math.pi, 73)
    u = side * np.sign(np.cos(a)) * np.abs(np.cos(a)) ** (2.0 / square)
    return last.at(u, last.t_at_z(0.0, z) * np.sin(a) ** (2.0 / square))[0]


def _counter(kit, high, half, out, pal, mat="mat_cloth", n=11):
    """Stiffener round the heel, as high as z = high at the back and running out at the sole."""
    last = kit.last
    u = np.linspace(0.5 - half, 0.5 + half, n)
    back = last.t_at_z(0.5, high)

    def rim(x):
        return 0.03 + (back - 0.03) * max(0.0, math.cos(0.5 * math.pi * (x - 0.5) / half)) ** 0.85
    kit._cover.append(kit.shell([(0.0, 0.0004)] + [(lambda x, f=f: rim(x) * f, out) for f in (0.20, 0.56)]
                                + [(lambda x: max(rim(x) - 0.018, rim(x) * 0.70), out), (rim, out), (lambda x: rim(x) + 0.006, 0.0)],
                                u, pal=lambda r, c: TRIM if r >= 3 else pal, mat=mat, sharp_rows=(4,)))


def _buckled_strap(kit, z, tilt, bu, width, size=1.75, thick=0.0021, n=20):
    """Strap around the leg with a frame buckle on the outer side at u = bu and a pointed strap end."""
    last = kit.last

    def t(u):
        return last.t_at_z(u, z + tilt * math.cos(2.0 * math.pi * u))
    u = last.columns(n, 1.0)
    kit.strap(last.at(u, [t(x) for x in u])[0], width, thick=thick, crown=0.0, closed=True, pal=SECONDARY)
    at = last.at(bu, t(bu))[0]
    along = last.at(bu - 0.02, t(bu - 0.02))[0] - at
    reach = np.linspace(bu - 0.012, bu - 0.085, 5)
    kit.strap(last.at(reach, [t(x) for x in reach])[0], lambda f: width * (0.94 if f < 0.70 else 0.94 - 0.70 * (f - 0.70) / 0.30),
              thick=thick + 0.0014, base=thick * 0.5, crown=0.0, pal=SECONDARY)
    kit.buckle(at, along, width * size * 0.92, width * size, bar=width * 0.25, thick=0.0024, lift=thick - 0.0004)


def _courser_boots(gb, leg):
    """Courser Buckled Riding Boots: almond toe, stacked heel, tan turned-down cuff, two buckled straps."""
    last = Last(leg, "almond", gap_foot=0.0036, gap_shaft=0.0078, z_top=0.462, feather=0.0050, toe_z=0.0015, bridge=0.030)
    kit = Kit(gb, last)
    top = last.leg_t(0.420)
    kit.upper(_boot_rows(last, (0.165, 0.340, 0.380), top), lambda u: top, lip=0.0)
    kit.sole(lambda y: kit.sole_z(y, shank=0.0040), welt=kit.by_y(WELT), pal=SECONDARY, bottom=PRIMARY)
    kit.heel(-0.025, (0.0225, 0.0430), -0.0755, _block, pal=PRIMARY, lift=0.0030, lift_pal=PRIMARY,
             rows=(0.0, 0.25, 0.5, 0.75, 1.0), stack=lambda k: PRIMARY if k % 2 else SECONDARY)

    def ring(z, tilt=0.0):
        return lambda u: last.leg_t(z + tilt * math.cos(2.0 * math.pi * u))
    kit.shell([(ring(0.3925, 0.004), 0.0030), (ring(0.3890, 0.004), 0.0102), (ring(0.3940, 0.004), 0.0106),
               (ring(0.4540), 0.0060), (ring(0.4590), 0.0020), (ring(0.4480), -0.0020)], last.columns(28, 2.0),
              pal=lambda r, c: TRIM if r == 1 else SECONDARY, closed=True, sharp_rows=(1, 2, 4), quiet=True)
    _buckled_strap(kit, 0.128, 0.011, 0.185, 0.0135)
    _buckled_strap(kit, 0.350, 0.000, 0.205, 0.0135)


def _brocade_tallboots(gb, leg):
    """Brocade Laced Tall Boots: pointed toe, curved heel, plain dark front panel with crossed gold laces and a bow."""
    last = Last(leg, "pointed", gap_foot=0.0032, gap_shaft=0.0080, z_top=0.480, feather=0.0028, bridge=0.030)
    kit = Kit(gb, last, uv=0.14, plain=SECONDARY)

    def top(u):
        return last.leg_t(0.446 + 0.022 * math.exp(-(_off(u) / 0.085) ** 2) + 0.010 * math.exp(-((0.5 - _off(u)) / 0.12) ** 2))
    base = last.leg_t(0.446)
    rows = _boot_rows(last, (0.165, 0.335, 0.370, 0.403), base)
    rows.insert(-1, last.leg_t(0.436) / base)
    split = FOOT_ROWS[4]

    def paint(f, k):
        if f > last.leg_t(0.436) / base:
            return TRIM
        return SECONDARY if (k < 3 and f * base > split) else PRIMARY
    kit.upper(rows, top, pal=paint, lip_pal=TRIM)
    kit.sole(kit.sole_z, pal=SECONDARY)
    kit.heel(-0.036, (0.0110, 0.0180), -0.0735, _louis, pal=SECONDARY)
    kit.lacing(split + 0.02, last.leg_t(0.432), lambda t: min(0.90 * last.columns(32, t)[3], last.across(t, 0.021)), 8)
    p, n = last.at(0.0, last.leg_t(0.452))
    kit.bow(p + n * 0.0012, n, (0.0, 0.0, 1.0), 0.0260, pal=TRIM, tails=1.0)


def _valkyrie_sabatons(gb, leg):
    """Valkyrie Winged Sabatons: pointed toe cap and four plates over the foot, keeled greave, knee cop, feathered wing."""
    last = Last(leg, "pointed", gap_foot=0.0030, gap_shaft=0.0068, z_top=0.590, feather=0.0034, bridge=0.030, toe_z=0.0006)
    kit = Kit(gb, last)
    lt = last.leg_t
    top, bend = lt(0.150), last.t_at_z(0.0, 0.1035)     # one ring just under the edge of the last plate, where the ankle bends
    kit.upper([t / top for t in (0.0, 0.16, 0.38, 0.64, bend)] + [1.0], lambda u: top, pal=SECONDARY, lip=0.0, cols=24, tuck=False, sink=0.0030)
    kit.sole(kit.sole_z, welt=0.0020, pal=TRIM, mat="mat_metal", cols=24)
    kit.heel(-0.038, (0.0085, 0.0145), -0.0725, _stiletto, pal=PRIMARY, mat="mat_metal", rows=(0.0, 0.18, 0.45, 1.0))
    kit.toe_cap(0.086, 0.205, (0.0, 0.12, 0.32, 0.62, 1.0), n=13, pal=PRIMARY, mat="mat_metal", sharp_mid=True,
                out=lambda x: 0.0001 + 0.0015 * _smoothstep(0.205, 0.160, abs(x)) + 0.0010 * math.exp(-(abs(x) / 0.028) ** 1.3))
    for k, y in enumerate((0.094, 0.077, 0.060, 0.043)):
        kit.lame(_swept(y, 0.013), _swept(y - 0.026, 0.012) if k < 3 else _tongue(last, 0.285, 0.107),
                 out=0.0040 + 0.0005 * k, closed=0 if k < 3 else 2, n=11)
    _counter(kit, 0.076, 0.170, 0.0022, PRIMARY, mat="mat_metal", n=9)
    kit.settle()

    seam = 0.285
    v = np.sort(np.concatenate([last.columns(20, 2.0), [seam - 0.006, seam + 0.008, 1.0 - seam - 0.008, 1.0 - seam + 0.006]]))
    k = _keel(0.0060, 0.060)

    def dip(z, h):
        return lambda u: lt(z - h * math.exp(-(_off(u) / 0.12) ** 1.6))

    skin = Last(leg, "bare", gap_foot=0.0010, gap_shaft=0.0008, z_top=0.590)

    def snug(u):
        """Distance down to the leg: the lining closes the greave above the height (0.512) where the skin is hidden."""
        p = last.at(u, lt(0.514))[0]
        return -float(np.linalg.norm(skin.project(p)[0] - p))

    def under(out, low):
        """Height of a row near the top: low in front, under the knee cop, so that it stays covered when the knee bends."""
        def height(x):
            c = _smoothstep(0.215, 0.150, _off(x))
            return (1.0 - c) * (out + k(x)) + c * (low + 0.4 * k(x))
        return height

    def plate(r, c):
        if r in (0, 1, 7, 8):
            return TRIM
        m = _off(0.5 * (v[c] + (v[c + 1] if c + 1 < len(v) else 1.0)))
        return TRIM if abs(m - seam) < 0.009 else (SECONDARY if m > seam else PRIMARY)
    greave = kit.shell([(dip(0.121, 0.018), 0.0010), (dip(0.117, 0.021), lambda x: 0.0046 + k(x)),
                        (dip(0.123, 0.020), lambda x: 0.0050 + k(x)), (dip(0.180, 0.004), lambda x: 0.0012 + k(x)),
                        (lt(0.340), lambda x: 0.0006 + k(x)), (lt(0.382), lambda x: 0.0014 + k(x)), (lt(0.430), lambda x: 0.0016 + k(x)),
                        (lt(0.505), under(0.0026, 0.0006)), (lt(0.514), under(0.0048, 0.0014)), (lt(0.517), 0.0010), (lt(0.514), snug)], v,
                       pal=plate, mat="mat_metal", closed=True, sharp_rows=(1, 2, 7, 8, 9), sharp_cols=(0,), carrier=True, quiet=True)

    side = 0.225
    w = np.concatenate([[-side - 0.0005], np.linspace(-side, side, 11), [side + 0.0005]])

    def arch(x):
        return max(0.0, 1.0 - (abs(x) / side) ** 1.7)

    def walled(out):
        """Distance of a row of the knee cop; its first and last column go in to the leg and close the sides."""
        return lambda x: -0.0045 if abs(x) > side + 0.0002 else out(x)

    def turn(x):
        """How far the edges are turned in: fully over the knee, not at all where they meet the side walls."""
        return min(1.0, 4.0 * arch(x))
    b = _keel(0.0070, 0.075)
    kit.shell([(lambda x: lt(0.505 + 0.003 * turn(x) - 0.022 * arch(x)), walled(lambda x: 0.0036)),
               (lambda x: lt(0.506 - 0.022 * arch(x)), walled(lambda x: 0.0072 + b(x))),
               (lambda x: lt(0.513 - 0.020 * arch(x)), walled(lambda x: 0.0080 + b(x))),
               (lambda x: lt(0.527 + 0.004 * arch(x)), walled(lambda x: 0.0084 + b(x) + 0.0040 * arch(x))),
               (lambda x: lt(0.540 + 0.032 * arch(x)), walled(lambda x: 0.0070 + b(x))),
               (lambda x: lt(0.545 + 0.036 * arch(x)), walled(lambda x: 0.0070 + b(x))),
               (lambda x: lt(0.546 - 0.005 * turn(x) + 0.034 * arch(x)), walled(lambda x: 0.0024))], w,
              pal=lambda r, c: TRIM if r in (0, 1, 4, 5) or c in (0, 11) else PRIMARY, mat="mat_metal",
              sharp_rows=(1, 2, 4, 5), sharp_cols=(1, 6, 11), quiet=True)
    kit.star(kit.form(greave), *last.at(0.0, lt(0.440)), (0.0, 0.0, 1.0), 0.0150, 0.0280, 0.0056)
    p, n = last.at(0.262, lt(0.430))
    kit.wing(p, n, 0.165, ((5, 1.0, 0.0, PRIMARY), (3, 0.62, 0.0017, PRIMARY), (2, 0.36, 0.0034, TRIM)), 0.0095)


def _paladin_halfgreaves(gb, leg):
    """Paladin Heeled Half-Greaves: red leather boot under a keeled white and gold greave with a star."""
    last = Last(leg, "pointed", gap_foot=0.0032, gap_shaft=0.0068, z_top=0.415, feather=0.0030, bridge=0.030)
    kit = Kit(gb, last)
    lt = last.leg_t
    top = lt(0.150)
    kit.upper([t / top for t in FOOT_ROWS] + [1.0], lambda u: top, pal=SECONDARY, lip=0.0, sink=0.0030)
    kit.sole(kit.sole_z, pal=TRIM)
    kit.heel(-0.036, (0.0105, 0.0175), -0.0735, _louis, pal=SECONDARY)
    k = _keel(0.0050, 0.060)

    def edge(z, h, w=0.11):
        return lambda u: lt(z + h * math.exp(-(_off(u) / w) ** 1.6))
    greave = kit.shell([(edge(0.143, -0.020), 0.0002), (edge(0.139, -0.024), lambda x: 0.0038 + k(x)), (edge(0.145, -0.022), lambda x: 0.0042 + k(x)),
                        (edge(0.195, -0.008), lambda x: 0.0012 + k(x)), (edge(0.335, 0.010), lambda x: 0.0012 + k(x)),
                        (edge(0.366, 0.028), lambda x: 0.0032 + k(x)), (edge(0.373, 0.032), lambda x: 0.0050 + k(x)), (edge(0.376, 0.033), 0.0018),
                        (edge(0.362, 0.030), -0.0020)], last.columns(30, 2.0),
                       pal=lambda r, c: TRIM if r in (0, 1, 6, 7) else PRIMARY, mat="mat_metal", closed=True, sharp_rows=(1, 2, 6, 7), sharp_cols=(0,), carrier=True, quiet=True)
    kit.toe_cap(0.098, 0.150, pal=PRIMARY, edge=TRIM, mat="mat_metal", out=lambda x: 0.0020 + 0.0014 * math.exp(-(abs(x) / 0.028) ** 1.3), n=13, sharp_mid=True)
    for j, y in enumerate((0.076, 0.056, 0.037)):
        kit.lame(_swept(y, 0.018), _swept(y - 0.025, 0.014), out=0.0038 + 0.0006 * j, closed=2 if j == 2 else 0, n=11)
    kit.settle()
    p, n = kit.star(kit.form(greave), *last.at(0.0, lt(0.312)), (0.0, 0.0, 1.0), 0.0195, 0.0330, 0.0052)
    kit.gem(p - n * 0.0020, n, (0.0, 0.0, 1.0), 0.0052, 0.0066, 0.0040, bezel=TRIM, segs=8)


def _court_heels(gb, leg):
    """Court Ribbon Ballet Heels: low-cut satin pump, burgundy ribbons crossed over the instep and tied at the ankle."""
    last = Last(leg, "almond", gap_foot=0.0032, gap_shaft=0.0042, z_top=0.200, feather=0.0018)
    skin = Last(leg, "bare", gap_foot=0.0010, gap_shaft=0.0013, z_top=0.200, feather=0.0018)
    kit = Kit(gb, last)
    top = last.topline(0.0880, [(-0.084, 0.0640), (-0.062, 0.0530), (-0.025, 0.0390), (0.020, 0.0310), (0.060, 0.0285)], inner=0.002)
    kit.upper(PUMP_ROWS, top, lip_pal=TRIM, cols=34)
    kit.sole(kit.sole_z, pal=TRIM, cols=34)
    kit.heel(-0.038, (0.0085, 0.0150), -0.0725, _louis, pal=SECONDARY)
    p, n = last.at(0.0, last.t_at_front(0.0915))
    kit.bow(p + n * 0.0002, n + np.array((0.0, 0.75, 0.0)), (0.0, -0.2, 1.0), 0.0195, pal=SECONDARY)
    for s_ in (1.0, -1.0):
        z = [(0.370, float(last.at(0.370, top(0.370))[0][2]) - 0.0035), (0.28, 0.056), (0.15, 0.079), (0.0, 0.095), (-0.15, 0.108),
             (-0.32, 0.118), (-0.5, 0.125), (-0.68, 0.131), (-0.85, 0.138), (-0.985, 0.143)]
        path = skin.path([(s_ * u, skin.t_at_z(s_ * u, h)) for u, h in z], 180)
        over = 0.0007 if s_ > 0 else 0.0
        kit.strap(path, 0.0076, thick=0.0020 + over, base=-0.0006, crown=0.0002, surface=skin, pal=SECONDARY, keep=34,
                  lean=lambda f, over=over: -(0.0011 + over) * _smoothstep(0.10, 0.05, f))
    p, n = skin.at(0.0, skin.t_at_z(0.0, 0.144))
    kit.bow(p + n * 0.0014, n, (0.0, 0.0, 1.0), 0.0250, pal=SECONDARY, tails=1.15)


def _jewel_maryjanes(gb, leg):
    """Jewel Mary-Jane Pumps: round toe, instep strap with a cut stone, red sole, curved heel."""
    last = Last(leg, "round", gap_foot=0.0032, gap_shaft=0.0042, z_top=0.16, feather=0.0020)
    skin = Last(leg, "bare", gap_foot=0.0010, gap_shaft=0.0013, z_top=0.16, feather=0.0020)
    kit = Kit(gb, last)
    top = last.topline(0.0860, [(-0.084, 0.0660), (-0.062, 0.0560), (-0.025, 0.0430), (0.020, 0.0350), (0.060, 0.0310)], inner=0.002)
    kit.upper(PUMP_ROWS, top, lip_pal=TRIM, cols=40)
    kit.sole(kit.sole_z, pal=SECONDARY, cols=40)
    kit.heel(-0.036, (0.0115, 0.0190), -0.0735, _louis, pal=PRIMARY)
    path = skin.path([(0.235, skin.t_at_z(0.235, 0.0305)), (0.16, 0.42), (0.08, 0.565), (0.0, 0.610),
                      (-0.08, 0.565), (-0.16, 0.42), (-0.235, skin.t_at_z(-0.235, 0.0335))], 120)
    kit.strap(path, 0.0092, thick=0.0020, base=-0.0006, surface=skin, pal=PRIMARY, keep=26,
              lean=lambda f: -0.0013 * _smoothstep(0.17, 0.08, min(f, 1.0 - f)))
    p, n = skin.at(0.0, 0.610)
    kit.gem(p + n * 0.0020, n, (0.0, 0.6, 0.8), 0.0074, 0.0058, 0.0042, segs=12)


def _swashbuckler_boots(gb, leg):
    """Swashbuckler Buckle Boots: ankle boot with two buckled straps, folded top with gold edge, block heel."""
    last = Last(leg, "almond", gap_foot=0.0036, gap_shaft=0.0076, z_top=0.232, feather=0.0044, toe_z=0.0010, bridge=0.030, slouch=0.0010)
    kit = Kit(gb, last)
    top = last.leg_t(0.204)
    kit.upper(_boot_rows(last, (0.160,), top), lambda u: top, lip=0.0)
    kit.sole(lambda y: kit.sole_z(y, shank=0.0036), welt=kit.by_y(WELT), pal=SECONDARY, bottom=PRIMARY)
    kit.heel(-0.029, (0.0185, 0.0340), -0.0750, _block, pal=SECONDARY, lift=0.0030, lift_pal=PRIMARY, rows=(0.0, 1.0))

    def ring(z, k=1.0):
        return lambda u: last.leg_t(z + k * (0.006 * math.cos(2.0 * math.pi * u) - 0.008 * math.exp(-((_off(u) - 0.25) / 0.10) ** 2)))
    kit.shell([(ring(0.1900), 0.0020), (ring(0.1865), 0.0076), (ring(0.1910), 0.0084), (ring(0.2110), 0.0068),
               (ring(0.2235, 0.6), 0.0044), (ring(0.2280, 0.6), 0.0008), (ring(0.2170, 0.6), -0.0030)],
              last.columns(32, 2.0), pal=lambda r, c: TRIM if r == 1 else SECONDARY, closed=True, sharp_rows=(1, 2, 5), quiet=True)
    _buckled_strap(kit, 0.121, 0.013, 0.165, 0.0130)    # lower down the fold of the ankle would crumple it in a run
    _buckled_strap(kit, 0.155, 0.004, 0.195, 0.0130)


def _aviator_boots(gb, leg):
    """Aviator Shearling Boots: round toe, thick ridged sole, fluffy cuff and one buckled strap."""
    last = Last(leg, "round", gap_foot=0.0044, gap_shaft=0.0088, z_top=0.250, feather=[(-0.08, 0.0090), (0.0, 0.0080), (0.07, 0.0092), (0.14, 0.0092)],
                toe_z=0.0065, bridge=0.030, slouch=0.0020)
    kit = Kit(gb, last)
    top = last.leg_t(0.198)
    kit.upper(_boot_rows(last, (0.158,), top), lambda u: top, lip=0.0)
    kit.sole(lambda y: kit.sole_z(y, shank=0.0060, flat_from=0.058), welt=0.0022, bevel=0.0008, pal=lambda b: SECONDARY if b == 0 else PRIMARY,
             bottom=PRIMARY, bands=((0.30, 0.0), (0.38, -0.0012)))
    kit.heel(-0.018, (0.0270, 0.0530), -0.0785, _block, pal=PRIMARY, lift=0.0030, lift_pal=PRIMARY, corner=2.4, rows=(0.0, 1.0))
    kit.fur(last.leg_t(0.186), last.leg_t(0.246), 0.0105)
    _buckled_strap(kit, 0.124, 0.010, 0.175, 0.0145)


def _stiletto_sandals(gb, leg):
    """Strappy Stiletto Sandals: open toes, slim arched sole, crossed toe straps, heel cup, buckled ankle strap."""
    last = Last(leg, "open", gap_foot=0.0028, gap_shaft=0.0040, z_top=0.170, toe_spring=0.0016,
                feather=[(-0.07, 0.0000), (0.02, 0.0010), (0.07, 0.0034), (0.14, 0.0034)])
    skin = Last(leg, "bare", gap_foot=0.0015, gap_shaft=0.0013, z_top=0.170, feather=0.0004)
    kit = Kit(gb, last)
    kit.sole(lambda y: kit.sole_z(y, shank=0.0044), welt=0.0014, pal=TRIM, footbed=PRIMARY, top_pal=PRIMARY, cols=40)
    kit.heel(-0.046, (0.0046, 0.0085), -0.0705, _stiletto, pal=TRIM, mat="mat_metal", corner=2.2)
    for a, b, th in ((0.094, 0.066, 0.0021), (0.064, 0.092, 0.0033)):
        kit.strap(skin.over(lambda f: a + (b - a) * f, 90, low=-13.0, high=193.0), 0.0086, thick=th, base=-0.0010, crown=0.0002,
                  surface=skin, pal=PRIMARY, keep=25, lean=lambda f: 0.0018 * _smoothstep(0.17, 0.0, min(f, 1.0 - f)))
    p = skin.over(0.079, 17)[8]
    q, n = skin.project(p)
    kit.gem(q + n * 0.0033, n, (0.0, -0.5, 0.8), 0.0056, 0.0056, 0.0042, pal=SECONDARY, segs=10)
    _counter(kit, 0.064, 0.165, 0.0010, PRIMARY, n=15)

    def ankle(u):
        return skin.t_at_z(u, 0.112 + 0.012 * math.cos(2.0 * math.pi * u))
    u = skin.columns(38, 1.0)
    kit.strap(skin.at(u, [ankle(x) for x in u])[0], 0.0090, thick=0.0023, base=-0.0006, crown=0.0002, closed=True, surface=skin, pal=PRIMARY)
    kit.strap(skin.at(0.5, np.linspace(skin.t_at_z(0.5, 0.055), ankle(0.5), 5))[0], 0.0100, thick=0.0019, base=-0.0006, crown=0.0, surface=skin, pal=PRIMARY)
    at = skin.at(0.20, ankle(0.20))[0]
    kit.buckle(at, skin.at(0.18, ankle(0.18))[0] - at, 0.0140, 0.0150, bar=0.0023, thick=0.0020, lift=0.0021, surface=skin)


def _thigh_boots(gb, leg):
    """Over-Knee Heeled Thigh Boots: slim shaft over the knee, V-cut red cuff with gold piping, bow at the back."""
    last = Last(leg, "pointed", gap_foot=0.0032, gap_shaft=0.0078, z_top=0.590, feather=0.0026, bridge=0.030)
    kit = Kit(gb, last)

    def cut(z):
        return lambda u: last.leg_t(z - 0.046 * math.exp(-(_off(u) / 0.060) ** 1.3) - 0.004 * math.cos(2.0 * math.pi * u))
    top = cut(0.580)
    base = last.leg_t(0.580)
    zs = (0.165, 0.340, 0.370, 0.400, 0.430, 0.468, 0.505)
    line = last.leg_t(0.534) / base
    rows = [t / base for t in FOOT_ROWS] + [last.leg_t(z) / base for z in zs]
    kit.upper(rows + [line, last.leg_t(0.539) / base, last.leg_t(0.560) / base, 1.0], top, lip_pal=TRIM, lip=0.0022, lining_depth=None, cols=30,
              pal=lambda f, k: TRIM if line < f < last.leg_t(0.539) / base else (SECONDARY if f > line else PRIMARY))
    kit.sole(kit.sole_z, pal=SECONDARY, cols=30)
    kit.heel(-0.040, (0.0068, 0.0120), -0.0720, _stiletto, pal=PRIMARY)
    p, n = last.at(0.5, last.leg_t(0.537))      # on the piping: lower down it comes out of the thigh when she sprints
    kit.bow(p + n * 0.0014, n, (0.0, 0.0, 1.0), 0.0340, pal=SECONDARY, knot=TRIM, tails=1.25)


def _platform_loafers(gb, leg):
    """Platform Ribbon Loafers: chunky pink platform with a block heel, stitched apron, ribbon band and bow."""
    last = Last(leg, "round", gap_foot=0.0036, gap_shaft=0.0046, z_top=0.170, toe_z=0.0130, toe_spring=0.0010, dome=2.5,
                feather=[(-0.08, 0.0125), (-0.02, 0.0110), (0.03, 0.0140), (0.07, 0.0168), (0.14, 0.0168)])
    kit = Kit(gb, last)
    top = last.topline(0.0500, [(-0.084, 0.0780), (-0.064, 0.0690), (-0.030, 0.0580), (0.015, 0.0530), (0.040, 0.0530)], inner=0.002)
    kit.upper((0.0, 0.14, 0.30, 0.48, 0.66, 0.84, 1.0), top, cols=36)

    def low(y):
        return np.where(y > 0.0, kit.sole_z(y, shank=0.0095, spring=0.0045, flat_from=0.046), kit.sole_z(y, shank=0.0095))
    kit.sole(low, welt=0.0022, bevel=0.0006, pal=lambda b: TRIM if b == 0 else SECONDARY, bottom=SECONDARY, bands=((0.10, 0.0),), cols=36)
    kit.heel(-0.020, (0.0290, 0.0550), -0.0790, _block, pal=SECONDARY, lift=0.0030, lift_pal=PRIMARY, corner=2.4, rows=(0.0, 1.0), inset=0.0017)
    apron = _spline([last.below(x, y) for x, y in ((0.0245, 0.060), (0.0240, 0.080), (0.0200, 0.1000), (0.0115, 0.1130), (0.0, 0.1170),
                                                  (-0.0105, 0.1130), (-0.0175, 0.1000), (-0.0205, 0.080), (-0.0210, 0.060))], 25)
    kit.bead(apron, 0.0015, pal=PRIMARY, sides=3)
    band = last.over(lambda f: 0.064 - 0.010 * math.sin(math.pi * f), 17, low=2.0, high=178.0, z=0.018)
    kit.strap(band, 0.0170, thick=0.0016, base=-0.0008, pal=SECONDARY)
    q, n = last.project(band[8])
    kit.bow(q + n * 0.0018, n, (0.0, -0.75, 0.65), 0.0270, pal=SECONDARY, knot=TRIM, knot_mat="mat_metal", tails=0.95)


def _racing_sneakers(gb, leg):
    """Winged Racing Sneakers: high-top with rubber sole and toe cap, tongue, crossed laces, padded collar, golden wing."""
    last = Last(leg, "round", gap_foot=0.0044, gap_shaft=0.0084, z_top=0.182, feather=[(-0.08, 0.0120), (0.0, 0.0120), (0.06, 0.0110), (0.14, 0.0110)],
                toe_z=0.0060, bridge=0.030, toe_spring=0.0030)
    kit = Kit(gb, last)
    top = last.leg_t(0.158)
    split = FOOT_ROWS[4]

    def paint(f, k):
        return SECONDARY if (f * top > split and k < 2) else PRIMARY
    kit.upper([t / top for t in FOOT_ROWS] + [1.0], lambda x: top, pal=paint, lip=0.0)

    def low(y):
        return -0.0035 + 0.0080 * np.clip((y - 0.094) / 0.042, 0.0, 1.1) ** 2 + 0.0040 * np.clip((-0.060 - y) / 0.020, 0.0, 1.1) ** 2
    kit.sole(low, welt=0.0024, bevel=0.0012, pal=lambda b: SECONDARY if b == 1 else PRIMARY, bottom=SECONDARY, bands=((0.40, 0.0006), (0.62, 0.0006)))
    kit.toe_cap(0.098, 0.150, pal=SECONDARY, out=0.0016)
    kit.settle()
    kit.lacing(split + 0.01, last.leg_t(0.146), lambda t: last.across(t, 0.0175), 6, radius=0.0017, pal=PRIMARY)
    lt = last.leg_t
    kit.shell([(lt(0.142), 0.0002), (lt(0.1435), 0.0040), (lt(0.150), 0.0060), (lt(0.160), 0.0060), (lt(0.1675), 0.0036),
               (lt(0.170), -0.0004), (lt(0.163), -0.0045)], last.columns(28, 1.0), pal=SECONDARY, closed=True)
    heel_tab = np.linspace(0.44, 0.56, 5)
    kit.shell([(0.0, 0.0014)] + [(t, 0.0014) for t in (0.09, 0.17, 0.28, 0.42, 0.60, 0.80, 1.0)] + [(lt(0.143), 0.0014)], heel_tab, pal=SECONDARY)
    p, n = last.at(0.285, 0.86)
    kit.wing(p, n, 0.092, ((4, 1.0, 0.0, TRIM), (3, 0.60, 0.0016, TRIM)), 0.0062, out=0.002, flare=0.42)


SHOES = {
    "shoe_01a_courser_buckled_boots": _courser_boots,
    "shoe_01b_brocade_laced_tallboots": _brocade_tallboots,
    "shoe_02a_valkyrie_winged_sabatons": _valkyrie_sabatons,
    "shoe_02b_paladin_heeled_halfgreaves": _paladin_halfgreaves,
    "shoe_03a_court_ribbon_heels": _court_heels,
    "shoe_03b_jewel_maryjane_pumps": _jewel_maryjanes,
    "shoe_04a_swashbuckler_buckle_ankles": _swashbuckler_boots,
    "shoe_04b_aviator_shearling_boots": _aviator_boots,
    "shoe_05a_strappy_stiletto_sandals": _stiletto_sandals,
    "shoe_05b_overknee_thigh_boots": _thigh_boots,
    "shoe_06a_platform_ribbon_loafers": _platform_loafers,
    "shoe_06b_winged_racing_sneakers": _racing_sneakers,
}


def build_shoe(item_id, gb, ref):
    """Build the left and the right shoe of one catalog item into the garment builder."""
    for side in (-1, 1):
        SHOES[item_id](gb, Leg(ref, side))


# =============================================================================
# BODY MORPHS AND ORNAMENTS
# =============================================================================

def rig_shoe(obj, ref, morphs):
    """
    Give a finished and skinned shoe mesh its body morphs. Every point moves with the skin next to it.
    Boots move a little further, so that they stay outside of stockings and tucked trousers, but with
    all morphs together never across the middle, where the calves nearly touch. What lies on a shaft or
    a greave moves with that, because it stretches between few rings and not quite like the skin.
    Ornaments take morph and bone weights from the one point they are fixed to.
    """
    me = obj.data
    n = len(me.vertices)
    base = np.empty(n * 3, dtype=np.float32)
    me.vertices.foreach_get("co", base)
    base = base.reshape(-1, 3)
    hold = np.empty(n * 3, dtype=np.float32)
    me.attributes[HOLD].data.foreach_get("vector", hold)
    hold = hold.reshape(-1, 3)
    fixed = np.abs(hold).sum(1) > 0.0
    carrier = np.empty(n, dtype=np.int32)
    me.attributes[CARRIER].data.foreach_get("value", carrier)
    carrier = carrier > 0
    for name in (HOLD, CARRIER):
        me.attributes.remove(me.attributes[name])

    # nearest point of the own leg: three body vertices, their shares, outward direction, distance
    probe = np.where(fixed[:, None], hold, base).astype(float)
    corner, share = np.zeros((n, 3), dtype=int), np.zeros((n, 3))
    out, gap = np.zeros((n, 3)), np.zeros(n)
    for side in (-1, 1):
        leg = Leg(ref, side)
        flip = np.array([side, 1.0, 1.0])
        for i in np.nonzero(probe[:, 0] * side > 0.0)[0]:
            loc, _, face, dist = leg.bvh.find_nearest(Vector(probe[i] * flip))
            tri = leg.t[face]
            corner[i], share[i], gap[i] = leg.ids[tri], _shares(np.array(loc), leg.v[tri]), dist
            out[i] = _unit(share[i] @ leg.n[tri]) * flip

    # nearest point of a shaft or greave underneath: three shoe vertices, their shares, how much it counts
    me.calc_loop_triangles()
    tris = np.array([t.vertices[:] for t in me.loop_triangles], dtype=int)
    tris = tris[carrier[tris].all(1)]
    seat, seat_share, ride = np.zeros((n, 3), dtype=int), np.zeros((n, 3)), np.zeros(n)
    for side in (-1, 1):
        own = tris[(base[tris][:, :, 0] * side > 0.0).all(1)]
        if len(own) == 0:
            continue
        bvh = BVHTree.FromPolygons([Vector(p) for p in base], own.tolist())
        for i in np.nonzero(~carrier & (probe[:, 0] * side > 0.0))[0]:
            loc, _, face, dist = bvh.find_nearest(Vector(probe[i]))
            seat[i], seat_share[i] = own[face], _shares(np.array(loc), base[own[face]].astype(float))
            ride[i] = _smoothstep(0.014, 0.008, dist)

    extra = _smoothstep(0.0020, 0.0060, gap)
    edges = np.array([e.vertices[:] for e in me.edges], dtype=int)
    degree = np.maximum(np.bincount(edges.reshape(-1), minlength=n), 1)[:, None]
    deltas = {}
    for name in morphs:
        d = np.einsum("ij,ijk->ik", share, ref.morph_deltas[name][corner].astype(float))
        grow = np.maximum(np.einsum("ij,ij->i", d, out), 0.0)
        d += out * ((0.03 + 0.135 * extra) * grow + (0.0003 + 0.0015 * extra) * _smoothstep(0.0, 0.002, grow))[:, None]
        for _ in range(4):
            near = np.zeros_like(d)
            np.add.at(near, edges[:, 0], d[edges[:, 1]])
            np.add.at(near, edges[:, 1], d[edges[:, 0]])
            d = np.where(fixed[:, None], d, 0.5 * d + 0.5 * near / degree)
        deltas[name] = d + (np.einsum("ij,ijk->ik", seat_share, d[seat]) - d) * ride[:, None]
    side = np.sign(probe[:, 0])
    inward = sum(np.maximum(-side * d[:, 0], 0.0) for d in deltas.values())
    room = np.minimum(1.0, (side * base[:, 0] - 0.0006) / np.maximum(inward, 1e-9))
    for d in deltas.values():
        d[:, 0] = np.where(side * d[:, 0] < 0.0, d[:, 0] * room, d[:, 0])

    obj.shape_key_add(name="Basis", from_mix=False)
    for name in morphs:
        key = obj.shape_key_add(name=name, from_mix=False)
        key.data.foreach_set("co", (base + deltas[name]).astype(np.float32).reshape(-1))
        key.value = 0.0
    me.shape_keys.use_relative = True

    for point in np.unique(hold[fixed], axis=0):
        part = np.nonzero((hold == point).all(1))[0]
        weights = {}
        for v, s in zip(corner[part[0]], share[part[0]]):
            for bone, w in ref.vert_weights[v]:
                weights[bone] = weights.get(bone, 0.0) + w * s
        best = sorted(weights.items(), key=lambda b: -b[1])[:4]
        for group in obj.vertex_groups:
            group.remove(part.tolist())
        for bone, w in best:
            obj.vertex_groups[bone].add(part.tolist(), w / sum(b[1] for b in best), "REPLACE")


def quiet_rims(obj):
    """
    Take the baked outline from the undersides of rims that stand off. From above only a hair of it
    would show along the edge, less than a pixel wide, and look like a row of dots.
    """
    me = obj.data
    ink, quiet = me.color_attributes.active_color, me.attributes[QUIET]
    for face in me.polygons:
        if quiet.data[face.index].value:
            for i in face.loop_indices:
                ink.data[i].color = (*ink.data[i].color[:3], 0.0)
    me.attributes.remove(quiet)


def _shares(p, tri):
    """Barycentric shares of a point on a triangle."""
    a, b, c = tri
    m = np.stack([b - a, c - a], axis=1)
    v, w = np.linalg.lstsq(m, p - a, rcond=None)[0]
    k = np.clip([1.0 - v - w, v, w], 0.0, 1.0)
    return k / k.sum()


def test_bodies(ref):
    """
    The bodies of the export check without the toenails. A nail is a pair of loose sheets on the toe that
    look opposite ways. In front of the toes the check would take whichever comes first, and report
    points of the toe box as buried in the foot.
    """
    tris = np.array(ref.tris, dtype=int)
    part = np.arange(len(ref.verts))
    while True:                              # spread the lowest vertex number through every loose part
        before = part.copy()
        np.minimum.at(part, tris, part[tris].min(1)[:, None])
        if (part == before).all():
            break
    size = np.bincount(part[tris[:, 0]], minlength=len(part))
    skin = tris[size[part[tris[:, 0]]] > 40].tolist()
    bodies = {"body_bvh": ref.verts, "extreme_bvh": ref.extreme_verts,
              "tall_slender_bvh": ref.tall_slender_verts, "athletic_curvy_bvh": ref.athletic_curvy_verts}
    return {name: BVHTree.FromPolygons(verts, skin) for name, verts in bodies.items()}
