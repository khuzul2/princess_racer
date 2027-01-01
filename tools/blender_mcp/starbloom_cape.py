#!/usr/bin/env python3
"""
The aurora cape of the Starbloom set (platinum, set Aurora).

A shoulder piece with star points, a turned collar and a star clasp, and from under it two veils of light. Each veil starts in front
of a puff sleeve, runs over the outside of the arm and falls behind it, down to long points. Between them her back stays free: the
bow and the laces can be seen, and she can ride. `fit_garment_to_princess.py` adds `COATS` to the patterns of tailored_coats.py.

The veils are cloth of the cape bones. Their upper edge lies on shoulder and arm and follows them, see ON_SHOULDER there.
"""
import functools
import math

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import starbloom_gown as gown
import starbloom_kit as sk
import starbloom_shapes as shapes
import starbloom_sliders
import starbloom_tops as tops
from starbloom_kit import TRIM, gauss, lerp, light, smoothstep
from starbloom_limbs import Bench, pinned
from tailoring import spline

CAPE = 5                          # mark for cloth of the cape bones in fit_garment_to_princess.py
ON_SHOULDER, HELD_STEPS = 50, 20  # marks above this one: cloth of the cape bones that also follows shoulder and arm, in twentieths
Z_TOP, Z_LOW = 1.290, 0.345       # where the cape bones start and end
EDGE = 0.0075                     # width of the pale edge of a veil
GORES = 5

# The shoulder piece: like the collar of the blouse, but closer around the neck and wider, so that it covers the blouse's own
NODES = (
    ((0.000, 0.0990, 1.2580), (0.000, 0.1310, 1.2160), 0),
    ((0.066, 0.0560, 1.3200), (0.154, 0.0990, 1.1000), 11),
    ((0.088, 0.0240, 1.3390), (0.166, 0.0690, 1.2340), 4),
    ((0.094, -0.0060, 1.3450), (0.306, -0.0040, 1.2620), 6),
    ((0.088, -0.0320, 1.3420), (0.170, -0.0980, 1.2280), 6),
    ((0.066, -0.0510, 1.3330), (0.112, -0.1290, 1.1060), 4),
    ((0.034, -0.0620, 1.3250), (0.055, -0.1100, 1.1900), 5),
    ((0.000, -0.0650, 1.3210), (0.000, -0.1160, 1.0920), 5),
)


def even_out(me, weights: dict, off_body: dict, rounds: int = 60) -> dict:
    """
    The nearest part of the body changes from one point of a veil to the next: arm or trunk. Cloth that hangs 5 to 9 cm off the
    body takes the middle between the points around it instead. `off_body` = distance of the points that follow the body.
    """
    free = {v: 0.7 * smoothstep(0.05, 0.09, d) for v, d in off_body.items() if d > 0.05}
    near = {v: [] for v in free}
    for edge in me.edges:
        for a, b in (edge.vertices, reversed(edge.vertices)):
            if a in near and b in weights:
                near[a].append(b)
    for _ in range(rounds if free else 0):
        moved = {}
        for v, share in free.items():
            w = {bone: x * (1.0 - share) for bone, x in weights[v].items()}
            for b in near[v]:
                for bone, x in weights[b].items():
                    w[bone] = w.get(bone, 0.0) + x * share / len(near[v])
            moved[v] = w
        weights = {**weights, **moved}
    return weights


def _arm(form, a, turn, high):
    """A point `high` metres off her right arm, `a` metres from the shoulder. turn: 0 on top of it, 90 in front, -90 behind."""
    p, out = form.arm_ring(1, a, [math.radians(180.0 - turn)])
    return p[0] + out[0] * high


def _levels(form):
    """Lines across the right veil from the back to its front edge, from under the shoulder piece down to the hem."""
    arm = lambda *x: _arm(form, *x)
    return [
        [(0.060, -0.081, 1.210), (0.100, -0.081, 1.237), arm(0.035, -72, 0.022), arm(0.065, -38, 0.038), arm(0.075, 15, 0.042), arm(0.066, 80, 0.034)],
        [(0.070, -0.094, 1.162), (0.122, -0.094, 1.183), (0.181, -0.088, 1.205), arm(0.115, -48, 0.043), arm(0.125, 5, 0.043), arm(0.112, 62, 0.040)],
        [(0.082, -0.115, 1.105), (0.142, -0.115, 1.118), (0.214, -0.111, 1.132), (0.285, -0.098, 1.155), arm(0.195, -30, 0.046), arm(0.175, 25, 0.044)],
        [(0.095, -0.150, 1.035), (0.165, -0.150, 1.040), (0.246, -0.143, 1.050), (0.318, -0.125, 1.070), (0.350, -0.098, 1.120), arm(0.235, -35, 0.046)],
        [(0.113, -0.233, 0.945), (0.196, -0.217, 0.945), (0.283, -0.180, 0.950), (0.352, -0.140, 0.965), (0.378, -0.108, 1.000), (0.368, -0.084, 1.075)],
        [(0.136, -0.329, 0.815), (0.232, -0.298, 0.812), (0.322, -0.240, 0.812), (0.392, -0.172, 0.820), (0.415, -0.112, 0.845), (0.400, -0.078, 0.905)],
        [(0.154, -0.391, 0.675), (0.266, -0.349, 0.668), (0.366, -0.268, 0.665), (0.438, -0.178, 0.668), (0.462, -0.098, 0.680), (0.448, -0.048, 0.715)],
        [(0.167, -0.445, 0.520), (0.288, -0.393, 0.535), (0.392, -0.300, 0.560), (0.466, -0.192, 0.575), (0.494, -0.084, 0.565), (0.482, -0.010, 0.535)],
        [(0.178, -0.487, 0.362), (0.300, -0.418, 0.448), (0.402, -0.312, 0.515), (0.474, -0.192, 0.525), (0.498, -0.070, 0.455), (0.470, 0.020, 0.345)],
    ]


def _between(points, x: float):
    """Smooth way through points (Catmull-Rom), x = number of the point."""
    i = min(len(points) - 2, max(0, int(x)))
    t = x - i
    b, c = points[i], points[i + 1]
    a = points[i - 1] if i else 2.0 * b - c
    d = points[i + 2] if i + 2 < len(points) else 2.0 * c - b
    return 0.5 * (2.0 * b + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t + (3.0 * b - a - 3.0 * c + d) * t ** 3)


class Veil:
    """The right veil: points[row][column], the level of every row and the place of every column among the folds."""

    ROWS = [0.5 * i for i in range(16)]

    def __init__(self, form):
        levels = [spline(np.array([np.asarray(p, dtype=float) for p in line]), 161) for line in _levels(form)]
        self.cols = [c / (4.0 * GORES) for c in range(4 * GORES + 1)]
        last = len(levels) - 1
        self.level = self.ROWS + [last - 0.06, float(last)]
        across = np.linspace(0.0, 1.0, 161)
        lines = [[np.array([np.interp(u, across, line[:, k]) for k in range(3)]) for line in levels] for u in self.cols]
        grid = np.array([[_between(line, x) for line in lines] for x in self.level[:-2] + [float(last)]])
        # Soft folds: every gore swells a little, more towards the hem
        n = np.cross(np.gradient(grid, axis=1), np.gradient(grid, axis=0))
        n /= np.linalg.norm(n, axis=2, keepdims=True)
        away = grid - np.array([0.0, 0.02, 0.0]) - grid * np.array([0.0, 0.0, 1.0])
        n *= np.sign((n * away).sum(2).mean())
        size = (0.85, 1.15, 0.90, 1.10, 0.75)
        for c, u in enumerate(self.cols):
            k = min(GORES - 1, int(u * GORES + 1e-6))
            swell = size[k] * math.sin(math.pi * (u * GORES - k)) ** 0.75 if 1e-6 < u * GORES - k < 1.0 - 1e-6 else 0.0
            for r, x in enumerate(self.level[:-2] + [float(last)]):
                grid[r, c] += n[r, c] * swell * float(np.interp(x, (0.0, 1.0, 2.0, 3.0, 4.0, 6.0, 8.0), (0.0, 0.002, 0.005, 0.010, 0.016, 0.024, 0.030)))
        # A narrow edge on both sides and at the hem
        step = lambda a, b: a + (b - a) * (EDGE / np.linalg.norm(b - a, axis=-1, keepdims=True))
        grid = np.concatenate([grid[:, :1], step(grid[:, 0], grid[:, 1])[:, None], grid[:, 1:-1], step(grid[:, -1], grid[:, -2])[:, None], grid[:, -1:]], axis=1)
        grid = np.concatenate([grid[:-1], step(grid[-1], grid[-2])[None], grid[-1:]], axis=0)
        self.cols = [0.0, 0.0] + self.cols[1:-1] + [1.0, 1.0]
        self.points = [[Vector(p) for p in row] for row in grid]

    def metres(self):
        """Length of the cloth from its upper edge to every point."""
        out = [[0.0] * len(self.cols)]
        for a, b in zip(self.points[:-1], self.points[1:]):
            out.append([s + (q - p).length for s, p, q in zip(out[-1], a, b)])
        return out


def _off_arm(form):
    """Direction away from the arm, or from the trunk next to the shoulder."""
    shoulder, _d, _u, _f = form.limb(1, 0.0)
    down = form.limb(1, 0.10)[1]

    def outward(p):
        side = 1.0 if p.x >= 0.0 else -1.0
        q = np.array([side * p.x, p.y, p.z]) - shoulder
        a = max(0.02, float(q @ down))
        way = q - down * a
        return Vector((side * way[0], way[1], way[2])).normalized()
    return outward


LIGHT = ((0.0, 1.66), (1.0, 1.64), (2.0, 1.60), (3.0, 1.54), (4.0, 1.38), (4.5, 1.24), (5.0, 1.10), (5.5, 1.00), (6.0, 1.12), (6.5, 1.42), (7.0, 1.72), (8.0, 1.90))
PALE = ((0.0, 0.10), (2.0, 0.10), (4.0, 0.12), (6.0, 0.10), (8.0, 0.16))
SHIFT = (0.00, 0.34, 0.14, 0.30, 0.06)              # every gore shows another part of the star dust


def _veils(t, veil, outward):
    """Both veils as cloth of the cape bones."""
    gb = t.gb
    rows, cols = len(veil.points), len(veil.cols)
    metres, along = veil.metres(), lambda table, x: float(np.interp(x, *zip(*table)))
    at_edge = lambda cell: cell[1] in (0, cols - 2) or cell[0] == rows - 2

    def uv(r, c, cell):
        if at_edge(cell):
            return sk.plain_uv(0.20 + 0.50 * (c - cell[1]), 0.05 + 0.85 * ((r + cell[0]) % 2))
        gore = min(GORES - 1, int((veil.cols[cell[1]] + 1e-6) * GORES))
        x = veil.cols[c] * GORES - gore
        return shapes.strip_u(shapes.RIBBON, 0.03 + 0.94 * (x if gore % 2 else 1.0 - x)), SHIFT[gore] + 0.60 * metres[r][c] - 1.0

    def zone(r, c, cell):
        if at_edge(cell):
            return light(1.50, 0.90)
        x = veil.cols[c] * GORES
        crest = math.sin(math.pi * (x - int(x)))
        place = along(LIGHT, veil.level[r] + 0.35 * math.sin(7.0 * veil.cols[c] + 0.6)) + 0.16 * (0.5 - crest)
        return light(place, along(PALE, veil.level[r]) + 0.16 * (crest - 0.5))
    for side in (1.0, -1.0):
        made = []
        for x, row in zip(veil.level, veil.points):
            held = smoothstep(3.0, 1.2, x)
            tag = ON_SHOULDER + round(HELD_STEPS * held) if held > 0.02 else CAPE
            made.append([sk.new_vert(gb, Vector((side * p.x, p.y, p.z)), tag, 0) for p in row])
        sk.grid(gb, made, uv, zone, CAPE, 0, "mat_sheer", outward=lambda p: Vector((p.x, p.y - 0.02, 0.15)))


def _tree(grids):
    """Faces of some grids of points as a surface."""
    points, quads = [], []
    for rows in grids:
        first, cols = len(points), len(rows[0])
        points += [p for row in rows for p in row]
        quads += [tuple(first + i * cols + j for i, j in ((r, c), (r + 1, c), (r + 1, c + 1), (r, c + 1))) for r in range(len(rows) - 1) for c in range(cols - 1)]
    return BVHTree.FromPolygons(points, quads)


def _turned_collar(t, cloth, outward):
    """Periwinkle collar that is turned down over the shoulder piece, with folds that run together under the clasp."""
    n = len(cloth[0])
    ring = list(range(0, n, 2))
    neck = [cloth[0][c] for c in ring]
    way = [0.0]
    for a, b in zip(neck, neck[1:] + neck[:1]):
        way.append(way[-1] + (b - a).length)
    share = [min(x, way[-1] - x) / (0.5 * way[-1]) for x in way[:-1]]                   # 0 under the clasp, 1 behind the neck
    # (way from the neck edge, height over the shoulder piece, colour); the first two rows are the inside
    profile = ((-0.03, -0.0035, 1.60, 0.02), (-0.10, 0.0035, 1.58, 0.04), (0.00, 0.0090, 1.46, 0.20), (0.17, 0.0082, 1.43, 0.34), (0.37, 0.0052, 1.55, 0.04),
               (0.58, 0.0094, 1.42, 0.34), (0.80, 0.0056, 1.54, 0.06), (0.95, 0.0070, 1.41, 0.36), (1.00, 0.0016, 1.45, 0.24))
    rows = []
    for d, high, _place, _pale in profile:
        row = []
        for c, x in zip(ring, share):
            wide = 0.011 + 0.049 * smoothstep(0.02, 0.34, x) - 0.012 * smoothstep(0.62, 1.0, x)
            line = [row_[c] for row_ in cloth]
            p, left = line[0], wide * d
            if left <= 0.0:
                p = p + (line[0] - line[1]).normalized() * -left * 0.8
            for a, b in zip(line[:-1], line[1:]):
                if left <= 0.0:
                    break
                step = min(left, (b - a).length)
                p, left = a + (b - a).normalized() * step, left - step
            around = (cloth[1][(c + 1) % n] - cloth[1][c - 1]).cross(line[2] - line[0]).normalized()
            around = around if around.dot(outward(line[1])) > 0.0 else -around
            row.append(p + around * high * smoothstep(0.0, 0.034, wide))
        rows.append(row)
    last = len(rows) - 1
    sk.grid(Bench(t), rows, lambda r, c, cell: shapes.small_uv(shapes.PLAIN_V, 0.5 + 0.4 * math.cos(2.0 * math.pi * c / len(ring)), 0.05 + 0.9 * r / last),
            lambda r, c, cell: light(profile[r][2], profile[r][3] + 0.05 * math.sin(3.0 * c)), 0, 0, closed=True,
            outward=lambda p: p - Vector((0.0, -0.01, 1.20)))


def _aurora_cape(t):
    form, t.sways = t.form, True
    veil, outward = Veil(form), _off_arm(form)
    silk, corset = tops.sleeves_tree(t), tops.corset_tree(form)
    upper = [row for x, row in zip(veil.level, veil.points) if x <= 3.0]
    sk.keep_outside(upper, silk, 0.0070, outward, closed=False, fixed=0)
    veil.points[:len(upper)] = upper
    _veils(t, veil, outward)
    under = _tree([upper, [[Vector((-p.x, p.y, p.z)) for p in row] for row in upper]])

    def night(s):
        return light(0.56 * smoothstep(0.34, 1.0, s))
    with t.on("shirt"), t.hanging():
        cloth = gown.collar(tops.CLOTH, Bench(t), form.ref, night, edge_zone=light(1.62, 0.84), lift=0.0120, width=0.0086, rim=(TRIM, 0.0032), part=0,
                            nodes=NODES, over=((silk, 0.0135), (corset, 0.0135), (under, 0.0060)), lining=functools.partial(t.hanging, 0.0014),
                            mate=t.line_with, shares=(0.0, 0.10, 0.25, 0.40, 0.56, 0.76, 1.0), level=lambda p: min(1.20, p.z + 0.03))
        _turned_collar(t, cloth, lambda p: p - Vector((0.0, -0.01, 1.20)))
        at = cloth[-1][0] + Vector((0.0, 0.0060, 0.0170))
        with pinned(t, at) as bench:
            sk.star_crystal(bench, at, Vector((0.0, 1.0, 0.36)), 0.045, 0, part=0, wide=0.74, short=0.56, waist=0.30, hue=1.20, pale=0.32)
    t.after = _over_all
    return 0.99, 0.34, Z_TOP, Z_LOW


def _over_all(worn):
    """On every figure the shoulder piece covers what hangs under it. Build the cape again when one of these changes its cut."""
    keys = {"inner_12a": ("Tuck_Torso_Waist",), "mid_10a": (), "dress_05a": ("Tuck_Cape", "Tuck_Brooch")}         # as the game sets them under this cape
    files = [starbloom_sliders.read_worn(path) + (keys[item],) for item, path in starbloom_sliders.finished(tops.REPO, keys)]
    starbloom_sliders.lift_shoulders(worn, files, [{name: 1.0} for name in worn.delta] + [mix for _, mix in worn.stacks] + starbloom_sliders.STRONGEST)


COATS = {"outer_10a_starbloom_aurora_cape": _aurora_cape}
