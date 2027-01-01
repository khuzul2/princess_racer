#!/usr/bin/env python3
"""
Stockings, gloves and winged pumps of the Starbloom set (platinum, set Aurora).

`fit_garment_to_princess.py` adds `LIMBS` to the patterns of tailored_limbs.py and `SHOES` to those of shoe_lasts.py. The pieces
are sewn on the same dress form and the same lasts as the others. Only their colours, texture places and ornaments are their own.
Stockings and shoes use the second texture of the set, which runs around a limb without a seam (see starbloom_shapes.py).
"""
import contextlib
import math

import numpy as np
from mathutils import Vector

import shoe_lasts
import starbloom_kit as sk
import starbloom_shapes as shapes
import tailored_limbs as limbs
from starbloom_kit import NIGHT, TRIM, lerp, light, smoothstep
from tailored_bottoms import leg_axis, leg_part
from tailoring import unit

SHADE = (0.5, -0.5)               # stands for the cloth that gets its colours at the end, see shade()
WHITE = light(1.45, 0.94)
LAVENDER = light(1.72, 0.64)


# --- Sewing ----------------------------------------------------------------------------------------------------------------------

class _Face:
    """A new face whose corners keep the order in which they were asked for, also on the mirrored left shoe."""

    def __init__(self, face, verts):
        self.__dict__["face"] = face
        self.__dict__["loops"] = [next(loop for loop in face.loops if loop.vert is v) for v in verts]

    def __setattr__(self, name, value):
        setattr(self.face, name, value)


class Bench:
    """
    What starbloom_kit.py expects of a garment builder, for a Tailor or the kit of a shoe: both keep a record of every point,
    and the kit of a shoe mirrors the left one.
    """

    def __init__(self, kit):
        self.kit, self.bm, self.verts, self.faces = kit, self, self, self._Faces(kit)
        gb = kit.gb
        self.uv0, self.uv1, self.wtag, self.slayer, self.mat_idx = gb.uv0, gb.uv1, gb.wtag, gb.slayer, gb.mat_idx

    def new(self, p):
        return self.kit._vert(p)

    def remove(self, v):
        self.kit.bm.verts.remove(v)

    def __len__(self):
        return len(self.kit.bm.verts)

    class _Faces:
        def __init__(self, kit):
            self.kit = kit

        def new(self, verts):
            return _Face(self.kit.bm.faces.new(verts[::-1] if self.kit.side < 0 else verts), verts)


@contextlib.contextmanager
def pinned(t, at):
    """What is made in this block keeps its shape and follows the point `at` of the dress form."""
    before, t._hold = t._hold, Vector([float(x) for x in at])
    yield Bench(t)
    t._hold = before


def sheet(t, points, feet, uv, zone, outward, mat="mat_cloth", closed=True, inside=False, skip=None):
    """A cloth of the Tailor with its own texture place and colour at every corner, see starbloom_kit.grid."""
    rows = [[t._vert(p, q) for p, q in zip(row, foot)] for row, foot in zip(points, feet)]
    return sk.grid(Bench(t), rows, uv, zone, 0, 0, mat, closed, outward, inside, skip)


def new_faces(gb, first):
    gb.bm.faces.ensure_lookup_table()
    return gb.bm.faces[first:]


def shade(gb, faces, colour):
    """Gives the cloth marked with SHADE its colour at every corner: colour(point)."""
    for f in faces:
        for loop in f.loops:
            x, y = loop[gb.uv1].uv
            if abs(x - SHADE[0]) < 1e-4 and abs(y - SHADE[1]) < 1e-4:
                loop[gb.uv1].uv = colour(loop.vert.co)


def limb_uv(u, row):
    """Texture place on the texture for limbs: turns around it, and a row of it. The cloth does not flutter there."""
    return u, row - 1.0


def lace_uv(u, metres):
    low, high = shapes.LIMB_LACE_V
    return limb_uv(u, low + (high - low) * metres / 0.090)


def plain_limb_uv(x, y):
    """A spot of smooth cloth. x and y only have to change across every face, or it cannot be lit."""
    low, high = shapes.LIMB_PLAIN_V
    return limb_uv(0.30 + 0.01 * x, low + (high - low) * (0.5 + 0.45 * math.sin(0.7 * y)))


def drop(bench, at, length, zone, place, sides=5):
    """A crystal drop. place: a smooth spot of the texture."""
    down = Vector((0.0, 0.0, -1.0))
    ring = [Vector((math.cos(2.0 * math.pi * k / sides), math.sin(2.0 * math.pi * k / sides), 0.0)) for k in range(sides)]
    u, v = place
    for k in range(sides):
        a, b = ring[k] * (0.26 * length), ring[(k + 1) % sides] * (0.26 * length)
        for tip, flip in ((Vector(), False), (down * length, True)):
            tri = [at + down * (0.68 * length) + a, at + down * (0.68 * length) + b, at + tip]
            made = [sk.new_vert(bench, p, 0, 0) for p in tri]
            sk.face(bench, made, [(u, v), (u + 0.002, v), (u, v + 0.002)], [zone] * 3, "mat_metal", flip=flip, flat=True)


# --- Stockings -------------------------------------------------------------------------------------------------------------------

BAND_Z = 0.5575                   # middle of the white-gold band
LACE_Z = 0.5620                   # lower edge of the lace top
COLUMNS = 3 * shapes.LACE_ARCHES


def _lace_top(t, s):
    """Lace from the band up the thigh, which closes the gap to the shortest skirts, and a ruffle that stands up from the band."""
    form, skin = t.form, t.form.leg[s]
    out = lambda p: Vector((p.x, p.y, 0.0)) - Vector(leg_axis(form, s, p.z) * (1.0, 1.0, 0.0))
    rim = [shapes.lace_rim((c % 3) / 3.0 - 0.5) for c in range(COLUMNS)]

    def rows(heights):
        """Points on the skin: even rings, each point moved up to its own height. heights: [row][column] in metres of lace."""
        q, m = [], []
        for row in heights:
            base = float(np.mean(row))
            (ring,), (normal,) = limbs._rings(form, s, (LACE_Z + base,), COLUMNS)
            ring = ring + np.array([0.0, 0.0, 1.0]) * (np.asarray(row) - base)[:, None]
            ring, _, _, _ = skin.near(ring)
            q.append(ring)
            m.append(normal)
        return np.array(q), np.array(m)

    high = [[0.0] * COLUMNS, [0.030] * COLUMNS, [0.060] * COLUMNS, rim]
    q, m = rows(high)
    edge = np.array([0.0, 0.0, 0.0, 0.0005])[:, None]
    with leg_part(t, s):
        sheet(t, limbs._raise(q, m, t.off + 0.0003 + edge, skin), q, lambda r, c, cell: lace_uv(c / COLUMNS, high[r][c % COLUMNS]),
              lambda r, c, cell: light(1.66, 0.66 + 0.04 * r), out)
        first = 0.0560                                            # the ruffle shows the upper part of the lace
        part = [0.0, 0.38, 0.72, 1.0]
        high = [[lerp(first, x, f) for x in rim] for f in part]
        q, m = rows([[0.88 * (h - first) for h in row] for row in high])
        turn = 2.0 * math.pi * np.arange(COLUMNS) / COLUMNS
        wave = np.cos(0.5 * shapes.LACE_ARCHES * turn)
        lift = [0.0022 + 0.0046 * (0.25 + 0.75 * f) * (0.5 + 0.5 * wave) + 0.0040 * f ** 1.5 for f in part]
        tones = [[light(1.66, lerp(0.62, 0.95, 0.5 + 0.5 * w) - 0.08 * (1.0 - f)) for w in wave] for f in part]
        sheet(t, q + m * (t.off + np.array(lift))[..., None], q, lambda r, c, cell: lace_uv(c / COLUMNS, high[r][c % COLUMNS]),
              lambda r, c, cell: tones[r][c % COLUMNS], out, "mat_sheer")


def _stocking_colour(p):
    """Violet at the thigh, a curtain of green light on the calf: the hue is in the texture, here is how much of it."""
    z = p.z
    return light(float(np.interp(z, (0.180, 0.250, 0.330, 0.410, 0.500, 0.570), (0.84, 0.92, 0.78, 0.52, 0.36, 0.42))))


def _stockings(t):
    for s in (1, -1):
        first = len(t.bm.faces)
        limbs._leg(t, s, limbs.SOCK_HEM, LACE_Z + 0.002, 0.0002, rows=18, n=24, pal=SHADE, v=(-0.640, -0.308))
        shade(t.gb, new_faces(t.gb, first), _stocking_colour)
        limbs._leg_band(t, s, BAND_Z - 0.0050, BAND_Z + 0.0050, 0.0012, 0.0017, pal=TRIM, mat="mat_metal")
        _lace_top(t, s)
        at, n = limbs._leg_point(t, s, BAND_Z, 0.36, 0.93, 0.0052)
        with leg_part(t, s), pinned(t, at) as bench:
            centre, fwd = Vector(at), Vector(n)
            side = fwd.cross(Vector((0.0, 0.0, 1.0))).normalized()
            sk.star_crystal(bench, centre, fwd, 0.0195, 0, part=0, hue=1.0, waist=0.26, place=plain_limb_uv(0.0, 0.0))
            for x, z, size in ((0.0, -0.0190, 0.0125), (-0.0095, -0.0085, 0.0095), (0.0095, -0.0085, 0.0095)):
                drop(bench, centre + side * x + Vector((0.0, 0.0, z)) + fwd * 0.0006, size, light(1.15 + 30.0 * abs(x), 0.55),
                     plain_limb_uv(0.0, 0.0))


# --- Gloves ----------------------------------------------------------------------------------------------------------------------

PETALS = 7
STEPS = 6                         # columns of one petal
CUFF_FROM = 0.394                 # metres from the shoulder: the cuff opens from here on, above a bracelet
CUFF_TIP = 0.318
WRIST_BAND = 0.4275               # the hand begins to widen right after it


def _glove_cuff(t, s):
    """The glove from the wrist up: smooth under a bracelet, then it opens like a flower with seven petals."""
    form, skin, n = t.form, t.form.arm[s], PETALS * STEPS
    angle = 2.0 * math.pi * np.arange(n) / n                      # 0 under the arm, pi over the back of the hand
    place = np.mod(np.arange(n) / STEPS, 1.0) * 2.0 - 1.0         # -1..1 across a petal
    tip = CUFF_TIP + 0.0160 * (1.0 - np.sqrt(1.0 - (0.96 * place) ** 2)) / 0.72
    snug, shares = (0.431, 0.420, 0.407, CUFF_FROM), (0.20, 0.42, 0.63, 0.81, 1.0)

    def ring(a):
        """Points on the arm at a different distance from the shoulder for every column."""
        a = np.broadcast_to(a, (n,))
        rings = [form.arm_ring(s, float(x), [g]) for x, g in zip(a, angle)]
        return np.array([r[0][0] for r in rings]), np.array([r[1][0] for r in rings])

    def opening(f, x):
        return 0.0290 * f ** 1.75 + f * f * (0.0034 * (1.0 - x * x) - 0.0016 * np.abs(x) ** 6)

    feet, outs = zip(*([ring(a) for a in snug] + [ring(CUFF_FROM + (tip - CUFF_FROM) * f) for f in shares]))
    feet, outs = np.array(feet), np.array(outs)
    low = t.off + 0.0010
    off = np.array([np.full(n, low)] * len(snug) + [low + opening(f, place) for f in shares])
    points = limbs._raise(feet, outs, off, skin)
    last, flare = len(points) - 1, len(snug) - 1
    share = [0.0] * len(snug) + list(shares)
    axis = lambda p: form.limb(s, max(0.05, (Vector(form.joint[s]["shoulder"]) - p).length))[0]
    out = lambda p: p - Vector(axis(p))

    def uv(r, c, cell):
        k = cell[1] // STEPS
        x = (c - k * STEPS) / STEPS * 2.0 - 1.0
        if cell[0] == last - 1:                                   # the border of scrolls along the edge of the petals
            return shapes.small_uv(shapes.BAND_V, 0.25 * (k % 3) + 0.125 * (x + 1.0), float(r - last + 1))
        return shapes.small_uv(shapes.DUST_V, 0.5 + 0.2 * (k % 3 - 1) + x * (0.12 + 0.12 * share[r]), 0.10 + 0.80 * r / last)

    with t.on("shirt"):
        sheet(t, points, feet, uv, lambda r, c, cell: light(0.34 * share[r] ** 1.5), out)
        # The lining, and a row of pointed petals of sheer cloth behind the gaps
        inner = [last, last - 2, last - 4, flare]
        sheet(t, [points[r] - outs[r] * (0.0016 if r > flare else 0.0004) for r in inner], [feet[r] for r in inner],
              lambda r, c, cell: shapes.small_uv(shapes.PLAIN_V, 0.2 + 0.6 * (c % 2), 0.1 + 0.25 * r), lambda r, c, cell: light(1.72, 0.66 - 0.16 * r), out, inside=True)
        behind = np.mod(np.arange(n) / STEPS + 0.5, 1.0) * 2.0 - 1.0
        far = CUFF_TIP - 0.0110 + 0.0240 * np.abs(behind) ** 1.5
        rows, under = [], []
        for f in (0.0, 0.55, 1.0):
            a = lerp(0.3440, far, f)
            q, m = ring(a)
            reach = (CUFF_FROM - a) / (CUFF_FROM - CUFF_TIP)
            rows.append(q + m * (low + 0.0290 * reach ** 1.75 - 0.0024 - 0.0008 * f)[:, None])
            under.append(q)
        sheet(t, rows, under, lambda r, c, cell: shapes.small_uv(shapes.PLAIN_V, 0.2 + 0.6 * (c % 2), 0.1 + 0.4 * r),
              lambda r, c, cell: light(1.66, 0.62 + 0.14 * r), out, "mat_sheer")
        t.rope(points[last], outs[last], 0.0012, TRIM, closed=True, foot=feet[last], sides=4)
    limbs._arm_band(t, s, WRIST_BAND - 0.0045, WRIST_BAND + 0.0045, 0.0028, 0.0014, pal=TRIM, mat="mat_metal", cord=TRIM)
    at, normal, along = limbs._arm_point(t, s, WRIST_BAND, 180.0, 0.0068)
    with t.on("shirt"), pinned(t, at) as bench:
        sk.star_crystal(bench, Vector(at), Vector(normal), 0.0205, 0, up_hint=Vector(-along), part=0, hue=1.1, waist=0.30)


def _gloves(t):
    gb = t.gb
    first = len(gb.bm.faces)
    limbs._hand(t, NIGHT)
    for f in new_faces(gb, first):
        for loop in f.loops:
            p = loop.vert.co
            a = (p - Vector(t.form.joint[1 if p.x > 0.0 else -1]["shoulder"])).length
            loop[gb.uv0].uv = shapes.small_uv(shapes.PLAIN_V, 0.5 + (p.y - 0.012) / 0.125, max(0.0, min(1.0, (a - 0.41) / 0.22)))
            loop[gb.uv1].uv = light(0.20 * smoothstep(0.49, 0.61, a))
    for s in (1, -1):
        _glove_cuff(t, s)


# --- Pumps -----------------------------------------------------------------------------------------------------------------------

def _shoe_uv(u, metres):
    """Texture place on the upper: turns around the foot from the toe, and metres of leather above the sole."""
    low, high = shapes.SHOE_V
    return limb_uv(u, low + (high - low) * max(0.0, min(1.0, metres / 0.080)))


def _galaxy(u):
    """How much light lies on the upper: most over the toes, a little more again at the heel."""
    d = abs((u + 0.5) % 1.0 - 0.5)
    return light(0.34 + 0.34 * math.exp(-(d / 0.10) ** 2) + 0.10 * math.exp(-((0.5 - d) / 0.10) ** 2))


@shoe_lasts._ornament
def _wing(kit, at, normal, size, feathers, out, flare, star):
    """
    A wing that sweeps back and up: long white feathers, a small wing of white gold over their roots and a star crystal.
    feathers: (number, reach, lift, lowest angle, sweep, white).
    """
    n = unit(normal)
    up, back = np.array([0.0, 0.0, 1.0]), np.array([0.0, -1.0, 0.0])
    gb = kit.gb
    for m, reach, lift, base, sweep, white in feathers:
        for k in range(m):
            f = k / max(1, m - 1)
            a = math.radians(base + sweep * f)
            d = back * math.cos(a) + up * math.sin(a) + n * flare * (1.30 - 0.70 * f)
            root = at + n * (out + lift + 0.0006 * k) + (up * (f - 0.45) - back * (0.35 * f)) * 0.0035
            length = size * reach * (0.56 + 0.44 * f ** 1.2)
            first = len(gb.bm.faces)
            kit.feather(root, d, n - d * np.dot(n, d) / np.dot(d, d), length, size * 0.20 * (0.72 + 0.28 * reach), bend=-0.16, lift=0.07 * size,
                        pal=WHITE if white else TRIM, mat="mat_cloth" if white else "mat_metal")
            origin = Vector((root[0] * kit.side, root[1], root[2]))
            for face in new_faces(gb, first) if white else ():
                for loop in face.loops:
                    far = (loop.vert.co - origin).length / size
                    loop[gb.uv1].uv = light(1.20 + 0.45 * far, 0.96 - 0.30 * far ** 1.6)
    sk.star_crystal(Bench(kit), Vector(at + n * (out + 0.0035)), Vector(n), star, 0, part=0, hue=1.05, waist=0.34, wide=0.80)


def _winged_pumps(gb, leg):
    """Starbloom Winged Pumps: round toe, galaxy leather, a white-gold platform, sturdy heel and a wing at the ankle."""
    last = shoe_lasts.Last(leg, "round", gap_foot=0.0034, gap_shaft=0.0044, z_top=0.165, toe_z=0.0050, toe_spring=0.0022,
                           feather=[(-0.08, 0.0030), (0.010, 0.0034), (0.060, 0.0078), (0.14, 0.0084)])
    kit = shoe_lasts.Kit(gb, last)
    cols = 36
    top = last.topline(0.0890, [(-0.084, 0.0760), (-0.062, 0.0650), (-0.030, 0.0470), (0.015, 0.0355), (0.060, 0.0315)], inner=0.002)
    first = len(gb.bm.faces)
    kit.upper(shoe_lasts.PUMP_ROWS, top, pal=SHADE, lip_pal=TRIM, cols=cols, lip=0.0015, lining=light(0.14))
    made = {}                                                     # point -> (turns around the foot, metres above the sole)
    high = float(np.mean([top(x) for x in shoe_lasts._span(16)]))
    way = np.zeros(cols)
    for r, row in enumerate(kit._upper[1:len(shoe_lasts.PUMP_ROWS) + 1]):
        u = last.columns(cols, shoe_lasts.PUMP_ROWS[r] * high)
        if r:
            way = way + np.array([(a.co - b.co).length for a, b in zip(row, kit._upper[r])])
        for c, v in enumerate(row):
            made[v] = (float(u[c]) % 1.0, float(way[c]))
    for f in new_faces(gb, first):
        if tuple(round(x, 4) for x in f.loops[0][gb.uv1].uv) != SHADE:
            continue
        spots = [made.get(loop.vert, (None, 0.0)) for loop in f.loops]
        known = [u for u, _ in spots if u is not None]
        for loop, (u, metres) in zip(f.loops, spots):
            u = known[0] if u is None else u                      # the strip under the edge of the sole
            u = u + 1.0 if max(known) - u > 0.5 else u            # across the toe the turns go on after 1
            loop[gb.uv0].uv, loop[gb.uv1].uv = _shoe_uv(u, metres), _galaxy(u)
    first = len(gb.bm.faces)
    kit.sole(lambda y: kit.sole_z(y, shank=0.0032, spring=0.0045, flat_from=0.062), pal=TRIM, bottom=light(1.55, 0.40), cols=cols,
             welt=kit.by_y([(-0.08, 0.0010), (-0.03, 0.0006), (0.02, 0.0008), (0.07, 0.0020), (0.14, 0.0022)]))
    kit.heel(-0.035, (0.0128, 0.0215), -0.0745, lambda q: 1.0 - (1.0 - q) ** 1.9, pal=SHADE, lift=0.0028)
    for side, u, size, star in ((1, 0.350, 0.088, 0.0110), (-1, 0.640, 0.056, 0.0085)):
        p, n = last.at(u, last.t_at_z(u, 0.0480))
        if side > 0:
            _wing(kit, p, n, size, ((5, 1.0, 0.0, 22.0, 56.0, True), (4, 0.46, 0.0020, 30.0, 52.0, False)), 0.0010, 0.34, star)
        else:                                                     # the ankles nearly touch above: this one sweeps back behind the heel
            _wing(kit, p, n, size, ((4, 1.0, 0.0, 10.0, 42.0, True), (3, 0.46, 0.0014, 14.0, 38.0, False)), 0.0006, 0.06, star)
    for f in new_faces(gb, first):
        for loop in f.loops:
            if tuple(round(x, 4) for x in loop[gb.uv1].uv) == SHADE:                                        # the heel
                p = loop.vert.co
                loop[gb.uv0].uv, loop[gb.uv1].uv = _shoe_uv(0.5 + 1.2 * (p.x * leg.side - 0.045) + 0.5 * (p.y + 0.06), 0.012 + p.z), light(0.40)
            else:
                x, y = loop[gb.uv0].uv
                loop[gb.uv0].uv = plain_limb_uv(x, y)


LIMBS = {
    "leg_11a_starbloom_aurora_stockings": _stockings,
    "glove_10a_starbloom_wrist_gloves": _gloves,
}
SHOES = {"shoe_03c_starbloom_winged_pumps": _winged_pumps}
