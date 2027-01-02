"""
tailored_bottoms.py - The patterns of trousers, shorts, bloomers, the pencil skirt and all waistbands, on the dress
form of tailoring.py.

`PIECES` names one function per item, `WAISTS` one per skirt whose panels are still cut by the older recipe in
fit_garment_to_princess.py: it adds the waistband and the bloomers. Both are called with a Tailor.
"""

import math

import numpy as np
from mathutils import Vector

import tailored_tops as tops
import waist_layers
from tailoring import PLAIN, PLAIN_SIZE, PRIMARY, SECONDARY, TRIM, Cut, Edge, Rest, Skin, Tube, arc, curve, resample, settle, smooth, tighten, unit


class Trousers(Cut):
    """
    Seat and legs as two grids "r" and "l" [row from the hem up][column], sewn together along the middle of the
    front and the back. Above the crotch a grid runs from the front seam round the hip to the back seam, below
    it round the leg, from the inner side over the front and back again. waist(degrees) and hem(outer side 0..1)
    are heights. Edges: "waist", "hem+", "hem-". band: height of a waistband that replaces the cloth there.
    """

    def __init__(self, form, waist, hem, nc=18, up=8, down=8, rounds=34, rise=0.030, legs=None, band=None):
        self.form, self.open, self.arms, self.names, self.where = form, False, (), ("r", "l"), "whole"
        self.skin = form.whole
        t = form.t
        fa, fz, fx = form.arm_share[t].mean(1), form.v[t][:, :, 2].mean(1), form.v[t][:, :, 0].mean(1)
        waist = waist if callable(waist) else (lambda d, z=waist: z)
        hem = hem if callable(hem) else (lambda o, z=hem: z)
        bottom = form.whole.hit((0.0, 0.004, 0.60), (0.0, 0.0, 1.0), 0.5)
        self.fork = np.array([0.0, bottom[1], bottom[2]])
        front, back = (self._seam(y, waist(d)) for y, d in ((1.0, 0.0), (-1.0, 180.0)))
        self.q, self.n, grids, held = {}, {}, [], []
        for k, s in (("r", 1), ("l", -1)):
            skin = Skin(form.v, t, form.n, np.nonzero((fa < 0.5) & (fz < 1.10) & (fx * s > -0.004))[0])
            f, b = resample(front, up + 1), resample(back, up + 1)          # from the waist down to the fork
            side = lambda g, o: np.array([s * math.sin(math.pi * g), math.cos(math.pi * g), 0.0])
            rows = []
            for r in range(up + 1):
                x = r / float(up)
                row = [f[r]]
                for c in range(1, nc):
                    g = c / float(nc)
                    w = (1.0 - math.sin(math.pi * g)) ** 1.5
                    end = f[r, 2] if g < 0.5 else b[r, 2]
                    z = end * w + (waist(180.0 * g) + (self.fork[2] + rise - waist(180.0 * g)) * x) * (1.0 - w)
                    if r == 0:
                        z = waist(180.0 * g)
                    cy, d = form.axis_y(z), side(g, 0)
                    row.append(form._cast(skin, np.array([0.0, cy, z]) + 0.45 * d, -d))
                rows.append(row + [b[r]])
            top = self.fork[2] - 0.012
            hang = np.linspace(0.0, 1.0, down + 1)[1:] if legs is None else np.asarray(legs, dtype=float)
            for x in hang:
                rows.append(leg_ring(form, s, lambda o, x=x: top + rise * o * (1.0 - x) ** 2 + (hem(o) - top) * x, nc))
            q = np.array(rows, dtype=float)
            q[up + 1:, -1] = q[up + 1:, 0]
            keep = np.zeros(q.shape[:2], dtype=bool)
            keep[[0, -1]] = True
            keep[:up + 1, [0, -1]] = True
            (q,), (n,) = settle([q], [keep], skin, rounds)
            if q[-1, :, 2].mean() < 0.44:                                    # long legs
                at = up + knee_rows(q[up:, :, 2].mean(1))
                a = np.minimum(at.astype(int), len(q) - 2)
                q[up:], n[up:] = (x[a] + (x[a + 1] - x[a]) * (at - a)[:, None, None] for x in (q, n))
                q[up:], n[up:] = skin.near(q[up:].reshape(-1, 3))[0].reshape(q[up:].shape), unit(n[up:])
            self.q[k], self.n[k] = q, n
        for c in (0, -1):                                                    # both sides meet in one direction
            n = self.n["r"][:up + 1, c] + self.n["l"][:up + 1, c]
            n[:, 0] = 0.0
            self.n["r"][:up + 1, c] = self.n["l"][:up + 1, c] = unit(n)
        down_way = unit(sum(self.n[k][up, c] for k in "rl" for c in (0, -1)) + np.array([0.0, 0.0, -0.5]))
        for k in "rl":
            self.n[k][up, 0] = self.n[k][up, -1] = down_way
            m = unit(self.n[k][up + 1:, 0] + self.n[k][up + 1:, -1])
            self.n[k][up + 1:, 0] = self.n[k][up + 1:, -1] = m
            q, n = tighten(self.q[k], 0, False, (self.n[k],))
            q, n = tighten(q, 0, True, (n,))
            self.q[k], self.n[k] = q[::-1].copy(), unit(n[::-1])
        self.up, self.nr = up + 1, len(self.q["r"]) - 1
        self.cross = self.nr - self.up                                       # the row of the fork
        self.bare = self.nr - (waist_layers.end_cloth(self, band) if band else 0)      # no cloth above this row
        self.off = {k: np.zeros(self.q[k].shape[:2]) for k in self.names}
        self.move = {k: np.zeros_like(self.q[k]) for k in self.names}

    def _seam(self, y, z):
        """Middle line of the front (y = 1) or the back from the height z down to the fork."""
        form, out = self.form, []
        for x in np.linspace(0.0, 1.0, 40):
            a = 0.5 * math.pi * smooth(0.35, 1.0, x)
            at = np.array([0.0, 0.0, z + (self.fork[2] + 0.030 - z) * min(1.0, x / 0.85)])
            at[1] = form.axis_y(at[2]) * (1.0 - x) + self.fork[1] * x
            d = np.array([0.0, y * math.cos(a), -math.sin(a)])
            out.append(form._cast(form.whole, at + 0.35 * d, -d))
        out = np.array(out + [self.fork])
        out[:, 0] = 0.0
        return out

    def puff(self, fn):
        """Width of the legs: fn(height, outer side 0..1, angle round the leg). It fades out where the legs meet."""
        for k, s in (("r", 1), ("l", -1)):
            q = self.q[k]
            c = leg_axis(self.form, s, q[..., 2])
            a = np.arctan2(q[..., 1] - c[..., 1], s * (q[..., 0] - c[..., 0]))
            self.off[k] = self.off[k] + fn(q[..., 2], 0.5 + 0.5 * np.cos(a), a)
        return self.part()

    def part(self, gap=0.0016):
        """Keep the two legs on their own sides."""
        for k, s in (("r", 1), ("l", -1)):
            self.move[k][:] = 0.0
            x = self.points(k)[:self.cross, :, 0] * s
            self.move[k][:self.cross, :, 0] = s * np.maximum(gap - x, 0.0)
        return self

    def edge(self, which):
        p, n, q = ({k: f(k) for k in self.names} for f in (self.points, lambda k: self.n[k], lambda k: self.q[k]))
        if which == "waist":
            ring = lambda x, r: np.vstack([x["r"][r], x["l"][r][::-1][1:-1]])
            return Edge(ring(p, -1), ring(p, -2), unit(ring(n, -1)), ring(q, -1), True)
        k = "r" if which == "hem+" else "l"
        return Edge(p[k][0, :-1], p[k][1, :-1], unit(n[k][0, :-1]), q[k][0, :-1], True)

    def sew(self, t, pal=PRIMARY, mat="mat_cloth", v=(-0.76, -0.17), u=0.5):
        """pal and mat may be functions (height, outer side 0..1) of the middle of a face."""
        for k, s in (("r", 1), ("l", -1)):
            p, q = self.points(k), self.q[k]
            way = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=2).mean(1))])
            vv = v[1] + (v[0] - v[1]) * way / way[-1]
            uv = np.stack(np.broadcast_arrays(np.linspace(0.0, u, q.shape[1])[None], vv[:, None]), axis=-1)
            out = np.abs(np.linspace(-1.0, 1.0, q.shape[1]))
            pick = lambda f: (lambda r, c: f(q[r:r + 2, c:c + 2, 2].mean(), 1.0 - out[c:c + 2].mean())) if callable(f) else f
            stuff = lambda r, c: None if r + self.cross >= self.bare else pick(mat)(r + self.cross, c) if callable(mat) else mat
            with t.on("whole"):
                ids = t.cloth(p[self.cross:], uv[self.cross:], self.n[k][self.cross:], pal if not callable(pal) else (lambda r, c: pick(pal)(r + self.cross, c)),
                              stuff, foot=q[self.cross:])
            if self.bare < self.nr:
                t.sunk.append((ids[self.bare - self.cross], self.n[k][self.bare]))
            with t.on("leg+" if s > 0 else "leg-"):
                t.cloth(p[:self.cross + 1], uv[:self.cross + 1], self.n[k][:self.cross + 1], pick(pal), pick(mat), foot=q[:self.cross + 1])
        return self


def leg_axis(form, s, z):
    """Middle of the leg at the height z."""
    j = [form.joint[s][k] for k in ("ankle", "knee", "hip")]
    return np.stack([np.interp(z, [x[2] for x in j], [x[i] for x in j]) for i in range(3)], axis=-1)


def knee_rows(z):
    """
    For even rows at the heights z of a long leg: between which of them they should lie instead, as row numbers with
    fractions. Closer together at the knee, which bends within a few centimetres, for that farther apart along thigh and calf.
    """
    i = np.arange(len(z), dtype=float)
    x = np.linspace(0.0, i[-1], 600)
    h = np.interp(x, i, z)
    way = np.cumsum(1.0 + 1.4 * np.exp(-((h - 0.525) / 0.045) ** 2) + 0.35 * smooth(0.30, 0.22, h) + 0.35 * smooth(0.70, 0.78, h))
    return np.interp(np.linspace(way[0], way[-1], len(z)), way, x)


def leg_ring(form, s, z, n, skin=None):
    """Points round a leg from the inner side over the front; z: height, or a function of the outer side 0..1."""
    row = []
    for c in range(n + 1):
        a = 2.0 * math.pi * c / n
        h = z(0.5 - 0.5 * math.cos(a)) if callable(z) else z
        m = leg_axis(form, s, h)
        m[2] = h
        d = np.array([-s * math.cos(a), math.sin(a), 0.0])
        row.append(form._cast(skin or form.leg[s], m + 0.14 * d, -d))
    return np.array(row)


def leg_part(t, s):
    return t.on("leg+" if s > 0 else "leg-")


def _hems(t, cut, width=None, pal=SECONDARY, cord=None, radius=0.0020, lip=SECONDARY, **more):
    for s, e in ((1, cut.edge("hem+")), (-1, cut.edge("hem-"))):
        with leg_part(t, s):
            t.lip(e, pal=lip)
            if width:
                t.band(e, width, pal, **more)
            if cord is not None:
                t.piping(e, radius, cord)


def _belt_of_cloth(t, e, width, pal, **more):
    """The band at the waist. The cloth below it ends under it, and what else lies there follows it."""
    first = len(t.foot)
    t.band(e, width, pal, **more)
    t.waists.append((first, len(t.foot)))
    for row, n in t.sunk:
        waist_layers.sink(row, n)


def _waist(t, cut, width, pal=SECONDARY, cord=None, radius=0.0014, **more):
    e = cut.edge("waist")
    with t.on("whole"):
        t.lip(e, thick=0.0014, fold=True)                             # folded: a flat one comes through where the waist bends
        if width:
            _belt_of_cloth(t, e, width, pal, **more)
        if cord is not None:
            t.piping(e, radius, cord)


def skirt_skin(t):
    """The panels that the older recipe has cut, as something to lay cloth on."""
    bm = t.gb.bm
    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    v = np.array([x.co[:] for x in bm.verts])
    tris = [(i[0], i[k], i[k + 1]) for i in ([x.index for x in face.verts] for face in bm.faces if not face.verts[0][t.layer]) for k in range(1, len(i) - 1)]
    tris = np.array(tris)
    mid = v[tris].mean(1)
    out = np.cross(v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]])
    turn = (out * mid)[:, :2].sum(1) < 0.0
    tris[turn] = tris[turn][:, ::-1]
    return Skin(v, tris)


def press(t, low, high, bridge=0.0022, top=None, row=True):
    """
    Make the panels of the older recipe hang like cloth: they span the cleft of the seat, and their upper edge lies
    flat below a waistband from `low` to `high`, there at most `bridge` over the furrow of the back.
    `top` is the height of their upper edge. row: two rows of points just below the band let them fall from under it and keep
    them off the belly, not for ruffles and plates that stand out at once.
    """
    hull, form = Hull(t.form), t.form
    cloth = waist_layers.panels(t.gb, t.layer) if row else set()
    t.rows = [z for z in (low - 0.004, low - 0.024) if row and waist_layers.cut_row(t.gb, cloth, z)]
    for vert in t.gb.bm.verts:
        if vert[t.layer] or vert.co.z < 0.72:
            continue
        vert.co.z = min(vert.co.z, top or high - 0.012)
        p = np.array(vert.co[:])
        q, n, _, _ = form.whole.near(p)
        z = round(min(p[2], 1.0) / 0.004) * 0.004 + 1.3e-5
        o = np.array([0.0, form.axis_y(z)])
        d = p[:2] - o
        edge = hull.at(math.degrees(math.atan2(d[0], d[1])), z)[:2] - o
        want = np.linalg.norm(edge) + min(0.022, float(((p - q[0]) * n[0]).sum()))
        now = np.linalg.norm(d)
        flat = float(smooth(low - 0.022, low - 0.005, p[2]) if vert in cloth else smooth(low - 0.014, low + 0.003, p[2]))
        skin = np.linalg.norm(form.around(math.degrees(math.atan2(d[0], d[1])), z, form.whole)[:2] - o) if flat > 0.0 else 0.0
        over = 0.0042 + 0.0005 * vert[t.gb.slayer] + 0.0024 * float(smooth(low + 0.006, low - 0.003, p[2])) * (vert in cloth)      # room for a blouse
        r = max(now, want) * (1.0 - flat) + (min(np.linalg.norm(edge), skin + bridge) + over) * flat
        vert.co.x, vert.co.y = o + d / now * r


def waistband(t, low, high, pal=SECONDARY, cord=TRIM, mat="mat_cloth", off=0.0002, flare=0.0040, nc=44, most=0.030, gap=0.0014):
    """Firm band at the top of a skirt, over the upper edge of its panels."""
    band = Tube(t.form, lambda d: low, lambda d: high, nc=nc, nr=3)
    band.ease(lambda q: t.off + off + flare * smooth(0.45 * high + 0.55 * low, low, q[:, 2])).taut(0.0075, rounds=20, edges=1.0)
    lie = band.off["all"].copy()
    rest = Rest(skirt_skin(t))
    above, edge = (x.reshape(lie.shape) for x in waist_layers.above(rest, t.form.whole, band.points("all").reshape(-1, 3)))
    band.over(rest, gap)
    band.off["all"][above] = np.maximum(lie, edge + gap)[above]
    band.off["all"][:2] += np.array([[0.0038], [0.0008]])              # the lower edge stands clear of the pleats
    off = np.minimum(band.off["all"], most)[:, :-1]                   # a firm band follows the panels in one even line
    off = np.max([np.roll(off, k, 1) for k in (-2, -1, 0, 1, 2)], axis=0)
    for _ in range(6):
        off = 0.25 * np.roll(off, 1, 1) + 0.5 * off + 0.25 * np.roll(off, -1, 1)
    band.off["all"] = np.maximum(np.concatenate([off, off[:, :1]], axis=1), lie)
    t.sublayer = 6
    first = len(t.foot)
    t.top(band, pal, mat)
    t.waists.append((first, len(t.foot)))
    t.laid = t.laid[-1:]                                              # what follows lies on the band, not on the bloomers
    t.lie_on_cloth()
    for which in ("top", "hem"):
        e = band.edge(which)
        t.lip(e, thick=0.0012, depth=0.009 if which == "top" else 0.003, pal=pal, fold=which == "top")
        if cord is not None:
            t.piping(e, 0.0010 if which == "top" else 0.0014, cord, mat)
    return band


def bloomers(t, low, pal=SECONDARY, waist=0.938, hem=0.690):
    """Underwear below an open or short skirt. At its waistband, which starts at the height `low`, it lies below the panels."""
    cut = Trousers(t.form, min(waist, low + 0.006), hem, nc=14, up=6, down=4)
    cut.ease(lambda q: t.off - 0.0010)
    lie = {k: cut.off[k].copy() for k in cut.names}
    cut.taut(0.008)
    for k in cut.names:                                               # no spanning of hollows where the panels are pressed to her
        cut.off[k] += (lie[k] - cut.off[k]) * smooth(low - 0.032, low - 0.010, cut.q[k][..., 2])
    cut.puff(lambda z, o, a: 0.0060 * np.sin(math.pi * smooth(hem, 0.82, z)) * o)
    waist_layers.under(cut, Rest(skirt_skin(t)), low)
    cut.sew(t, pal)
    _hems(t, cut, cord=pal, radius=0.0022, lip=pal)
    return cut


# =============================================================================
# TROUSERS AND SHORTS
# =============================================================================

def _breeches(t):
    form = t.form
    cut = Trousers(form, 0.985, 0.452, nc=18, up=9, down=10, band=0.036)
    cut.ease(t.off + 0.0012).taut(0.011)
    cut.puff(lambda z, o, a: 0.0135 * smooth(0.455, 0.56, z) * smooth(0.86, 0.66, z) * (0.35 + 0.65 * o))
    cut.sew(t)
    t.lie_on_cloth()
    _waist(t, cut, 0.036, TRIM, TRIM, flower=0.050)
    _hems(t, cut, 0.034, TRIM, TRIM, 0.0020, flower=0.050, lift=0.0022)      # clear of the cloth that makes room for a bent knee
    for s in (1, -1):                                                 # buttoned fall at the front, three buttons at the knee
        with t.on("whole"):
            line = form.lay([form.front(s * x, z) for x, z in ((0.060, 0.942), (0.058, 0.915), (0.046, 0.884), (0.0, 0.876))], 24, form.whole)
            t.strap(line, 0.0052, 0.0012, pal=TRIM, keep=12)
            for z in (0.932, 0.906):
                at, n = t.base.project(form.front(s * 0.044, z))
                t.button(at, n, 0.0062)
        with leg_part(t, s):
            for z in (0.506, 0.526, 0.546):
                m = leg_axis(form, s, z)
                d = np.array([s * 0.95, 0.31, 0.0])
                at, n = t.base.project(form._cast(form.leg[s], m + 0.14 * d, -d) + d * 0.010)
                t.button(at, n, 0.0054)


def _bloomers(t):
    form = t.form
    cut = Trousers(form, 0.960, 0.668, nc=32, up=7, down=8, band=0.032)
    cut.ease(t.off + 0.0012).taut(0.011)
    ball = lambda z: np.sin(math.pi * smooth(0.664, 0.900, z)) ** 0.8
    cut.puff(lambda z, o, a: ball(z) * (0.0290 * (0.22 + 0.78 * o) + 0.0052 * np.cos(8.0 * a) * (0.3 + 0.7 * o)))
    cut.sew(t)
    t.lie_on_cloth()
    _waist(t, cut, 0.032, SECONDARY, SECONDARY)
    _hems(t, cut, 0.016, SECONDARY, None)
    for s in (1, -1):
        ring = leg_ring(form, s, 0.672, 24)[:-1]
        n = form.leg[s].near(ring)[1]
        before, t.base = t.base, Rest(form.whole, 0.0020)
        with leg_part(t, s):
            t.frill(ring + n * (t.off + 0.0012), n, np.array([0.0, 0.0, -1.0]), 0.034, 12, 0.0050, rows=2, per_wave=4, pal=SECONDARY, mat="mat_sheer",
                    closed=True, foot=ring, rest=True, flare=0.25)
        t.base = before
        with leg_part(t, s):
            d = unit(np.array([s * 0.9, 0.44, 0.0]))
            at, n = t.base.project(form._cast(form.leg[s], leg_axis(form, s, 0.676) + 0.14 * d, -d) + d * 0.008)
            t.bow(at + n * 0.0010, n, (0.0, 0.0, 1.0), 0.020, pal=TRIM, knot=TRIM, tails=1.3)


def _sash_trousers(t):
    form = t.form
    cut = Trousers(form, 0.990, 0.112, nc=18, up=9, down=14)
    cut.ease(t.off + 0.0012).taut(0.011)
    cut.puff(lambda z, o, a: (0.040 * smooth(0.80, 0.12, z) ** 1.25) * (0.40 + 0.60 * o) * (1.0 + 0.05 * np.cos(6.0 * a)))
    cut.sew(t, lambda z, o: PRIMARY)
    t.lie_on_cloth()
    _waist(t, cut, 0.0)
    _hems(t, cut, 0.032, TRIM, TRIM, 0.0022, flower=0.050, lift=0.0018)
    e = cut.edge("waist")
    with t.on("whole"):                                               # the sash: three folds of cloth round the waist
        for k, (drop, wide, thick) in enumerate(((0.014, 0.030, 0.0010), (0.060, 0.030, 0.0012), (0.037, 0.036, 0.0016))):
            tilt = 0.0035 * np.sin(np.arange(len(e.q)) / float(len(e.q)) * 2.0 * math.pi + 1.9 * k)
            path = form.whole.near(e.q - np.array([0.0, 0.0, 1.0]) * (drop + tilt)[:, None])[0]
            t.strap(path, wide, thick, closed=True, pal=SECONDARY)
    gb = t.gb
    for deg, long in ((58.0, 0.50), (-58.0, 0.34)):                   # its ends hang free
        rows = []
        a = math.radians(deg)
        for f in (0.0, 0.04, 0.10, 0.22, 0.36, 0.52, 0.68, 0.84, 1.0):
            row = []
            for c in range(5):
                x = a + (c / 4.0 - 0.5) * (0.16 + 0.14 * f)
                q = form.around(math.degrees(x), 0.905, form.whole)
                out = np.array([math.sin(x), math.cos(x), 0.0])
                p = np.array([q[0], q[1], 0.926 - long * f - 0.018 * f * abs(c / 4.0 - 0.5)]) + out * (t.off + 0.0020 + 0.0075 * smooth(0.0, 0.10, f) + 0.040 * f + 0.0030 * math.cos(math.pi * c) * f)
                row.append(Vector(p))
            rows.append(row)
        gb.add_quad_grid(rows, mat="mat_cloth", uv2=(1.0, 0.0), uv2_fn=lambda co, u, v: (0.0, 1.0) if v > 0.86 else (1.0, 0.0),
                         uv_y_range=(0.30, 0.82), wtag=1, double_sided=True)
        with t.on("whole"):
            at, n = t.base.project(form.around(deg, 0.850, form.whole))
            t.bow(at + n * 0.0135, n, (0.0, 0.0, 1.0), 0.019, pal=SECONDARY, knot=TRIM, tails=0.0)
    return 0.90, 0.36, 1.30, 0.28


def _minishorts(t):
    form = t.form
    cut = Trousers(form, 0.958, 0.712, nc=18, up=9, down=4, band=0.030)
    cut.ease(t.off + 0.0014).taut(0.012)
    cut.puff(lambda z, o, a: 0.0060 * smooth(0.82, 0.72, z) * (0.3 + 0.7 * o))
    cut.sew(t)
    t.lie_on_cloth()
    _waist(t, cut, 0.030, SECONDARY, TRIM)
    _hems(t, cut, 0.024, SECONDARY, TRIM, 0.0016, lift=0.0020)
    with t.on("whole"):
        for s in (1, -1):
            for z in (0.878, 0.912):
                at, n = t.base.project(form.front(s * 0.030, z))
                t.button(at, n, 0.0064)
            t.strap(form.lay([form.front(s * 0.056, 0.926), form.front(s * 0.084, 0.900), form.flank(s, 0.040, 0.888)], 14, form.whole), 0.0046, 0.0012, pal=TRIM, keep=8)


def _hotpants(t):
    form = t.form
    cut = Trousers(form, lambda d: 0.916 - 0.010 * math.cos(math.radians(d)) ** 2 * (abs(d) < 90.0), 0.722, nc=18, up=8, down=4, band=0.024)
    cut.ease(t.off + 0.0014).taut(0.014)
    cut.puff(lambda z, o, a: 0.0050 * smooth(0.82, 0.73, z) * (0.3 + 0.7 * o))
    cut.sew(t)
    t.lie_on_cloth()
    _waist(t, cut, 0.024, SECONDARY, SECONDARY)
    _hems(t, cut, 0.026, SECONDARY, SECONDARY, 0.0020, lift=0.0030)
    with t.on("whole"):
        at, n = t.base.project(form.front(0.0, 0.894))
        t.button(at, n, 0.0076)
        for s in (1, -1):                                             # belt loops and pockets
            t.strap([form.front(s * 0.050, z) for z in np.linspace(0.882, 0.914, 7)], 0.0076, 0.0022, pal=SECONDARY, keep=4)
            t.strap(form.lay([form.front(s * 0.060, 0.882), form.front(s * 0.084, 0.860), form.flank(s, 0.036, 0.852)], 14, form.whole), 0.0036, 0.0010, pal=SECONDARY, keep=8)


def _dolphin_shorts(t):
    form = t.form
    cut = Trousers(form, 0.930, lambda o: 0.722 + 0.046 * smooth(0.35, 1.0, o) ** 1.3, nc=20, up=8, down=4, band=0.022)
    cut.ease(t.off + 0.0014).taut(0.014)
    cut.puff(lambda z, o, a: 0.0070 * smooth(0.84, 0.73, z) * (0.25 + 0.75 * o))
    cut.sew(t)
    t.lie_on_cloth()
    _waist(t, cut, 0.022, SECONDARY, SECONDARY)
    _hems(t, cut, 0.013, SECONDARY, SECONDARY, 0.0016)
    for s in (1, -1):                                                 # stripe down the side
        k = "r" if s > 0 else "l"
        c = cut.q[k].shape[1] // 2
        with t.on("whole"):
            t.strap(resample(cut.points(k)[1:-2, c], 26), 0.0150, 0.0012, pal=SECONDARY, keep=14)
    with t.on("whole"):
        at, n = t.base.project(form.front(0.0, 0.918))
        t.bow(at + n * 0.0010, n, (0.0, 0.0, 1.0), 0.016, pal=SECONDARY, knot=SECONDARY, tails=1.8)


def _leggings(t):
    form = t.form
    wide = lambda f: 0.032 + 0.016 * max(0.0, math.cos(2.0 * math.pi * f)) ** 6
    cut = Trousers(form, lambda d: 0.968 - 0.016 * max(0.0, math.cos(math.radians(d))) ** 2, 0.096, nc=18, up=9, down=17, band=wide)
    cut.ease(t.off + 0.0004).taut(0.010)
    cut.part()
    cut.sew(t)
    t.lie_on_cloth()
    _waist(t, cut, wide, SECONDARY, TRIM, steps=4)
    _hems(t, cut, 0.036, TRIM, None, lift=0.0028)
    for s in (1, -1):
        k = "r" if s > 0 else "l"
        c = cut.q[k].shape[1] // 2
        with t.on("whole"):
            t.strap(cut.points(k)[2:-4, c], 0.0135, 0.0015, pal=TRIM)      # row for row with the cloth, or it comes through at the knee


# =============================================================================
# PENCIL SKIRT
# =============================================================================

class Hull:
    """The body at any height as a cloth sees it that is stretched round both legs."""

    def __init__(self, form):
        t = form.t[form.arm_share[form.t].mean(1) < 0.5]
        e = np.unique(np.sort(np.vstack([t[:, :2], t[:, 1:], t[:, ::2]]), axis=1), axis=0)
        self.form, self.a, self.b, self.rings = form, form.v[e[:, 0]], form.v[e[:, 1]], {}

    def at(self, degrees, z):
        if z not in self.rings:
            a, b = self.a, self.b
            i = (a[:, 2] - z) * (b[:, 2] - z) < 0.0
            f = ((z - a[i, 2]) / (b[i, 2] - a[i, 2]))[:, None]
            p = sorted(map(tuple, (a[i] + (b[i] - a[i]) * f)[:, :2]))
            turn = lambda o, x, y: (x[0] - o[0]) * (y[1] - o[1]) - (x[1] - o[1]) * (y[0] - o[0])
            out = []
            for line in (p, p[::-1]):
                h = []
                for x in line:
                    while len(h) > 1 and turn(h[-2], h[-1], x) <= 0.0:
                        h.pop()
                    h.append(x)
                out += h[:-1]
            self.rings[z] = np.array(out)
        h, o = self.rings[z], np.array([0.0, self.form.axis_y(z)])
        d = np.array([math.sin(math.radians(degrees)), math.cos(math.radians(degrees))])
        side = (h - o) @ np.array([d[1], -d[0]])
        best = 0.0
        for k in range(len(h)):
            s0, s1 = side[k - 1], side[k]
            if s0 * s1 <= 0.0 and s0 != s1:
                best = max(best, float(((h[k - 1] + (h[k] - h[k - 1]) * s0 / (s0 - s1)) - o) @ d))
        return np.array([o[0] + d[0] * best, o[1] + d[1] * best, z])


def _pencil_skirt(t):
    form, hull = t.form, Hull(t.form)
    slit, top, hem, waist = -34.0, 0.700, 0.460, 0.972
    heights = np.concatenate([[waist], np.linspace(waist - 0.036 + waist_layers.OVERLAP, 0.84, 6), np.linspace(0.84, top, 6)[1:], np.linspace(top, hem, 9)[1:]])
    n = 46
    q, p, m = [], [], []
    for z in heights:
        gap = 15.0 * smooth(top, hem, z) ** 0.7
        deg = slit + gap + (360.0 - 2.0 * gap) * np.linspace(0.0, 1.0, n + 1)
        ring = np.array([hull.at(d, float(z)) for d in deg])
        q.append(ring)
    q = np.array(q)
    closed = heights >= top - 1e-9
    for _ in range(4):                                                # without the small steps of the slices
        q[1:-1] = 0.25 * q[:-2] + 0.5 * q[1:-1] + 0.25 * q[2:]
    along = np.empty_like(q)
    along[:, 1:-1] = q[:, 2:] - q[:, :-2]
    along[:, 0], along[:, -1] = q[:, 1] - q[:, 0], q[:, -1] - q[:, -2]
    along[closed, 0] = along[closed, -1] = (q[:, 1] - q[:, -2])[closed]
    m = unit(np.cross(along, np.array([0.0, 0.0, 1.0])))
    m = m * np.sign((m * (q - np.array([0.0, 0.0, 0.0])))[..., :2].sum(-1).mean())
    high = t.off + 0.0018 + 0.0022 * smooth(0.955, 0.945, heights) + 0.0043 * smooth(0.90, 0.80, heights)      # room for a blouse, but not inside a corset
    q[closed, -1] = q[closed, 0]
    p = q + m * high[:, None, None]
    foot = form.whole.near(q.reshape(-1, 3))[0].reshape(q.shape)
    way = (heights[0] - heights) / 0.70
    uv = np.stack(np.broadcast_arrays(np.linspace(0.0, 1.0, n + 1)[None], (-0.76 + 0.58 * way / way[-1])[:, None]), axis=-1)
    with t.on("whole"):
        t.cloth(p, uv, m, PRIMARY, lambda r, c: "mat_cloth" if r else None, foot=foot)      # the band replaces the top
    t.lie_on_cloth()
    first = int(np.nonzero(closed)[0][-1])
    edge = lambda a, b, c, k: Edge(a, b, unit(c), k, False)
    left, right = (edge(p[first:, i], p[first:, j], m[first:, i], foot[first:, i]) for i, j in ((0, 1), (-1, -2)))
    low = Edge(p[-1], p[-2], m[-1], foot[-1], False)
    ring = Edge(p[0, :-1], p[1, :-1], m[0, :-1], foot[0, :-1], True)
    with t.on("whole"):
        t.lip(ring, thick=0.0014, fold=True)
        _belt_of_cloth(t, ring, 0.036, TRIM, flower=0.050)
        t.piping(ring, 0.0014, TRIM)
        t.lip(low)
        t.band(low, 0.024, TRIM, flower=0.050, lift=0.0024, steps=4, fine=2)
        t.piping(low, 0.0020, TRIM)
        for e in (left, right):
            t.lip(e)
            t.band(e, 0.012, TRIM, lift=0.0016)
            t.piping(e, 0.0016, TRIM)
        on = lambda d, z: t.base.project(hull.at(d, z) + np.array([math.sin(math.radians(d)), math.cos(math.radians(d)), 0.0]) * 0.008)
        for dip, z0 in ((0.030, 0.752), (0.050, 0.756)):              # gold chain over the top of the slit
            pts = [on(d, z0 - dip * math.sin(math.pi * f)) for f, d in zip(np.linspace(0, 1, 15), np.linspace(slit - 26.0, slit + 26.0, 15))]
            t.rope(np.array([a + b * 0.0016 for a, b in pts]), np.array([b for _, b in pts]), 0.0016, TRIM, "mat_metal", sides=5)
        for d in (slit - 26.0, slit + 26.0):
            at, b = on(d, 0.754)
            t.button(at, b, 0.0070)
        at, b = on(slit, 0.716)
        t.gem(at + b * 0.0016, b, (0.0, 0.0, 1.0), 0.0080, 0.0100, 0.0050, pal=SECONDARY)


PIECES = {
    "bottom_04b_aristocrat_knee_breeches": _breeches,
    "bottom_05b_lace_pumpkin_bloomers": _bloomers,
    "bottom_08a_swashbuckler_sash_trousers": _sash_trousers,
    "bottom_10b_highwaist_minishorts": _minishorts,
    "bottom_11a_cuffed_satin_hotpants": _hotpants,
    "bottom_11b_dolphin_racing_shorts": _dolphin_shorts,
    "bottom_12a_sideslit_pencil_skirt": _pencil_skirt,
    "bottom_12b_sleek_riding_leggings": _leggings,
}


# =============================================================================
# WAISTS OF THE SKIRTS
# =============================================================================

def _ballgown_waist(t):
    press(t, 0.903, 0.932, row=False)
    waistband(t, 0.903, 0.932, TRIM, TRIM, flare=0.0140, nc=52, most=0.039, gap=0.0032)


def _skort_waist(t):
    press(t, 0.922, 0.988)
    bloomers(t, 0.922)
    waistband(t, 0.922, 0.988)


def _riding_waist(t):
    press(t, 0.932, 0.982)
    bloomers(t, 0.932)
    waistband(t, 0.932, 0.982, TRIM, TRIM)


def _handkerchief_waist(t):
    press(t, 0.932, 0.988, 0.0060, 0.9370)
    bloomers(t, 0.932, PRIMARY)
    waistband(t, 0.932, 0.984, TRIM, TRIM, flare=0.0030)


def _idol_waist(t):
    press(t, 0.918, 0.986)
    bloomers(t, 0.918)
    waistband(t, 0.918, 0.986, PRIMARY, SECONDARY)
    with t.on("whole"):
        p = t.form.around(-64.0, 0.952, t.form.whole)
        t.strap([t.base.project(t.form.around(d, 0.952, t.form.whole))[0] for d in np.linspace(-98.0, -34.0, 20)], 0.020, 0.0018, pal=SECONDARY, keep=10)
        t.buckle(p, (1.0, 0.0, 0.0), 0.020, 0.028, 0.0034, 0.0028, lift=0.0020)


def _micromini_waist(t):
    press(t, 0.912, 0.966)
    bloomers(t, 0.912)
    waistband(t, 0.912, 0.966, PRIMARY, None, flare=0.0055)
    form = t.form
    tilt = lambda d: 0.927 - 0.005 * math.cos(math.radians(d - 28.0))
    with t.on("whole"):                                               # belt that hangs to one side, with a ring as clasp
        ring = [form.around(d, tilt(d), form.whole) for d in np.linspace(-180.0, 180.0, 60, endpoint=False)]
        t.strap(ring, 0.019, 0.0022, closed=True, pal=SECONDARY)
        at, n = t.base.project(form.around(28.0, tilt(28.0), form.whole))
        side = unit(np.cross(np.array([0.0, 0.0, 1.0]), n))
        a = 2.0 * math.pi * np.arange(14) / 14.0
        t._hold = at
        t.rope(at + n * 0.0024 + 0.0130 * (np.cos(a)[:, None] * side + np.sin(a)[:, None] * np.array([0.0, 0.0, 1.0])), n, 0.0020, TRIM, "mat_metal", sides=6, closed=True)
        t._hold = None


def _tiered_waist(t):
    press(t, 0.912, 0.962)
    waistband(t, 0.912, 0.962, SECONDARY, TRIM)


def _tasset_waist(t):
    press(t, 0.918, 0.988, row=False)
    bloomers(t, 0.918, PRIMARY)
    gb = t.gb                                                         # plates in three overlapping tiers that lie on the skirt
    skirt = skirt_skin(t)
    before, gb.current_slayer = gb.current_slayer, 4
    t.plates = 4
    share = np.array([-1.0, -0.86, -0.45, 0.0, 0.45, 0.86, 1.0])
    for deg in (52.0, 118.0, -52.0, -118.0):
        for k in range(3):
            z0, z1 = 0.916 - 0.086 * k, 0.916 - 0.086 * k - 0.104
            rows = []
            for f in (0.0, 0.25, 0.60, 0.88, 1.0):
                row = []
                taper = (0.35 + 0.65 * float(smooth(0.0, 0.35, f))) if k == 0 else 1.0
                for x in share:
                    d = math.radians(deg + x * (19.0 + 1.5 * k))
                    z = z0 + (z1 - z0) * f + 0.016 * f * abs(x) ** 2.0
                    way = np.array([math.sin(d), math.cos(d), 0.0])
                    hit = skirt.hit(np.array([0.0, 0.0, z]) + 0.60 * way, -way, 0.6)
                    hit = np.array([0.0, 0.0, z]) + 0.15 * way if hit is None else np.asarray(hit)
                    row.append(Vector(hit + way * ((0.0065 + 0.0032 * (2 - k) + 0.0060 * f + 0.0055 * (1.0 - x * x)) * taper)))
                rows.append(row)
            gb.add_quad_grid(rows, mat="mat_metal", uv2=(0.0, 0.0), uv2_fn=lambda co, u, v: (0.0, 1.0) if (v > 0.76 or u < 0.15 or u > 0.84) else (0.0, 0.0),
                             uv_y_range=(0.0, 0.10), wtag=1, double_sided=True)
    gb.current_slayer = before
    waistband(t, 0.918, 0.988, TRIM, TRIM, "mat_metal", flare=0.0050)
    with t.on("whole"):
        at, n = t.base.project(t.form.front(0.0, 0.946))
        t.gem(at + n * 0.0006, n, (0.0, 0.0, 1.0), 0.0100, 0.0110, 0.0030, pal=PRIMARY)


# Least distance to the skin of the panels, so that the band can cover their top. Other skirts: 2.2 mm.
BELOW_A_WAISTBAND = {"bottom_07b_arcane_ombre_handkerchief": 0.0050}
WAISTS = {
    "bottom_01a_highlow_ballgown_skirt": _ballgown_waist,
    "bottom_02b_boxpleat_laced_skort": _skort_waist,
    "bottom_03a_centersplit_riding_skirt": _riding_waist,
    "bottom_06a_armored_tasset_skirt": _tasset_waist,
    "bottom_07b_arcane_ombre_handkerchief": _handkerchief_waist,
    "bottom_09a_pleated_idol_miniskirt": _idol_waist,
    "bottom_09b_belted_aline_micromini": _micromini_waist,
    "bottom_10a_tiered_frill_miniskirt": _tiered_waist,
}
