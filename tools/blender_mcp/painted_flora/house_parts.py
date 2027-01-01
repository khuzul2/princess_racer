"""Pieces of half-timbered houses: hewn beams, plaster, field stones, roofs of straw and of clay tiles, windows with shutters
and doors. They add to building_parts.py three more kinds of paint for shaders/painted_building.gdshader:

  UV2.x  4 wood, whose grain runs along UV.x    5 straw, whose stalks run along UV.y    6 plaster

Z is up and the front of a house looks along -Y.
"""

import math

import numpy as np

import building_parts as b
from building_parts import SMOOTH, WINDOW, face
from plant_mesh import unit

TIMBER, STRAW, PLASTER = 4.0, 5.0, 6.0

OAK = (0.205, 0.108, 0.054)
OAK_LIGHT = (0.345, 0.205, 0.110)
OAK_DARK = (0.105, 0.055, 0.032)
LIME = (0.800, 0.715, 0.570)
OCHRE = (0.720, 0.520, 0.265)
FIELD = (0.420, 0.370, 0.300)
MORTAR = (0.300, 0.262, 0.212)
THATCH = (0.500, 0.350, 0.145)
THATCH_LIGHT = (0.700, 0.535, 0.260)
CLAY = (0.480, 0.125, 0.060)
LEAD = (0.085, 0.080, 0.085)
CURTAIN = (0.560, 0.545, 0.560)
UP = np.array([0.0, 0.0, 1.0])
BURIED = -0.45


class Hand:
    """The uneven hand of the carpenter: every piece gets its own small faults, the same ones at every build."""

    def __init__(self, seed):
        self.rng = np.random.default_rng(seed)

    def off(self, size, shape=None):
        return self.rng.uniform(-size, size, shape)

    def tint(self, color, size=0.10, warm=0.04):
        light = 1 + self.rng.uniform(-size, size)
        shift = self.rng.uniform(-warm, warm)
        return np.array(color) * light * np.array([1 + shift, 1.0, 1 - shift])


def beam(m, hand, start, end, wide, deep, out, color=OAK, behind=0.05, bend=0.012, cap=True):
    """A hewn beam from start to end on a wall. wide: its height in the plane of the wall; deep: how far its face stands out
    along out; behind: how far it reaches into the wall. Its front edges are worn round and light."""
    a, c, out = np.asarray(start, float), np.asarray(end, float), unit(out)
    length = np.linalg.norm(c - a)
    way = (c - a) / length
    side = unit(np.cross(out, way))
    parts = max(1, round(length / 0.85))
    t = np.linspace(0, 1, parts + 1)
    worn = min(wide, deep + behind) * 0.20
    color = hand.tint(color, 0.13)
    edge = np.array(OAK_LIGHT) * (color.sum() / np.sum(OAK)) ** 0.5
    sway = hand.off(bend, parts + 1)
    sway[0] = sway[-1] = 0
    half = wide / 2 * (1 + hand.off(0.055, parts + 1))
    high = deep * (1 + hand.off(0.06, parts + 1))
    # the outline of a cut through it, from one foot over the face to the other foot
    rows = []
    for i, s in enumerate(t):
        middle = a + way * length * s + side * sway[i]
        h, d = half[i], high[i]
        rows.append([middle + side * x + out * y for x, y in ((-h, -behind), (-h, d - worn), (-h + worn, d), (h - worn, d), (h, d - worn), (h, -behind))])
    shift = hand.rng.uniform(0, 40)
    across = [0, deep + behind - worn, deep + behind, deep + behind + wide - 2 * worn, deep + behind + wide - worn, 2 * (deep + behind) + wide - 2 * worn]
    paint = [color * 0.86, edge, color, edge, color * 0.86]
    normals = [-side, unit(out - side), out, unit(out + side), side]
    for i in range(parts):
        for k in range(5):
            q = [rows[i][k], rows[i + 1][k], rows[i + 1][k + 1], rows[i][k + 1]]
            x0, x1 = shift + length * t[i], shift + length * t[i + 1]
            uv = [(x0, across[k] + shift), (x1, across[k] + shift), (x1, across[k + 1] + shift), (x0, across[k + 1] + shift)]
            face(m, q, paint[k], TIMBER, uv, normals[k])
    if cap:
        for row, n in ((rows[0], -way), (rows[-1], way)):
            uv = [(shift + p @ side * 0.2, shift + p @ out * 0.2) for p in row]
            face(m, row, edge * 0.92, TIMBER, uv, n)


def post(m, hand, foot, top, size, color=OAK, chamfer=0.16):
    """A free standing beam with four worn edges."""
    a, c = np.asarray(foot, float), np.asarray(top, float)
    length = np.linalg.norm(c - a)
    way = (c - a) / length
    side = unit(np.cross(way, [0.0, 1.0, 0.0])) if abs(way[1]) < 0.9 else np.array([1.0, 0, 0])
    front = np.cross(way, side)
    parts = max(1, round(length / 0.7))
    color = hand.tint(color, 0.10)
    edge = np.array(OAK_LIGHT) * 0.95
    shift = hand.rng.uniform(0, 40)
    w = size * chamfer
    h = size / 2
    outline = [(-h + w, -h), (h - w, -h), (h, -h + w), (h, h - w), (h - w, h), (-h + w, h), (-h, h - w), (-h, -h + w)]
    rings = []
    for i in range(parts + 1):
        middle = a + way * length * i / parts + side * hand.off(0.008) + front * hand.off(0.008)
        k = 1 + hand.off(0.04)
        rings.append([middle + (side * x + front * y) * k for x, y in outline])
    for i in range(parts):
        for k in range(8):
            j = (k + 1) % 8
            x, y = (np.array(outline[k]) + outline[j]) / 2
            n = side * x + front * y
            x0, x1 = shift + length * i / parts, shift + length * (i + 1) / parts
            v0, v1 = shift + k * size * 0.5, shift + (k + 1) * size * 0.5
            face(m, [rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]], edge if k % 2 else color, TIMBER, [(x0, v0), (x0, v1), (x1, v1), (x1, v0)], n)
    for ring, n in ((rings[0], -way), (rings[-1], way)):
        face(m, ring, edge * 0.9, TIMBER, [(shift, shift)] * 8, n)


def plaster(m, corner, a, c, out, color=LIME, cell=0.55, kind=PLASTER):
    """A plastered wall from a corner along a and up c."""
    b.sheet(m, corner, a, c, color, kind, cell, out)


def gable_plaster(m, left, right, top, out, color=LIME, rows=5, cell=0.7):
    """The plastered triangle of a gable, cut at the same places in every row, so that the shade on it runs on without a step."""
    left, right, top = (np.asarray(p, float) for p in (left, right, top))
    side = unit(right - left)
    wide, high, middle = np.linalg.norm(right - left), top[2] - left[2], (top - left) @ side
    inside = (lambda x, z: x - middle * z / high, lambda x, z: wide - (wide - middle) * z / high - x)
    for i in range(rows):
        z0, z1 = high * i / rows, high * (i + 1) / rows
        for k in range(math.ceil(wide / cell)):
            q = [(k * cell, z0), (k * cell + cell, z0), (k * cell + cell, z1), (k * cell, z1)]
            for side_of in inside:  # what sticks out over the slope is cut off
                kept = []
                for p0, p1 in zip(q, q[1:] + q[:1]):
                    d0, d1 = side_of(*p0), side_of(*p1)
                    if d0 >= 0:
                        kept.append(p0)
                    if (d0 > 1e-6 and d1 < -1e-6) or (d0 < -1e-6 and d1 > 1e-6):
                        t = d0 / (d0 - d1)
                        kept.append((p0[0] + (p1[0] - p0[0]) * t, p0[1] + (p1[1] - p0[1]) * t))
                q = kept
                if len(q) < 3:
                    break
            if len(q) >= 3:
                points = [left + side * x + UP * z for x, z in q]
                face(m, points, color, PLASTER, [(p @ side, p[2]) for p in points], out)


def stones(m, hand, start, end, z0, z1, out, color=FIELD, tall=0.27, long=0.46, deep=0.075, behind=0.0, skip=None, past=(1, 1)):
    """Field stones in rows along a wall, each with its own size, tone and worn edges, before a bed of mortar.
    skip: (from, to) along the wall where none lie. past: 1 where the wall ends at an outer corner, so that the stones of both
    walls meet there."""
    a, c, out = np.array([start[0], start[1], 0.0]), np.array([end[0], end[1], 0.0]), unit(out)
    length = np.linalg.norm(c - a)
    way = (c - a) / length
    if z0 < BURIED:  # deep in the ground nobody sees single stones
        b.sheet(m, a + UP * z0 + out * deep * 0.6, way * length, UP * (BURIED - z0), np.array(color) * 0.8, SMOOTH, 1.2, out)
        z0 = BURIED
    gaps = [(0, length)] if skip is None else [(0, skip[0]), (skip[1], length)]
    for g0, g1 in gaps:
        if g1 - g0 > 0.02:
            b.sheet(m, a + way * g0 + UP * z0 + out * behind, way * (g1 - g0), UP * (z1 - z0), MORTAR, SMOOTH, 0.9, out)
    rows = max(1, round((z1 - z0) / tall))
    step = (z1 - z0) / rows
    gaps[0] = (gaps[0][0] - past[0] * deep * 0.92, gaps[0][1])
    gaps[-1] = (gaps[-1][0], gaps[-1][1] + past[1] * deep * 0.92)
    for r in range(rows):
        for g0, g1 in gaps:
            x = g0
            while x < g1 - 0.05:
                w = min(long * hand.rng.uniform(0.62, 1.45), g1 - x)
                if g1 - x - w < long * 0.5:
                    w = g1 - x
                low, high = z0 + step * r, z0 + step * (r + 1)
                _stone(m, hand, a + way * (x + w / 2) + UP * (low + high) / 2 + out * behind, way, out, w, step, deep, color)
                x += w


def _stone(m, hand, middle, way, out, w, h, deep, color):
    joint = 0.014
    w, h = w / 2 - joint, h / 2 - joint
    worn = min(w, h) * 0.34
    corners = [(-w, -h), (w, -h), (w, h), (-w, h)]
    foot = [middle + way * (x + hand.off(0.012)) + UP * (y + hand.off(0.012)) for x, y in corners]
    d = deep * hand.rng.uniform(0.72, 1.25)
    top = [middle + way * (x - np.sign(x) * worn * hand.rng.uniform(0.6, 1.3)) + UP * (y - np.sign(y) * worn * hand.rng.uniform(0.6, 1.3)) + out * (d + hand.off(deep * 0.16)) for x, y in corners]
    tone = hand.tint(color, 0.20, 0.07)
    shift = hand.rng.uniform(0, 30, 2)
    uv = lambda q: [(p @ way + shift[0], p[2] + shift[1]) for p in q]  # noqa: E731
    n = unit(np.cross(top[1] - top[0], top[3] - top[0]))
    face(m, top, tone, SMOOTH, uv(top), n if n @ out > 0 else -n)
    for i in range(4):
        j = (i + 1) % 4
        q = [foot[i], foot[j], top[j], top[i]]
        lean = [-UP, way, UP, -way][i]
        light = [0.80, 0.96, 1.16, 0.96][i]
        face(m, q, tone * light, SMOOTH, uv(q), unit(lean + out * 0.9))


def straw_roof(m, hand, corners, lift=None, courses=4, thick=0.30, column=0.14):
    """One side of a thatched roof. corners: eave left, eave right, ridge right, ridge left, seen from outside.
    lift(x, t): how much higher it lies at x metres along the eave, t from eave 0 to ridge 1. Every course of straw lies
    over the one below and ends in uneven tufts."""
    e0, e1, r1, r0 = (np.asarray(p, float) for p in corners)
    wide = np.linalg.norm(e1 - e0)
    n = max(4, round(wide / column))
    across = np.linspace(0, 1, n + 1)
    slope = np.linalg.norm((r0 + r1 - e0 - e1) / 2)
    normal = unit(np.cross(e1 - e0, r0 - e0))
    if normal[2] < 0:
        normal = -normal
    down = unit((e0 + e1 - r0 - r1) / 2)

    def at(s, t, d):
        p = (e0 + (e1 - e0) * s) * (1 - t) + (r0 + (r1 - r0) * s) * t + normal * d
        if lift is not None:
            p = p + UP * lift(s * wide, t)
        return p

    uneven = np.convolve(hand.rng.uniform(-1, 1, n + 9), np.ones(9) / 9, "valid") * 0.10  # humps along the whole roof
    for c in range(courses):
        t0, t1 = c / courses, (c + 1) / courses
        over = 0.0 if c == 0 else 0.10 / slope  # it hangs over the course below
        broad = np.convolve(hand.rng.uniform(-1, 1, n + 7), np.ones(7) / 7, "valid") * 0.16
        tuft = hand.rng.uniform(-0.6, 1.0, n + 1) * (0.075 if c else 0.090) + broad
        bright = hand.rng.uniform(0.86, 1.12, n + 1)
        rows = []
        # the lower edge, a point where it bends, and the upper edge under the next course
        for t, d, part in ((t0 - over, 0.085, 0), (t0 - over + 0.10 / slope, 0.095, 1), (t0 + (t1 - t0) * 0.55, 0.055, 2), (t1, 0.020, 3)):
            points = []
            for i, s in enumerate(across):
                p = at(s, t, d + uneven[i] * (0.6 + 0.4 * t) + hand.off(0.006))
                if part == 0:
                    p = p + down * tuft[i]
                points.append(p)
            rows.append(points)
        shades = [0.94, 1.08, 1.0, 0.72]
        _straw_rows(m, rows, shades, bright, wide, slope * (1 - t0), normal)
        # the cut ends of the stalks below the edge
        low = [p - normal * (0.085 if c else thick) + down * (0.02 if c else -0.10) for p in rows[0]]
        if c:
            _straw_rows(m, [low, rows[0]], [0.44, 0.70], bright, wide, slope * (1 - t0) + 0.1, down - normal * 0.3)
        else:
            mid = [(p * 0.45 + q * 0.55) + down * 0.045 for p, q in zip(low, rows[0])]
            _straw_rows(m, [low, mid, rows[0]], [0.36, 0.52, 0.82], bright, wide, slope + 0.3, down)
            under = [at(s, 0.34, -thick * 0.9) for s in across]
            _straw_rows(m, [under, low], [0.20, 0.34], bright, wide, slope + 0.8, -normal)


def _straw_rows(m, rows, shades, bright, wide, v0, normal, turned=False):
    k = len(rows[0])
    p = np.array(rows)
    along = np.gradient(p, axis=1)
    up = np.gradient(p, axis=0)
    n = np.cross(along, up)
    length = np.linalg.norm(n, axis=-1, keepdims=True)
    n = n / np.maximum(length, 1e-9)
    n[(n @ np.asarray(normal)) < 0] *= -1
    n = np.where((np.abs(n).sum(-1) < 0.1)[..., None], unit(normal), n)
    u = np.linspace(0, wide, k)
    v = np.concatenate([[0], np.cumsum([np.linalg.norm(rows[i + 1][0] - rows[i][0]) for i in range(len(rows) - 1)])])
    uv = np.stack([np.broadcast_to(u, (len(rows), k)), np.broadcast_to((v0 - v)[:, None], (len(rows), k))], -1)
    if turned:  # stalks that run along the rows
        uv = uv[..., ::-1]
    color = np.zeros((len(rows), k, 3))
    for i, shade in enumerate(shades):
        tone = np.array(THATCH) * shade if shade < 1 else np.array(THATCH) + (np.array(THATCH_LIGHT) - THATCH) * (shade - 1) * 6
        color[i] = tone * bright[:, None]
    faces = []
    for j in range(len(rows) - 1):
        for i in range(k - 1):
            q = j * k + i
            pair = [(q, q + 1, q + k + 1), (q, q + k + 1, q + k)]
            w = np.cross(p[j, i + 1] - p[j, i], p[j + 1, i] - p[j, i])
            faces += pair if w @ np.asarray(normal) > 0 else [t[::-1] for t in pair]
    m.add(p.reshape(-1, 3), n.reshape(-1, 3), uv.reshape(-1, 2), faces, color.reshape(-1, 3), (STRAW, 1.0))


def straw_verge(m, hand, foot, top, out, inward, thick=0.34):
    """The rolled edge of a thatched roof along a gable, from the eave to the ridge. out: away from the gable, inward: down
    into the roof."""
    foot, top, out, inward = np.asarray(foot, float), np.asarray(top, float), unit(out), unit(inward)
    length = np.linalg.norm(top - foot)
    n = max(3, round(length / 0.24))
    rows = []
    for a, d in ((-0.20, -0.16), (0.02, 0.02), (0.34, 0.12), (0.72, 0.13), (1.0, 0.06), (1.12, -0.10)):
        points = []
        for i in range(n + 1):
            p = foot + (top - foot) * i / n
            rough = hand.off(0.012, 2)
            points.append(p + inward * (thick * a + rough[0]) + out * (d + rough[1]))
        rows.append(points)
    bright = 1 + np.convolve(hand.rng.uniform(-1, 1, n + 5), np.ones(5) / 5, "valid") * 0.14
    _straw_rows(m, rows, [1.02, 1.04, 0.96, 0.78, 0.50, 0.30], bright, length, 1.0, out, turned=True)


def straw_ridge(m, hand, start, end, reach, drop, scallop=0.34):
    """The cap of straw over the ridge, sewn down with crossed hazel rods, its lower edge cut in bows. reach: how far it comes
    down on each side, as (out, down)."""
    a, c = np.asarray(start, float), np.asarray(end, float)
    way = unit(c - a)
    length = np.linalg.norm(c - a)
    side = unit(np.cross(UP, way))
    bows = max(3, round(length / (scallop * 2)))
    n = bows * 6
    sag = [-math.sin(math.pi * i / n) * 0.09 for i in range(n + 1)]
    for s in (-1, 1):
        slope = side * s * reach - UP * drop
        normal = unit(side * s * drop + UP * reach)
        rows = []
        for t, d in ((1.0, 0.150), (0.94, 0.195), (0.5, 0.205), (0.0, 0.20)):
            points = []
            for i in range(n + 1):
                bow = abs(math.sin(math.pi * i / 6)) ** 0.7
                k = t * (0.80 + 0.20 * bow) if t > 0.8 else t
                points.append(a + way * length * i / n + UP * sag[i] + slope * k + normal * d * (1 if t else 0.9))
            rows.append(points)
        bright = hand.rng.uniform(0.90, 1.10, n + 1)
        _straw_rows(m, rows, [0.90, 1.12, 1.06, 1.0], bright, length, 2.0, normal)
        low = [p - normal * 0.16 for p in rows[0]]
        _straw_rows(m, [low, rows[0]], [0.34, 0.60], bright, length, 2.4, slope)
        rod = 0.030
        for t in (0.30, 0.66):
            for i in range(n // 3):
                p = a + way * length * (i * 3) / n + UP * sag[i * 3] + slope * t + normal * 0.215
                q = a + way * length * (i * 3 + 3) / n + UP * sag[i * 3 + 3] + slope * t + normal * 0.215
                _rod(m, p, q, normal, rod)
        for i in range(bows * 2):
            k0, k1 = i * 3, i * 3 + 3
            up, low_t = (0.30, 0.66) if i % 2 else (0.66, 0.30)
            p = a + way * length * k0 / n + UP * sag[k0] + slope * up + normal * 0.228
            q = a + way * length * k1 / n + UP * sag[k1] + slope * low_t + normal * 0.228
            _rod(m, p, q, normal, rod * 0.9)


def _rod(m, p, q, normal, size):
    side = unit(np.cross(q - p, normal)) * size / 2
    lift = unit(normal) * size * 0.6
    face(m, [p - side, q - side, q + lift, p + lift], OAK_LIGHT, SMOOTH, normal=normal - unit(side))
    face(m, [p + side, q + side, q + lift, p + lift], np.array(OAK) * 1.1, SMOOTH, normal=normal + unit(side))


def tile_roof(m, hand, corners, color=CLAY, wide=0.30, step=0.30, thick=0.030, hole=None):
    """One side of a roof of clay tiles with round ends, row over row. corners: eave left, eave right, ridge right, ridge left.
    hole(x, y): no tile where it is true, x metres along the eave and y up the slope."""
    e0, e1, r1, r0 = (np.asarray(p, float) for p in corners)
    length, slope = np.linalg.norm(e1 - e0), np.linalg.norm(r0 - e0)
    way, up = (e1 - e0) / length, (r0 - e0) / slope
    normal = unit(np.cross(way, up))
    if normal[2] < 0:
        normal = -normal
    count, rows = max(1, round(length / wide)), max(1, round(slope / step))
    wide, step = length / count, slope / rows
    b.sheet(m, e0 - normal * 0.01, e1 - e0, r0 - e0, np.array(color) * 0.30, SMOOTH, 1.2, normal)
    tip = [(-0.5, 0.32), (-0.27, 0.0), (0.27, 0.0), (0.5, 0.32)]
    for r in range(rows):
        odd = 0.5 if r % 2 else 0.0
        for i in range(count + (1 if r % 2 else 0)):
            x = (i + 0.5 - odd) * wide
            left, right = max(-wide / 2, -x), min(wide / 2, length - x)
            if right - left < wide * 0.2 or (hole is not None and hole(x, (r + 0.4) * step)):
                continue
            lean = hand.off(0.006)
            turn = hand.off(0.022)
            low = step * (r - 0.12) + hand.off(0.012)
            tone = hand.tint(color, 0.24, 0.10)
            if hand.rng.random() < 0.10:
                tone = tone * (0.62 if hand.rng.random() < 0.5 else 1.35)

            def at(q, y, d):
                q = min(max(q, left + 0.006), right - 0.006)
                return e0 + way * (x + q) + up * (y + q * turn) + normal * d

            front = [at(q * wide, low + h * step * 0.72, thick + 0.030 + lean) for q, h in tip]
            back = [at(wide / 2, step * (r + 1) + 0.02, 0.012), at(-wide / 2, step * (r + 1) + 0.02, 0.012)]
            around = front + back
            shift = hand.rng.uniform(0, 30, 2)
            uv = [((p - e0) @ way + shift[0], (p - e0) @ up + shift[1]) for p in around]
            shades = np.array([1.0, 1.12, 1.12, 1.0, 0.72, 0.72])[:, None] * tone
            face(m, around, shades, SMOOTH, uv, normal)
            for p, q in zip(front, front[1:]):
                face(m, [p, q, q - normal * (thick + 0.018), p - normal * (thick + 0.018)], tone * 0.62, SMOOTH, normal=-up)


def tile_ridge(m, hand, start, end, angle, color=CLAY, size=0.17, long=0.42):
    """Round ridge tiles, each a little over the next. angle: the slope of the roof on both sides."""
    a, c = np.asarray(start, float), np.asarray(end, float)
    length = np.linalg.norm(c - a)
    way = (c - a) / length
    side = unit(np.cross(UP, way))
    count = max(1, round(length / long))
    reach = math.pi / 2 - angle * 0.25
    turn = np.linspace(-reach, reach, 7)
    for i in range(count):
        p0, p1 = a + way * length * (i - 0.06) / count, a + way * length * (i + 1) / count
        tone = hand.tint(np.array(color) * 1.05, 0.16, 0.06)
        for t0, t1 in zip(turn, turn[1:]):
            n = side * math.sin((t0 + t1) / 2) + UP * math.cos((t0 + t1) / 2)
            ring = [(side * math.sin(t) + UP * math.cos(t)) for t in (t0, t1)]
            q = [p0 + ring[0] * size * 1.10, p0 + ring[1] * size * 1.10, p1 + ring[1] * size, p1 + ring[0] * size]
            face(m, q, [tone * 1.12, tone * 1.12, tone * 0.85, tone * 0.85], SMOOTH, normal=n)
            face(m, [q[0], q[1], p0 + ring[1] * size * 0.9, p0 + ring[0] * size * 0.9], tone * 0.55, SMOOTH, normal=-way)


def casement(
    m, hand, foot, out, width, height, leaves=2, shutter=None, box=True, frame=0.10, deep=0.075, lattice=True, arch=False, wood=OAK,
):  # fmt: skip
    """A window in a timber frame, with leaded panes, open shutters and a box for flowers. foot: the middle of its sill on the
    wall. Gives the places where flowers grow in the box, or none."""
    foot, out = np.asarray(foot, float), unit(out)
    side = unit(np.cross(UP, out))

    def at(x, y, d):
        return foot + side * x + UP * y + out * d

    w, h = width / 2, height
    pane = [(-w, 0), (w, 0), (w, h), (-w, h)]
    if arch:
        pane = [(-w, 0), (w, 0), *[(w * math.cos(a), h - w * 0.5 + w * 0.5 * math.sin(a)) for a in np.linspace(0, math.pi, 7)]]
    t = np.array([q[1] / h for q in pane])[:, None]
    face(m, [at(x, y, 0.012) for x, y in pane], np.array(b.GLASS) * (1 - t) + np.array(b.SKY_GLASS) * t, WINDOW, normal=out)
    for s in (-1, 1):  # curtains, drawn to the sides
        folds = [(w, 0.0, 0.62), (w * 0.80, 0.0, 1.0), (w * 0.60, 0.06 * h, 0.70), (w * 0.50, 0.42 * h, 0.95), (w * 0.34, 0.80 * h, 0.78), (w * 0.14, h * 0.99, 0.92)]
        for (x0, y0, k0), (x1, y1, k1) in zip(folds, folds[1:]):
            tone = np.array(CURTAIN)
            face(m, [at(s * x0, y0, 0.018), at(s * x1, y1, 0.018), at(s * w, h * 0.99, 0.018)], [tone * k0, tone * k1, tone * 0.72], WINDOW, normal=out)
    f = frame
    beam(m, hand, at(-w - f / 2, -f * 0.2, 0), at(-w - f / 2, h + f * 0.5, 0), f, deep, out, wood, bend=0.003)
    beam(m, hand, at(w + f / 2, -f * 0.2, 0), at(w + f / 2, h + f * 0.5, 0), f, deep, out, wood, bend=0.003)
    beam(m, hand, at(-w - f * 1.5, h + f / 2, 0), at(w + f * 1.5, h + f / 2, 0), f * 1.25, deep * 1.25, out, wood, bend=0.004)
    beam(m, hand, at(-w - f * 1.7, -f * 0.55, 0), at(w + f * 1.7, -f * 0.55, 0), f * 1.05, deep * 2.0, out, wood, bend=0.003)
    for i in range(1, leaves):
        x = -w + width * i / leaves
        beam(m, hand, at(x, 0, 0), at(x, h, 0), 0.055, deep * 0.75, out, wood, bend=0.0, cap=False)
    if lattice:
        bar = 0.013
        cells = max(1, round(width / 0.19))
        for i in range(1, cells):
            x = -w + width * i / cells
            face(m, [at(x - bar / 2, 0, 0.026), at(x + bar / 2, 0, 0.026), at(x + bar / 2, h, 0.026), at(x - bar / 2, h, 0.026)], LEAD, normal=out)
        rows = max(1, round(height / 0.24))
        for i in range(1, rows):
            y = h * i / rows
            face(m, [at(-w, y - bar / 2, 0.028), at(w, y - bar / 2, 0.028), at(w, y + bar / 2, 0.028), at(-w, y + bar / 2, 0.028)], LEAD, normal=out)
    if shutter is not None:
        for s in (-1, 1):
            _shutter(m, hand, at, s, w + f, width * 0.56 if leaves > 1 else width * 0.9, h, shutter, side, out)
    if not box:
        return []
    return flower_box(m, hand, at(0, -f * 1.15, deep * 1.4), side, out, width + 0.10, wood)


def _shutter(m, hand, at, s, x0, width, h, color, side, out):
    planks = max(2, round(width / 0.15))
    for i in range(planks):
        a, c = x0 + width * i / planks + 0.004, x0 + width * (i + 1) / planks - 0.004
        tone = hand.tint(color, 0.10)
        d = 0.045 + hand.off(0.004)
        q = [(s * a, 0.0), (s * c, 0.0), (s * c, h), (s * a, h)]
        shift = hand.rng.uniform(0, 20)
        face(m, [at(x, y, d) for x, y in q], tone, TIMBER, [(y + shift, x + shift) for x, y in q], out)
        for p, r in ((a, -s), (c, s)):
            face(m, [at(s * p, 0, 0), at(s * p, h, 0), at(s * p, h, d), at(s * p, 0, d)], tone * 0.7, TIMBER, normal=side * r)
    for y in (0.16 * h, 0.84 * h):
        q = [(s * (x0 + 0.02), y - 0.035), (s * (x0 + width - 0.02), y - 0.035), (s * (x0 + width - 0.02), y + 0.035), (s * (x0 + 0.02), y + 0.035)]
        face(m, [at(x, v, 0.066) for x, v in q], np.array(color) * 1.22, TIMBER, [(x, v) for x, v in q], out)
        face(m, [at(q[0][0], q[0][1], 0.045), at(q[1][0], q[1][1], 0.045), at(q[1][0], q[1][1], 0.066), at(q[0][0], q[0][1], 0.066)], np.array(color) * 0.6, TIMBER, normal=-UP)
    # a heart, cut through the boards
    c, v, k = s * (x0 + width / 2), 0.60 * h, 0.060
    heart = [(0, -1.1), (0.95, 0.05), (0.98, 0.55), (0.55, 0.88), (0, 0.5), (-0.55, 0.88), (-0.98, 0.55), (-0.95, 0.05)]
    middle = at(c, v, 0.049)
    ring = [at(c + x * k, v + y * k, 0.049) for x, y in heart]
    for p, q in zip(ring, ring[1:] + ring[:1]):
        face(m, [middle, p, q], np.array(color) * 0.16, SMOOTH, normal=out)


def flower_box(m, hand, top, side, out, width, wood=OAK, tall=0.20, deep=0.24):
    """A box for flowers on two brackets. top: the middle of its upper edge at the wall. Gives the places of the flowers."""
    top = np.asarray(top, float)

    def at(x, y, d):
        return top + side * x + UP * y + out * d

    w = width / 2
    tone = np.array(wood) * 1.25
    shift = hand.rng.uniform(0, 20)
    lean = 0.03
    front = [(-w + lean, -tall, deep - lean), (w - lean, -tall, deep - lean), (w, 0, deep), (-w, 0, deep)]
    face(m, [at(*q) for q in front], tone, TIMBER, [(q[0] + shift, q[1]) for q in front], out)
    face(m, [at(-w, -0.045, deep + 0.014), at(w, -0.045, deep + 0.014), at(w, 0.012, deep + 0.014), at(-w, 0.012, deep + 0.014)], OAK_LIGHT, TIMBER, [(-w, 0.3), (w, 0.3), (w, 0.36), (-w, 0.36)], out)
    for s in (-1, 1):
        q = [(s * (w - lean), -tall, 0), (s * (w - lean), -tall, deep - lean), (s * w, 0, deep), (s * w, 0, 0)]
        face(m, [at(*p) for p in q], tone * 0.85, TIMBER, [(p[2] + shift, p[1]) for p in q], side * s)
        b.bracket(m, at(s * w * 0.62, -tall, 0), side * 0.028, out * deep * 0.8, 0.20, OAK)
    face(m, [at(-w, -tall, 0), at(w, -tall, 0), at(w, -tall, deep - lean), at(-w, -tall, deep - lean)], tone * 0.5, SMOOTH, normal=-UP)
    face(m, [at(-w, -0.03, 0), at(w, -0.03, 0), at(w, -0.03, deep), at(-w, -0.03, deep)], (0.07, 0.05, 0.035), SMOOTH, normal=UP)
    count = max(2, round(width / 0.30))
    return [at(-w + width * (i + 0.5) / count, -0.04, deep * 0.52) for i in range(count)]


def door(m, hand, foot, out, width, height, color, arch=True, frame=0.13, deep=0.10, wood=OAK):
    """A plank door with iron bands in a frame of timber. foot: the middle of its threshold on the wall."""
    foot, out = np.asarray(foot, float), unit(out)
    side = unit(np.cross(UP, out))

    def at(x, y, d):
        return foot + side * x + UP * y + out * d

    w = width / 2
    spring = height - (w if arch else 0)

    def top_of(x):
        return spring + (math.sqrt(max(w * w - x * x, 0)) if arch else 0)

    planks = max(3, round(width / 0.17))
    for i in range(planks):
        a, c = -w + width * i / planks + 0.004, -w + width * (i + 1) / planks - 0.004
        tone = hand.tint(color, 0.13)
        d = 0.02 + hand.off(0.005)
        line = [(a, 0.0), (c, 0.0), (c, top_of(c)), ((a + c) / 2, top_of((a + c) / 2)), (a, top_of(a))]
        shift = hand.rng.uniform(0, 20)
        face(m, [at(x, y, d) for x, y in line], tone, TIMBER, [(y + shift, x + shift) for x, y in line], out)
    face(m, [at(-w, 0, 0.006), at(w, 0, 0.006), at(w, spring, 0.006), at(-w, spring, 0.006)], np.array(color) * 0.25, SMOOTH, normal=out)
    for y in (0.20 * height, 0.66 * height):
        x1 = w * 0.72
        face(m, [at(-w, y - 0.032, 0.040), at(x1, y - 0.018, 0.040), at(x1 + 0.06, y, 0.040), at(x1, y + 0.018, 0.040), at(-w, y + 0.032, 0.040)], b.IRON, SMOOTH, normal=out)
    ring = [at(w * 0.62 + 0.055 * math.cos(a), 0.46 * height + 0.055 * math.sin(a), 0.050) for a in np.linspace(0, 2 * math.pi, 9)]
    for p, q in zip(ring, ring[1:]):
        centre = at(w * 0.62, 0.46 * height, 0.050)
        face(m, [p, q, centre + (q - centre) * 0.66, centre + (p - centre) * 0.66], b.GOLD, SMOOTH, normal=out)
    beam(m, hand, at(-w - frame / 2, 0, 0), at(-w - frame / 2, spring + 0.02, 0), frame, deep, out, wood, bend=0.004)
    beam(m, hand, at(w + frame / 2, 0, 0), at(w + frame / 2, spring + 0.02, 0), frame, deep, out, wood, bend=0.004)
    if arch:
        turn = np.linspace(math.pi, 0, 6)
        r = w + frame / 2
        for a0, a1 in zip(turn, turn[1:]):
            beam(m, hand, at(r * math.cos(a0), spring + r * math.sin(a0), 0), at(r * math.cos(a1), spring + r * math.sin(a1), 0), frame, deep * 1.06, out, wood, bend=0.0, cap=False)
    else:
        beam(m, hand, at(-w - frame * 1.4, height + frame / 2, 0), at(w + frame * 1.4, height + frame / 2, 0), frame * 1.2, deep * 1.2, out, wood)


def step_stone(m, hand, middle, size, z0, z1, color=FIELD):
    """A worn block before a door."""
    x, y = middle
    w, d = size[0] / 2, size[1] / 2
    worn = 0.05
    low = [(x - w, y - d, z0), (x + w, y - d, z0), (x + w, y + d, z0), (x - w, y + d, z0)]
    mid = [(p[0], p[1], z1 - worn) for p in low]
    top = [(x + (p[0] - x) * (1 - worn / w), y + (p[1] - y) * (1 - worn / d), z1 + hand.off(0.006)) for p in low]
    tone = hand.tint(color, 0.08) * 1.12
    for i in range(4):
        j = (i + 1) % 4
        n = np.array([[0, -1, 0], [1, 0, 0], [0, 1, 0], [-1, 0, 0]][i], float)
        face(m, [low[i], low[j], mid[j], mid[i]], tone * 0.9, SMOOTH, normal=n)
        face(m, [mid[i], mid[j], top[j], top[i]], tone * 1.15, SMOOTH, normal=n + UP)
    face(m, top, tone, SMOOTH, normal=UP)
