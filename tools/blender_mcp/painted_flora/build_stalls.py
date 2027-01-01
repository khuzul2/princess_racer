"""Builds the stall that stands behind each mount of the court, and the pennants that fly over them.

  python build_stalls.py [names]      Blender 5.3 as the Python module bpy, or
  blender --background --factory-startup --python-exit-code 1 --python build_stalls.py -- [names]

It writes kit_house_stall.glb and kit_court_flag_<colour>.glb to assets/tracks/kit/, painted for
shaders/painted_building.gdshader, see building_parts.py and house_parts.py. The front of the stall looks along -Y, which is
+Z in Godot. A pennant is tied at 0, 0, 0 and flies along x; the shader waves it. scripts/racing/painted_court.gd finds the
place of its pennant in the extras of the stall, next to what build_houses.py describes.
"""

import math
import sys
from pathlib import Path

import bpy  # noqa: F401  outside Blender it brings mathutils
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import building_parts as b
import house_parts as h
from build_court import basket, span
from build_houses import BACK, FRONT, LEFT, RIGHT, House, barrel, lantern
from building_parts import CLOTH, SMOOTH
from house_parts import CLAY, OAK, UP
from plant_mesh import Mesh, save_glb, unit

OUT = Path(__file__).resolve().parents[3] / "assets" / "tracks" / "kit"
RED, GILT = (0.420, 0.030, 0.042), (0.760, 0.470, 0.130)
BOARD = np.array(OAK) * 1.45
FLAGS = {"red": RED, "violet": (0.165, 0.050, 0.330), "green": (0.030, 0.200, 0.085), "blue": (0.035, 0.120, 0.400), "rose": (0.560, 0.120, 0.230)}


def cloth(m, at, stripes, rows, kind=SMOOTH):
    """A bent cloth at(u, t), t from 0 to 1, in stripes: (from u, to u, colour)."""
    t = np.linspace(0, 1, rows + 1)
    d = 1e-3
    for u0, u1, color in stripes:
        parts = max(1, round((u1 - u0) / 0.2))
        u = np.linspace(u0, u1, parts + 1)
        p, n, uv = [], [], []
        for v in t:
            for x in u:
                q = at(x, v)
                p.append(q)
                n.append(unit(np.cross(at(x + d, v) - q, (at(x, v + d) - q) if v < 1 else (q - at(x, v - d)))))
                uv.append((x, v * 2.2))
        n = np.array(n)
        if n[:, 2].mean() < 0:
            n = -n
        k = parts + 1
        faces = [f for j in range(rows) for i in range(parts) for q in [j * k + i] for f in ((q, q + 1, q + k + 1), (q, q + k + 1, q + k))]
        a, c, e = (np.array(p)[list(faces[0])][i] for i in range(3))
        if np.cross(c - a, e - a) @ n[0] < 0:
            faces = [f[::-1] for f in faces]
        m.add(p, n, uv, faces, color, (kind, 1.0))


def scallops(m, start, end, count, out, straight=0.15, round_=0.13, color=RED, steps=8):
    """The lower edge of a canopy, cut in bows with a golden hem. It hangs from the line from start to end."""
    a, c = np.asarray(start, float), np.asarray(end, float)
    way = (c - a) / count
    wide = np.linalg.norm(way)
    hem = 0.032
    for i in range(count):
        line = []
        for j in range(steps + 1):
            s = j / steps
            deep = straight + round_ * math.sqrt(max(0.0, 1 - (2 * s - 1) ** 2))
            line.append((a + way * (i + s), deep, (i + s) * wide))
        for (p, d0, _), (q, d1, _) in zip(line, line[1:]):
            lean = np.asarray(out, float) * 0.10
            rows = [(0.0, 0.0), (d0 - hem, d1 - hem), (d0, d1)]
            for (x0, x1), (y0, y1), tone in zip(rows, rows[1:], (color, GILT)):
                points = [p - UP * x0 + lean * x0, q - UP * x1 + lean * x1, q - UP * y1 + lean * y1, p - UP * y0 + lean * y0]
                b.face(m, points, tone, CLOTH, [(x0, i), (x1, i), (y1, i), (y0, i)], out)


def board(m, hand, a, c, wide, deep, out, color=BOARD):
    """A sawn board from a to c that one sees from both sides."""
    a, c, out = np.asarray(a, float), np.asarray(c, float), unit(out)
    way = unit(c - a)
    side = np.cross(out, way)
    tone = hand.tint(color, 0.16)
    shift = hand.rng.uniform(0, 30)
    length = np.linalg.norm(c - a)
    ring = [(-wide / 2, deep / 2), (wide / 2, deep / 2), (wide / 2, -deep / 2), (-wide / 2, -deep / 2)]
    for i, n in enumerate((out, side, -out, -side)):
        p, q = ring[i], ring[(i + 1) % 4]
        v = 0.0 if i % 2 else wide
        points = [a + side * p[0] + out * p[1], a + side * q[0] + out * q[1], c + side * q[0] + out * q[1], c + side * p[0] + out * p[1]]
        b.face(m, points, tone * (1.12 if i % 2 else 1.0), h.TIMBER, [(shift, shift), (shift, shift + v + 0.03), (shift + length, shift + v + 0.03), (shift + length, shift)], n)
    for p, n in ((a, -way), (c, way)):
        b.face(m, [p + side * x + out * y for x, y in ring], tone * 1.2, SMOOTH, normal=n)


def fence(m, hand, start, end, z0, z1, out, wide=0.19, gap=0.012):
    """A wall of upright boards between two rails."""
    a, c = np.array([*start, 0.0]), np.array([*end, 0.0])
    way, length = unit(c - a), np.linalg.norm(c - a)
    count = round(length / wide)
    step = length / count
    for i in range(count):
        p = a + way * step * (i + 0.5)
        board(m, hand, p + UP * z0, p + UP * (z1 + hand.off(0.012)), step - gap, 0.042, out)
    for z in (z0 + 0.20, z1 - 0.16):
        board(m, hand, a + UP * z - unit(out) * 0.045, c + UP * z - unit(out) * 0.045, 0.12, 0.05, out, OAK)


def brace(m, hand, post, foot, top, size=0.105):
    """A bent brace in the corner between a post and the beam above. foot: where it leaves the post, top: where it meets the
    beam."""
    foot, top = np.asarray(foot, float), np.asarray(top, float)
    corner = np.array([foot[0], foot[1], top[2]])
    line = [foot * (1 - t) ** 2 + (corner * 0.45 + (foot + top) * 0.275) * 2 * t * (1 - t) + top * t**2 for t in np.linspace(0, 1, 4)]
    for p, q in zip(line, line[1:]):
        h.post(m, hand, p - unit(q - p) * 0.012, q + unit(q - p) * 0.012, size)


def bale(m, hand, middle, z, angle, size=(0.92, 0.46, 0.44)):
    """A bale of straw, tied twice."""
    tone = hand.tint(np.array(h.THATCH) * 1.15, 0.10)
    b.box(m, middle, size[:2], z, z + size[2], tone, h.STRAW, angle, "lrfbt", 0.4)
    for s in (-1, 1):
        c = np.array([middle[0], middle[1], 0.0]) + b.turned((s * size[0] * 0.26, 0, 0), angle)
        b.box(m, c, (0.022, size[1] + 0.014), z, z + size[2] + 0.007, np.array(OAK) * 0.8, SMOOTH, angle, "lrfbt", 9)


def heap(m, hand, middle, radius, z, high, color=h.THATCH):
    """A heap of straw."""
    rings, edges = 5, 16
    rough = hand.off(0.10, edges)
    for j in range(rings):
        for i in range(edges):
            def at(j, i):
                t, a = j / rings, 2 * math.pi * i / edges
                r = radius * t * (1 + rough[i % edges] * t)
                return np.array([middle[0] + r * math.cos(a), middle[1] + r * math.sin(a), z + high * (math.cos(t * math.pi) * 0.5 + 0.5)])

            q = [at(j, i), at(j + 1, i), at(j + 1, i + 1), at(j, i + 1)]
            shade = [1.25 - 0.10 * j, 1.15 - 0.10 * j, 1.15 - 0.10 * j, 1.25 - 0.10 * j]
            q, shade = (q[:3], shade[:3]) if j == 0 else (q, shade)
            b.face(m, q, np.array(shade)[:, None] * np.array(color), h.STRAW, [(p[0] + p[1], p[1] - p[0]) for p in q], UP)


def horseshoe(m, middle, out, size=0.085):
    side = unit(np.cross(UP, out))
    line = [np.asarray(middle, float) + side * size * 0.86 * math.sin(a) - UP * size * math.cos(a) for a in np.radians(np.linspace(-150, 150, 11))]
    b.tube(m, line, 0.014, b.GOLD, 5)


def stall():
    """Two bays between oak posts: under a canopy of red cloth, behind a balustrade, straw and barrels; under clay tiles a box
    with a gate. They stand on one floor of stone."""
    house = House(41)
    m, hand = house.m, house.hand
    X, Y, E, R = 2.85, 1.60, 2.55, 3.78  # half length, half depth, height of the plates and of the ridge
    over, side_over = 0.42, 0.30
    tan = (R - E) / Y
    ey, ez, lx = Y + over, E - over * tan, X + side_over

    # floor
    b.box(m, (0, 0), (2 * X + 0.62, 2 * Y + 0.66), -0.5, 0.085, h.FIELD, SMOOTH, 0, "lrfb", 0.9)
    b.sheet(m, (-X - 0.31, -Y - 0.33, 0.085), (2 * X + 0.62, 0, 0), (0, 2 * Y + 0.66, 0), np.array(h.FIELD) * 1.25, b.STONE, 0.9, UP)
    b.sheet(m, (0.1, -Y + 0.15, 0.098), (X - 0.2, 0, 0), (0, 2 * Y - 0.3, 0), np.array(h.THATCH) * 1.05, h.STRAW, 0.6, UP)

    # posts on blocks of stone, plates, ties and the frame of the roof
    for x in (-X, 0.0, X):
        for y in (-Y, Y):
            h.step_stone(m, hand, (x, y), (0.36, 0.36), 0.0, 0.26, h.FIELD)
            h.post(m, hand, (x, y, 0.24), (x, y, E + 0.02), 0.19)
            house.block((x, y, E / 2), (0.26, 0.26, E))
            inward = -np.sign(y)
            brace(m, hand, (x, y), (x, y + inward * 0.08, E - 0.66), (x, y + inward * 0.64, E - 0.05))
            for s in (-1, 1):
                if abs(x + s * 0.6) < X:
                    brace(m, hand, (x, y), (x + s * 0.08, y, E - 0.68), (x + s * 0.66, y, E - 0.05))
        h.post(m, hand, (x, -Y - 0.26, E + 0.07), (x, Y + 0.26, E + 0.07), 0.17)
        h.post(m, hand, (x, 0, E + 0.1), (x, 0, R - 0.10), 0.13)
        for q in (-1, 1):
            h.post(m, hand, (x, q * (ey - 0.05), ez + 0.00), (x, 0, R - 0.09), 0.115)
            h.post(m, hand, (x, q * 0.04, E + 0.45), (x, q * 0.68, R - 0.62), 0.085)
    for y in (-Y, Y):
        h.post(m, hand, (-X - 0.34, y, E + 0.02), (X + 0.34, y, E + 0.02), 0.19)
    b.tube(m, [(-lx - 0.04, 0, R - 0.02), (0.1, 0, R - 0.02)], 0.050, np.array(OAK) * 1.2, 8)

    # the canopy, pulled tight over the ridge; between the rafters it sags
    x0, x1 = -lx, 0.02
    bows = 7
    wide, line = (x1 - x0) / bows, 0.092
    stripes = []
    for i in range(bows):
        a = x0 + wide * i
        stripes += [(a + line / 2 if i else a, a + wide - line / 2, RED)]
        if i < bows - 1:
            stripes += [(a + wide - line / 2, a + wide + line / 2, GILT)]
    for q in (-1, 1):
        def at(x, t, q=q):
            droop = 0.085 * math.sin(math.pi * t) * (0.55 + 0.45 * abs(math.sin(math.pi * (x - x0) / (x1 - x0))))
            return np.array([x, q * ey * (1 - t), ez + (R - ez) * t + 0.035 - droop])

        cloth(m, at, stripes, 7)
        scallops(m, (x0, q * ey, ez + 0.035), (x1, q * ey, ez + 0.035), bows, (0, q, 0))
        foot, top = np.array([x0, q * ey, ez + 0.035]), np.array([x0, 0, R + 0.035])
        low = UP * 0.17
        hem = UP * 0.032
        b.face(m, [foot, top, top - low, foot - low], RED, SMOOTH, normal=LEFT)
        b.face(m, [foot - low + LEFT * 0.004, top - low + LEFT * 0.004, top - low + hem + LEFT * 0.004, foot - low + hem + LEFT * 0.004], GILT, SMOOTH, normal=LEFT)

    # the tiles
    t0, t1 = 0.06, lx
    for q in (-1, 1):
        ends = [(t0, q * ey, ez), (t1, q * ey, ez), (t1, 0, R), (t0, 0, R)]
        h.tile_roof(m, hand, ends if q < 0 else [ends[1], ends[0], ends[3], ends[2]], CLAY, 0.28, 0.27)
        foot, up = np.array([0, q * ey, ez]), unit(np.array([0, -q * ey, R - ez]))
        slope = math.hypot(ey, R - ez)
        n = unit(np.array([0, q * (R - ez), ey]))
        b.face(m, [foot + [t0, 0, 0] - n * 0.04, foot + [t1, 0, 0] - n * 0.04, foot + [t1, 0, 0] + up * slope - n * 0.04, foot + [t0, 0, 0] + up * slope - n * 0.04], np.array(OAK) * 0.55, h.TIMBER, normal=-n)
        h.beam(m, hand, foot + [t0, 0, -0.08], foot + [t1, 0, -0.08], 0.13, 0.045, (0, q, 0), np.array(OAK) * 1.1)
        for x, s in ((t0, -1), (t1, 1)):
            p = foot + [x, 0, -0.03]
            h.beam(m, hand, p, p + up * (slope + 0.02), 0.21, 0.05, (s, 0, 0), np.array(OAK) * 1.15, bend=0.006)
    h.tile_ridge(m, hand, (t0 - 0.03, 0, R + 0.01), (t1 + 0.03, 0, R + 0.01), math.atan(tan), CLAY)

    # the bay on the left: a balustrade like that of the court, straw and barrels behind it
    rail = Mesh()
    rail_from = span(8, 2.45)
    p, n, uv, f, color, flag, _ = rail_from.arrays()
    turn = np.array([[0, 1, 0], [-1, 0, 0], [0, 0, 1.0]]).T
    rail.add(p @ turn + [-X / 2, -Y, 0.0], n @ turn, uv, f, color, flag)
    p, n, uv, f, color, flag, _ = rail.arrays()
    m.add(p, n, uv, f, color, flag)
    fence(m, hand, (-X + 0.1, Y), (-0.1, Y), 0.10, 1.38, FRONT)
    fence(m, hand, (-X, -Y + 0.1), (-X, Y - 0.1), 0.10, 1.16, LEFT)
    bale(m, hand, (-2.05, 1.16), 0.09, 0.06)
    bale(m, hand, (-1.05, 1.18), 0.09, -0.05)
    bale(m, hand, (-1.60, 1.14), 0.53, 0.10)
    bale(m, hand, (-2.42, 0.10), 0.09, 1.50)
    barrel(m, hand, (-0.48, 0.98), 0.09)
    barrel(m, hand, (-0.44, 0.30), 0.09, 0.25, 0.66)
    heap(m, hand, (-1.45, 0.35), 0.75, 0.085, 0.20)

    # the bay on the right: a box with a gate, a manger full of hay and a heap of straw
    fence(m, hand, (0.1, Y), (X - 0.1, Y), 0.10, 1.38, FRONT)
    fence(m, hand, (X, Y - 0.1), (X, -Y + 0.1), 0.10, 1.16, RIGHT)
    fence(m, hand, (0.0, Y - 0.1), (0.0, -Y + 0.1), 0.10, 1.16, RIGHT)
    fence(m, hand, (1.55, -Y), (X - 0.1, -Y), 0.10, 1.12, FRONT)
    g0, g1 = 0.14, 1.50
    for x in np.linspace(g0 + 0.09, g1 - 0.09, 7):
        board(m, hand, (x, -Y, 0.16), (x, -Y, 1.16), 0.172, 0.036, FRONT, np.array(OAK) * 1.8)
    for z in (0.28, 1.06):
        board(m, hand, (g0, -Y - 0.036, z), (g1, -Y - 0.036, z), 0.125, 0.036, FRONT, np.array(OAK) * 1.25)
    for z0, z1 in ((0.34, 1.00), (1.00, 0.34)):
        board(m, hand, (g0 + 0.05, -Y - 0.034, z0), (g1 - 0.05, -Y - 0.034, z1), 0.105, 0.030, FRONT, np.array(OAK) * 1.25)
    for z in (0.28, 1.06):  # its hinges and the latch
        b.face(m, [(g0 - 0.05, -Y - 0.060, z - 0.024), (g0 + 0.34, -Y - 0.060, z - 0.012), (g0 + 0.34, -Y - 0.060, z + 0.012), (g0 - 0.05, -Y - 0.060, z + 0.024)], b.IRON, SMOOTH, normal=FRONT)
    b.tube(m, [(g1 - 0.03, -Y - 0.07, 0.86), (g1 + 0.12, -Y - 0.07, 0.86)], 0.015, b.IRON, 6)
    horseshoe(m, (X / 2 + 0.02, -Y - 0.115, E + 0.02), FRONT)
    for y in (0.95, 1.42):
        fence(m, hand, (0.62, y), (2.30, y), 0.52, 0.94, FRONT, 0.17)
    b.box(m, (1.46, 1.185), (1.68, 0.47), 0.50, 0.54, np.array(OAK), h.TIMBER, 0, "lrfbtu", 0.9)
    for x in (0.70, 2.22):
        for y in (1.00, 1.36):
            h.post(m, hand, (x, y, 0.08), (x, y, 0.56), 0.10)
    heap(m, hand, (1.30, 1.18), 0.50, 0.80, 0.30, h.THATCH_LIGHT)
    heap(m, hand, (1.82, 1.19), 0.42, 0.80, 0.22, h.THATCH_LIGHT)
    heap(m, hand, (1.50, 0.05), 0.95, 0.095, 0.16)

    # baskets of flowers at the corners, a lantern between the bays, and the pole of the pennant
    for x in (-X, X):
        y = -Y - 0.36
        b.tube(m, [(x, -Y - 0.05, 1.86), (x, y + 0.10, 2.02), (x, y, 2.05), (x, y - 0.05, 2.00), (x, y, 1.96)], [0.015, 0.014, 0.013, 0.010, 0.006], b.IRON, 5, 2)
        basket(m, (x, y), 1.60, 1.965)
        house.plants.append(["hanging", x, 1.605, -y, 0.86, 0.75 if x < 0 else 0.25])
    lantern(m, hand, (0.0, -Y - 0.10, 2.12), FRONT, 1.05)
    b.tube(m, [(0, 0, R - 0.5), (0, 0, R + 1.72)], [0.036, 0.024], np.array(OAK) * 1.5, 8)
    b.lathe(m, (0, 0), [(0.0, R + 1.68, b.GOLD, SMOOTH), (0.045, R + 1.71, b.GOLD, SMOOTH), (0.066, R + 1.775, b.GOLD, SMOOTH), (0.045, R + 1.84, b.GOLD, SMOOTH), (0.014, R + 1.87, b.GOLD, SMOOTH), (0.0, R + 1.99, b.GOLD, SMOOTH)], 10)
    b.lathe(m, (-lx - 0.05, 0), [(0.0, R - 0.10, b.GOLD, SMOOTH), (0.07, R - 0.05, b.GOLD, SMOOTH), (0.085, R + 0.01, b.GOLD, SMOOTH), (0.055, R + 0.08, b.GOLD, SMOOTH), (0.018, R + 0.12, b.GOLD, SMOOTH), (0.0, R + 0.26, b.GOLD, SMOOTH)], 10)

    lean = math.degrees(math.atan(tan))
    for q in (-1, 1):
        house.block((0, q * ey / 2, (ez + R) / 2 - 0.06), (2 * lx, math.hypot(ey, R - ez), 0.16), -q * lean)
    for y, tall in ((-Y, 1.12), (Y, 1.38)):
        house.block((0, y, tall / 2), (2 * X, 0.22, tall))
    for x in (-X, 0.0, X):
        house.block((x, 0, 0.58), (0.16, 2 * Y, 1.16))
    house.save("stall", flag=[0.0, R + 1.62, 0.0])


def flag(name):
    """A pennant with two tails, a golden hem and a golden star. UV.x counts metres from the pole, so that the shader knows how far
    it swings."""
    m = Mesh()
    color = FLAGS[name]
    long, notch, tall, narrow, hem = 1.70, 0.58, 0.60, 0.40, 0.045
    steps = 16

    def at(s, v):
        """s along the pennant from the pole to its end, v from its lower edge 0 to the upper one 1."""
        x = s * (long - notch * (1 - abs(2 * v - 1)))
        high = tall + (narrow - tall) * x / long
        return np.array([x, 0.0, -tall / 2 + (v - 0.5) * high])

    cuts = [(0.0, hem / 0.5, GILT), (hem / 0.5, 0.40, color), (0.40, 0.5, color), (0.5, 0.60, color), (0.60, 1 - hem / 0.5, color), (1 - hem / 0.5, 1.0, GILT)]
    for v0, v1, tone in cuts:
        for i in range(steps):
            q = [at(i / steps, v0), at((i + 1) / steps, v0), at((i + 1) / steps, v1), at(i / steps, v1)]
            b.face(m, q, GILT if i == steps - 1 else tone, CLOTH, [(p[0], p[2]) for p in q], FRONT)
    for side in (1, -1):  # a star on both sides
        c = np.array([0.42, -0.008 * side, -tall / 2])
        ring = [c + np.array([math.sin(a), 0, math.cos(a)]) * (0.145 if k % 2 == 0 else 0.062) for k, a in enumerate(np.linspace(0, 2 * math.pi, 11)[:-1])]
        for p, q in zip(ring, ring[1:] + ring[:1]):
            b.face(m, [c, p, q], GILT, CLOTH, [(w[0], w[2]) for w in (c, p, q)], (0, -side, 0))
    light = b.open_sky(m, 24, 1.0, -50.0, 0.02)
    path = OUT / f"kit_court_flag_{name}.glb"
    print(path.name, save_glb(path, f"kit_court_flag_{name}", [light], "PaintedBuilding"), "triangles")


if __name__ == "__main__":
    names = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    for name in names or ["stall", *FLAGS]:
        stall() if name == "stall" else flag(name)
