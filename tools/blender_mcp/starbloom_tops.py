#!/usr/bin/env python3
"""
The star corset and the star blouse of the Starbloom set (platinum, set Aurora).

`fit_garment_to_princess.py` adds `TOPS` to the patterns of tailored_tops.py. Both are cut on the same dress form as the other tops;
the collar is the one of the gown.
"""
import functools
import math
import os
import types

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import starbloom_gown as gown
import starbloom_kit as sk
import starbloom_shapes as shapes
import starbloom_sliders
import tailored_tops as tops
from starbloom_kit import TRIM, lerp, light, smoothstep
from starbloom_limbs import SHADE, Bench, new_faces, pinned, shade, sheet
from starbloom_skirt import CORSET_HEM
from tailoring import Cut, Tube, curve, smooth, spline


class _Near:
    """The body, but it only answers within reach (see NearBVH in build_dresses.py)."""

    def __init__(self, bvh):
        self._bvh = bvh

    def find_nearest(self, p):
        return self._bvh.find_nearest(p, 0.06)


CLOTH = types.SimpleNamespace(NearBVH=_Near, TAG_FRILL=0)          # what the collar asks of build_dresses.py

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
UNDER_COLLAR = ("mid_01a_", "mid_05a_", "mid_07b_", "mid_08b_", "mid_10a_")      # the star collar hangs over these

# The collar of the gown with shorter steps, because it lies over the cloth of the bust and over the puff sleeves
NODES = [(a, b, n) for (a, b, _), n in zip(gown.COLLAR_NODES, (0, 11, 3, 5, 5, 4, 5, 5))]
NODES[2] = ((0.1200, 0.0185, 1.3295),) + NODES[2][1:]              # further forward, off the fold of her skin there


def night_collar(s: float):
    """Colours of the collar: night blue, with a little light towards its points."""
    return light(0.52 * smoothstep(0.30, 1.0, s))


def respot(gb, faces):
    """Smooth cloth of this set for parts that the tailor has given a place in the shared atlas."""
    for f in faces:
        for loop in f.loops:
            x, y = loop[gb.uv0].uv
            loop[gb.uv0].uv = shapes.small_uv(shapes.PLAIN_V, 0.05 + 0.90 * (x % 1.0), 0.05 + 0.90 * (y % 1.0))


def _on_cloth(t, points):
    """Points on the cloth, its directions there and the points on the form, for a line of points on the form."""
    pairs = [t.base.project(q) for q in points]
    return np.array([p for p, _ in pairs]), np.array([n for _, n in pairs]), np.array(points)


def _cord(t, points, radius, rise=0.35, sides=4, mat="mat_cloth"):
    """A white-gold cord on the cloth. radius: a number, or one for each point."""
    p, n, q = _on_cloth(t, points)
    t.rope(p + n * (np.zeros(len(p)) + radius)[:, None] * rise, n, radius, TRIM, mat, sides, foot=q)


# --- Corset ----------------------------------------------------------------------------------------------------------------------

CORSET_TOP = tops._sweetheart(1.192, 1.235, 1.168, 1.190)


def corset_hem(d: float) -> float:
    return float(gown.waist_line(math.radians(d), **CORSET_HEM))


def corset_body(form, off: float):
    """The cloth of the corset on the dress form."""
    def room(q):
        """It stands off a little more at its lower edge, over the waistband and the drapes of a skirt."""
        front = smooth(0.0, 0.05, q[:, 1])
        return off + 0.0026 * smooth(1.012, 0.980, q[:, 2]) + 0.0022 * front * smooth(0.985, 0.935, q[:, 2])
    body = Tube(form, low=corset_hem, high=CORSET_TOP, nr=15, columns=tops._columns((14.0, 42.0, 77.0, 110.0, 158.0), 48))
    return body.ease(room).taut()


def corset_tree(form):
    """The same as a surface, for what has to hang over it."""
    p = corset_body(form, 0.0045).points("all")
    rows, cols = p.shape[:2]
    quads = []
    for r in range(rows - 1):
        for c in range(cols - 1):
            a, b, d, e = ids = (r * cols + c, r * cols + c + 1, (r + 1) * cols + c + 1, (r + 1) * cols + c)
            at = [Vector(p[i // cols, i % cols]) for i in ids]
            middle = sum(at, Vector()) / 4.0
            out = (at[2] - at[0]).cross(at[3] - at[1]).dot(Vector((middle.x, middle.y + 0.006, 0.0))) > 0.0
            quads.append(ids if out else ids[::-1])
    return BVHTree.FromPolygons([Vector(x) for x in p.reshape(-1, 3)], quads)


def _star_corset(t):
    """Night-blue satin with a heart-shaped edge and a pointed waist, white-gold cords, a long crystal and aurora laces."""
    form, gb = t.form, t.gb
    hem, high = corset_hem, CORSET_TOP
    body = corset_body(form, t.off)
    p, q = body.points("all")[:, :-1], body.q["all"][:, :-1]
    deg, last, n = body.deg, len(p) - 1, p.shape[1]
    first = len(gb.bm.faces)

    def uv(r, c, cell):
        if max(abs(deg[cell[1]]), abs(deg[cell[1] + 1])) > 77.5:
            return sk.plain_uv(0.5 + 0.45 * deg[c] / 180.0, 0.1 + 0.8 * r / last)
        x, _y, z = p[r, c % n]
        return shapes.bodice_uv(x, z - lerp(CORSET_HEM["point"], 0.950, smoothstep(1.05, 1.11, z)))       # both motifs at their place

    def zone(r, c, cell):
        z = p[r, c % n][2]
        return light((0.44 * smoothstep(1.08, 0.94, z) + 0.16 * smoothstep(1.13, 1.21, z)) * smoothstep(100.0, 15.0, abs(deg[c])))
    with t.on("chest"):
        sheet(t, p, q, uv, zone, lambda x: Vector((x.x, x.y + 0.006, 0.0)))
    t.laid.append(body.points("all"))
    t.lie_on_cloth()
    first = len(gb.bm.faces)
    at = lambda d, f: form.around(d, lerp(high(d), hem(d), f), form.torso)
    with t.on("chest"):
        for edge, radius in ((body.edge("top"), 0.0027), (body.edge("hem"), 0.0031)):
            for v in t.lip(edge, pal=light(0.20))[-1]:             # the inner side moves like the cloth over it, not like the edge
                t.foot[v[t.layer] - 1] = np.array(v.co)
            t.piping(edge, radius, TRIM)
        for s in (1.0, -1.0):
            for marks, radius in ((((0.0, 42.0), (0.55, 37.0), (1.0, 31.0)), 0.0017), (((0.0, 92.0), (1.0, 92.0)), 0.0013),
                                  (((0.0, 156.0), (1.0, 161.0)), 0.0019)):
                _cord(t, [at(s * float(curve(marks, f)), f) for f in np.linspace(0.0, 1.0, 26)], radius, rise=0.55)
        _cord(t, [form.around(0.0, z, form.torso) for z in np.linspace(1.112, hem(0.0), 12)], 0.0019)
        # White-gold leaves above the crystal
        stem = [(0.0, z) for z in np.linspace(1.186, 1.150, 5)]
        _cord(t, [form.front(x, z) for x, z in stem], np.linspace(0.0023, 0.0017, 5), mat="mat_metal")
        for s in (1.0, -1.0):
            for leaf, radius in ((((0.001, 1.1530), (0.0100, 1.1480), (0.0190, 1.1515), (0.0245, 1.1605), (0.0205, 1.1660)), 0.0019),
                                 (((0.001, 1.1620), (0.0065, 1.1605), (0.0125, 1.1660), (0.0140, 1.1745)), 0.0015)):
                line = spline(np.array(leaf), 9)
                _cord(t, [form.front(s * x, z) for x, z in line], radius * np.linspace(1.0, 0.35, 9), mat="mat_metal")
        spot, out = tops._front(t, 0.0, 1.1300)
        with pinned(t, spot) as bench:
            sk.long_crystal(bench, Vector(spot) + Vector(out) * 0.0010, Vector(out), 0.0200, 0.0250, 0.0092, 0.0068, 0, part=0)
        spot, out = tops._front(t, 0.0, 1.0200)
        with pinned(t, spot) as bench:
            sk.star_crystal(bench, Vector(spot) + Vector(out) * 0.0026, Vector(out), 0.0150, 0, part=0, hue=1.10, waist=0.24)
        # Laces that shimmer from mint to pink
        levels = np.linspace(1.150, 1.004, 6)
        holes = []
        for s in (1.0, -1.0):
            line, out, _ = _on_cloth(t, [form.around(s * float(np.interp(z, (1.0, 1.16), (163.5, 161.0))), z, form.torso) for z in levels])
            holes.append(line)
            for a, b in zip(line, out):
                t.button(a, b, 0.0030, 0.0014, TRIM, segs=6)
        laces = len(gb.bm.faces)
        t.laces(holes[0], holes[1], 0.0017, SHADE, eyelet=0.0)
        shade(gb, new_faces(gb, laces), lambda x: light(1.06 + 0.74 * smoothstep(1.16, 1.00, x.z), 0.60))
    respot(gb, new_faces(gb, first))


# --- Blouse ----------------------------------------------------------------------------------------------------------------------

def pearl(p):
    """Lavender silk with the sheen of a pearl."""
    return light(1.66 - 0.05 * math.sin(9.0 * p.z + 3.0 * p.x), 0.66 + 0.08 * math.sin(24.0 * p.z + 7.0 * abs(p.x)))


def dusted(gb, faces):
    """Star dust on the cloth around the body, the same on both sides of the middle and of the side seams."""
    for f in faces:
        middle = f.calc_center_median()
        quarter = (middle.x > 0.0, middle.y + 0.006 > 0.0)
        for loop in f.loops:
            p = loop.vert.co
            x, y = (p.x if quarter[0] else -p.x), (p.y + 0.006 if quarter[1] else -p.y - 0.006)
            turn = math.atan2(max(x, 0.0), max(y, 1e-4)) / (0.5 * math.pi)
            loop[gb.uv0].uv = shapes.small_uv(shapes.DUST_V, 0.02 + 0.96 * turn, 0.05 + 0.90 * smoothstep(1.00, 1.30, p.z))


def blouse_cut(form, off: float):
    cut = Cut(form, hem=[(0, 1.030), (90, 1.034), (180, 1.030)], **tops.CREW, tip=0.120, under=1.192, nc=12, nr=18,
              sleeves=(0.100, 0.114, 0.127, 0.139, 0.150))
    cut.ease(off)
    return cut


def puff_sleeve(t, s, cut):
    """Points of a puff sleeve, its directions and the points on the form."""
    puff = lambda w, top: (0.006 + 0.021 * top) * smooth(0.05, 0.45, w) * smooth(1.0, 0.74, w) ** 0.8
    return t.sleeve(s, cut, 0.0060, puff, (9, lambda w: 0.0020 * smooth(0.05, 0.4, w) * smooth(1.0, 0.8, w)))


def sleeves_tree(t):
    """The puff sleeves as a surface, for what has to hang over them."""
    cut = blouse_cut(t.form, 0.0030)
    points, quads = [], []
    for s in (1, -1):
        p = puff_sleeve(t, s, cut)[0]
        first, (rows, cols) = len(points), p.shape[:2]
        points += [Vector(x) for x in p.reshape(-1, 3)]
        quads += [tuple(first + i * cols + j % cols for i, j in ((r, c), (r + 1, c), (r + 1, c + 1), (r, c + 1))) for r in range(rows - 1) for c in range(cols)]
    return BVHTree.FromPolygons(points, quads)


def _star_blouse(t):
    """Short pearl silk blouse with puff sleeves under the collar of star points."""
    form, gb = t.form, t.gb
    first = len(gb.bm.faces)
    cut = blouse_cut(form, t.off)
    under_collar = lambda k: 1.252 if k[0] == "f" else 1.266       # the collar hides what lies above
    t.top(cut, SHADE, mat=lambda k, r, c: None if cut.q[k][r:r + 2, c:c + 2, 2].mean() > under_collar(k) else "mat_cloth")
    torso = len(gb.bm.faces)
    for s in (1, -1):
        t.tube(*puff_sleeve(t, s, cut), SHADE, turns=0.5, crisp=False)
        t.cuff(s, 0.1490, 0.1565, 0.0046, 0.0022, pal=TRIM)
        tops._wrist_frill(t, s, 0.1560, 0.0048, 0.0270, 9, 0.0065, rows=3, per_wave=4, pal=SHADE, flare=0.40)
    silk = BVHTree.FromBMesh(gb.bm)                                 # what the collar lies over
    with t.on("shirt"):
        t.lip(cut.edge("hem"), pal=SHADE, fold=True)
    t.lie_on_cloth()
    with t.on("shirt"):
        for s in (1.0, -1.0):                                       # darts
            for low, high, top in ((25.0, 33.0, 1.172), (154.0, 148.0, 1.180)):
                line = [form.around(s * lerp(low, high, f), lerp(1.036, top, f), form.torso) for f in np.linspace(0.0, 1.0, 11)]
                p, n, q = _on_cloth(t, line)
                t.rope(p, n, 0.0009, light(1.62, 0.34), "mat_cloth", 3, foot=q)
    shade(gb, new_faces(gb, first), pearl)
    respot(gb, new_faces(gb, torso))
    dusted(gb, list(new_faces(gb, first))[:torso - first])
    t.over_corset = (0.140, 0.0014)                                 # under a vest there is no more room; see `Lift_Collar`
    t.after = lambda worn: starbloom_sliders.settle_collar(worn, [path for path in starbloom_sliders.corsets(REPO) if any(x in path for x in UNDER_COLLAR)])
    with t.on("shirt"), t.hanging(0.0036):                          # also over the edge of a corset
        gown.collar(CLOTH, Bench(t), form.ref, night_collar, edge_zone=light(1.62, 0.84), lift=0.0110, width=0.0078, rim=(TRIM, 0.0030), part=0,
                    nodes=NODES, over=((silk, 0.0062), (corset_tree(form), 0.0100)), lining=functools.partial(t.hanging, 0.0014),
                    mate=t.line_with, shares=(0.0, 0.09, 0.25, 0.40, 0.55, 0.70, 0.85, 1.0))
        at = Vector((0.0, 0.1290, 1.2440))
        with pinned(t, at) as bench:
            sk.star_crystal(bench, at, Vector((0.0, 1.0, 0.36)), 0.042, 0, part=0, wide=0.74, short=0.56, waist=0.30, hue=1.20, pale=0.32)


TOPS = {
    "inner_12a_starbloom_star_blouse": _star_blouse,
    "mid_10a_starbloom_star_corset": _star_corset,
}
