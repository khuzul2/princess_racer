"""Builds the castle and the aqueduct of the painted landscape.

  python build_buildings.py [name ...]      Blender 5.3 as the Python module bpy, or
  blender --background --factory-startup --python-exit-code 1 --python build_buildings.py -- [name ...]

It writes <name>.glb to assets/tracks/kit/. In Godot every model gets shaders/painted_building.gdshader from
scripts/racing/painted_look.gd.
"""

import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import building_parts as b
from building_parts import AZURE, BLUE, CREAM, DARK, IVORY, RED, SAND, SLATE, SMOOTH, STONE, TRIM, WOOD
from plant_mesh import Mesh, save_glb

OUT_DIR = Path(__file__).resolve().parents[3] / "assets" / "tracks" / "kit"
LOW = -4.0  # walls go on below the ground, because the hills are not level


def outer_wall(m, start, end, top, gate=False):
    """A wall between two corner towers, with a parapet on brackets and a walk behind it."""
    a, c = np.array([*start, 0.0]), np.array([*end, 0.0])
    way = b.unit(c - a)
    out = np.array([way[1], -way[0], 0.0])
    length = np.linalg.norm(c - a)
    foot = out * 0.55
    b.sheet(m, a + foot + [0, 0, LOW], c - a, -foot * 0.7 + [0, 0, 1.6 - LOW], IVORY, STONE, toward=out)
    b.sheet(m, a + foot * 0.3 + [0, 0, 1.6], c - a, -foot * 0.3 + [0, 0, top - 1.6], IVORY, STONE, toward=out)
    deep = 1.7
    b.sheet(m, a - out * deep + [0, 0, 3.0], c - a, (0, 0, top - 3.0), SAND, STONE, toward=-out)
    b.sheet(m, a - out * deep + [0, 0, top], c - a, out * (deep + 0.42), SAND, SMOOTH, toward=(0, 0, 1))
    lip = a + out * 0.42
    b.sheet(m, lip + [0, 0, top - 0.30], c - a, (0, 0, 0.30), TRIM, SMOOTH, 3, out)
    b.sheet(m, a + [0, 0, top - 0.30], c - a, out * 0.42, DARK, SMOOTH, 3, (0, 0, -1))
    b.sheet(m, lip + [0, 0, top], c - a, (0, 0, 0.55), CREAM, STONE, 3, out)
    b.sheet(m, lip - out * 0.42 + [0, 0, top], c - a, (0, 0, 0.55), SAND, STONE, 3, -out)
    b.sheet(m, lip - out * 0.42 + [0, 0, top + 0.55], c - a, out * 0.42, TRIM, SMOOTH, 3, (0, 0, 1))
    b.corbels(m, a[:2], c[:2], top - 0.30, out[:2])
    b.battlement(m, lip[:2], (lip + c - a)[:2], top + 0.55, out[:2])
    slits = max(1, int(length / 5.2))
    for i in range(slits):
        spot = a + way * length * (i + 0.5) / slits
        if gate and abs((spot - (a + c) / 2) @ way) < 5.5:
            continue
        wall = 0.55 * 0.3 * (top - 3.6) / (top - 1.6)  # it leans back above its foot
        b.window(m, spot + out * wall + [0, 0, 3.6], out, 0.42, 1.7, 0.18, 4, sill=False, bars=False)


def gatehouse(m, y):
    """Two slim towers with a deep gate between them, a steep roof above and long banners."""
    front = y - 2.3
    wide, high = 3.5, 5.0
    line = b.arch_line(wide, high, 8, 0.12)
    line = [(x, z if z > 0 else LOW) for x, z in line]
    half, top = 3.3, 10.2
    # the wall around the opening, as a fan of pieces from the arch to its rim
    rim = [(-half, LOW), (-half, 3.3), *[(-half + 2 * half * i / 6, top) for i in range(7)], (half, 3.3), (half, LOW)]
    for i in range(len(line) - 1):
        q = [line[i], line[i + 1], rim[i + 1], rim[i]]
        b.face(m, [(x, front, z) for x, z in q], IVORY, STONE, [(x + half, z) for x, z in q], (0, -1, 0))
    for i in range(len(line) - 1):
        (x0, z0), (x1, z1) = line[i], line[i + 1]
        inward = (-(x0 + x1), 0, -(z0 + z1 - 5.0))
        b.face(m, [(x0, front, z0), (x1, front, z1), (x1, front + 1.5, z1), (x0, front + 1.5, z0)], SAND, STONE, normal=inward)
        big = 1.24
        c = [(x0, z0), (x1, z1), (x1 * big, z1 + (0.42 if z1 > 0 else 0)), (x0 * big, z0 + (0.42 if z0 > 0 else 0))]
        tint = np.array(TRIM) * (0.90 if i % 2 else 1.0)
        b.face(m, [(x, front - 0.14, z) for x, z in c], tint, normal=(0, -1, 0))
        b.face(m, [(c[3][0], front, c[3][1]), (c[2][0], front, c[2][1]), (c[2][0], front - 0.14, c[2][1]), (c[3][0], front - 0.14, c[3][1])], TRIM, normal=(c[2][0] + c[3][0], 0, c[2][1] + c[3][1] - 5))
        b.face(m, [(x0, front - 0.14, z0), (x1, front - 0.14, z1), (x1, front, z1), (x0, front, z0)], TRIM, normal=inward)
    b.face(m, [(x, front + 1.45, z) for x, z in line], WOOD, normal=(0, -1, 0))
    for z in (0.9, 2.5, 4.0):
        w = wide / 2 - (0.0 if z < 3 else 0.32)
        b.box(m, (0, front + 1.42), (2 * w, 0.10), z, z + 0.22, b.IRON, SMOOTH, 0, "ftu", 9)
    for x in (-1.05, -0.35, 0.35, 1.05):
        b.box(m, (x, front + 1.43), (0.05, 0.06), LOW, 4.5, DARK, SMOOTH, 0, "f", 9)
    # sides, back and the storey above
    b.sheet(m, (half, front, LOW), (0, 5.2, 0), (0, 0, top - LOW), IVORY, STONE, toward=(1, 0, 0))
    b.sheet(m, (-half, front, LOW), (0, 5.2, 0), (0, 0, top - LOW), IVORY, STONE, toward=(-1, 0, 0))
    b.sheet(m, (-half, front + 5.2, 2), (2 * half, 0, 0), (0, 0, top - 2), IVORY, STONE, toward=(0, 1, 0))
    b.box(m, (0, front + 2.6), (2 * half + 0.5, 5.7), top - 0.30, top, TRIM, SMOOTH, 0, "lrfbtu", 3)
    for x in (-1.5, 0.0, 1.5):
        b.window(m, (x, front, 7.0), (0, -1, 0), 0.75, 2.1)
    b.hip_roof(m, (0, front + 2.6), (2 * half + 0.3, 5.5), top, 5.2, 2.6, 0.45, AZURE)
    for s in (-1, 1):
        middle = (s * 4.1, front + 0.7)
        slits = [(-90, 3.6, 0.40, 1.5), (-90, 8.6, 0.55, 1.5)]
        b.round_tower(m, middle, 1.55, LOW, 12.8, 5.6, 12, CREAM, 0.30, slits, 0.42, 0.8, RED, bands=(6.4,))
        b.banner(m, (s * 2.42, front, 9.6), (0, -1, 0), 0.95, 3.6)


def hall(m):
    """The great hall with tall windows, buttresses and a steep roof with dormers."""
    x, y, w, d, top = -3.4, 3.0, 13.4, 9.4, 16.0
    b.box(m, (x, y), (w, d), 2.5, top, CREAM, STONE, sides="lrfb")
    b.box(m, (x, y), (w + 0.4, d + 0.4), top - 0.45, top - 0.10, TRIM, SMOOTH, sides="lrfbtu")
    b.box(m, (x, y), (w + 0.24, d + 0.24), 9.0, 9.28, TRIM, SMOOTH, sides="lrfbtu")
    b.gable_roof(m, (x, y), (w, d), top, 7.6, over=0.6, wall=CREAM)
    for s in (-1, 1):
        for i in range(4):
            wx = x - w / 2 + w * (i + 0.5) / 4
            b.window(m, (wx, y + s * d / 2, 10.2), (0, s, 0), 1.25, 4.3, 0.20, 7)
            b.window(m, (wx, y + s * d / 2, 5.0), (0, s, 0), 0.95, 2.7, 0.18)
        for i in range(1, 4):
            wx = x - w / 2 + w * i / 4
            b.box(m, (wx, y + s * (d / 2 + 0.40)), (0.8, 0.8), 2.5, 9.0, IVORY, STONE, sides="lrfb", cell=3)
            low, high = np.array([wx, y + s * (d / 2 + 0.80), 9.0]), np.array([wx, y + s * d / 2, 11.4])
            for q in (-0.4, 0.4):
                b.face(m, [low + [q, 0, 0], [high[0] + q, high[1], 9.0], high + [q, 0, 0]], IVORY, STONE, normal=(q, 0, 0))
            b.face(m, [low - [0.4, 0, 0], low + [0.4, 0, 0], high + [0.4, 0, 0], high - [0.4, 0, 0]], TRIM, normal=(0, s, 0.5))
        for wx in (x - 3.4, x + 1.2):  # dormers
            dy = y + s * (d / 2 - 0.9)
            b.box(m, (wx, dy), (1.7, 1.6), top - 0.6, top + 2.6, CREAM, STONE, sides="lrfb", cell=4)
            b.gable_roof(m, (wx, dy - s * 0.9), (3.5, 1.7), top + 2.6, 1.7, math.pi / 2, 0.22, AZURE, CREAM)
            b.window(m, (wx, dy + s * 0.8, top + 0.6), (0, s, 0), 0.8, 1.9, 0.14, 5)
    for wz in (5.4, 11.0):
        b.window(m, (x - w / 2, y, wz), (-1, 0, 0), 1.2, 3.4)
    b.window(m, (x - w / 2, y, top + 1.6), (-1, 0, 0), 1.0, 2.4)


def wing(m):
    """The tall wing whose gable looks over the gate, with a round window."""
    x, y, w, d, top = 6.4, 1.6, 7.6, 9.6, 19.0
    b.box(m, (x, y), (w, d), 2.5, top, IVORY, STONE, sides="lrfb")
    for z in (8.4, 14.0):
        b.box(m, (x, y), (w + 0.26, d + 0.26), z, z + 0.30, TRIM, SMOOTH, sides="lrfbtu")
    b.box(m, (x, y), (w + 0.4, d + 0.4), top - 0.40, top - 0.05, TRIM, SMOOTH, sides="lrfbtu")
    b.gable_roof(m, (x, y), (d, w), top, 7.4, math.pi / 2, 0.55)
    for s in (-1, 1):
        for wx in (-2.1, 2.1):
            b.window(m, (x + wx, y + s * d / 2, 9.6), (0, s, 0), 1.05, 3.2)
            b.window(m, (x + wx, y + s * d / 2, 4.6), (0, s, 0), 0.9, 2.4)
        b.window(m, (x, y + s * d / 2, 9.6), (0, s, 0), 1.25, 3.8, 0.2, 7)
        rose(m, (x, y + s * d / 2, 16.6), (0, s, 0), 1.25)
        b.window(m, (x, y + s * d / 2, top + 1.2), (0, s, 0), 0.8, 2.0)
    for wy in (-2.6, 0.4):
        b.window(m, (x + w / 2, y + wy, 9.6), (1, 0, 0), 1.0, 3.2)
        b.window(m, (x + w / 2, y + wy, 15.0), (1, 0, 0), 0.8, 2.2)


def rose(m, middle, out, r):
    """A round window with golden petals."""
    middle, out = np.asarray(middle, float), b.unit(out)
    side = b.unit(np.cross([0, 0, 1], out))
    a = np.arange(16) * b.TURN / 16

    def at(k, q, d):
        return middle + (side * math.cos(a[k % 16]) + np.array([0, 0, math.sin(a[k % 16])])) * q + out * d

    b.face(m, [at(k, r, 0.02) for k in range(16)], b.SKY_GLASS, b.WINDOW, normal=out)
    for k in range(16):
        ring = [at(k, r, 0.16), at(k + 1, r, 0.16), at(k + 1, r + 0.34, 0.16), at(k, r + 0.34, 0.16)]
        b.face(m, ring, np.array(TRIM) * (0.92 if k % 2 else 1.0), normal=out)
        lip = middle + (at(k, 9, 0) + at(k + 1, 9, 0) - 2 * middle)
        b.face(m, [at(k, r + 0.34, 0), at(k + 1, r + 0.34, 0), at(k + 1, r + 0.34, 0.16), at(k, r + 0.34, 0.16)], TRIM, normal=lip - middle)
    for k in range(0, 16, 2):
        way = at(k, 1, 0) - middle
        cross = np.cross(out, way) * 0.06
        c = middle + out * 0.06
        b.face(m, [c + way * 0.3 - cross, c + way * r - cross, c + way * r + cross, c + way * 0.3 + cross], b.GOLD, normal=out)
    b.face(m, [at(k, 0.34, 0.08) for k in range(0, 16, 2)], b.GOLD, normal=out)


def castle(m):
    corners = [(-14.4, -11.6), (14.4, -11.6), (13.6, 12.8), (-13.6, 12.8)]
    for i in range(4):
        outer_wall(m, corners[i], corners[(i + 1) % 4], 7.0, gate=i == 0)
    b.sheet(m, (-13, -11, 3.0), (26, 0, 0), (0, 23, 0), SAND, SMOOTH, 4, (0, 0, 1))
    slits = [3.6, 8.6]
    towers = [(2.6, 13.2, 9.4, BLUE), (2.8, 15.6, 10.4, AZURE), (2.7, 13.4, None, BLUE), (2.4, 14.8, 9.0, BLUE)]
    for (x, y), (r, top, roof, blue) in zip(corners, towers):
        out = math.degrees(math.atan2(y, x))
        wins = [(out + d, z, 0.55, 1.7) for z, d in zip(slits, (-24, 24))] + [(out + 60, 8.0, 0.55, 1.7), (out - 62, 7.4, 0.55, 1.7)]
        b.round_tower(m, (x, y), r, LOW, top, roof, 18, IVORY, 0.55, wins, 0.42, blue=blue, flag=RED if y < 0 or roof is None else None, bands=(6.4,))
    gatehouse(m, -11.6)
    hall(m)
    wing(m)
    # the great tower and its companions
    great = (0.9, 7.4)
    wins = [(a, z, 0.8, 2.4) for a, z in ((-90, 21.0), (90, 9.0), (60, 15.0), (120, 21.0), (0, 21.0), (180, 21.0), (90, 21.0), (90, 15.2))]
    # its pole carries a real, waving flag of the game
    b.round_tower(m, great, 2.9, 2.5, 28.0, 13.0, 20, CREAM, 0, wins, 0.50, 1.5, None, bands=(12.6, 19.6))
    b.round_tower(m, (-9.6, 7.0), 1.9, 2.5, 21.4, 9.0, 16, IVORY, 0, [(150, 15.6, 0.6, 1.9), (90, 10, 0.6, 1.9), (-120, 15.6, 0.6, 1.9)], 0.40, 1.0, None, AZURE, bands=(14.2,))
    b.round_tower(m, (10.4, -2.8), 1.7, 2.5, 23.4, 8.6, 16, CREAM, 0, [(-90, 17.2, 0.6, 1.9), (0, 17.2, 0.6, 1.9), (-45, 10.6, 0.6, 1.9)], 0.38, 1.0, RED, bands=(15.6,))
    hanging_turret(m, b.around(great, 2.8, math.radians(-38), 0), 1.0, 18.2, 24.0, 5.6, -38)
    hanging_turret(m, (-10.1, -1.7, 0), 1.25, 9.2, 17.8, 5.6, -135)
    hanging_turret(m, (10.2, 6.4, 0), 1.15, 11.0, 20.4, 5.2, 45)
    chapel(m)


def hanging_turret(m, middle, r, z0, z1, roof, out):
    """A small turret that grows out of a wall on a stone cone."""
    middle = middle[:2]
    rings = [(0.05, z0 - 2.4 * r, SAND, SMOOTH), (0.45 * r, z0 - 1.5 * r, TRIM, SMOOTH), (0.55 * r, z0 - 1.4 * r, SAND, SMOOTH)]
    rings += [(0.92 * r, z0 - 0.4 * r, TRIM, SMOOTH), (1.12 * r, z0 - 0.3 * r, TRIM, SMOOTH), (1.12 * r, z0, TRIM, SMOOTH), (r, z0 + 0.05, CREAM, STONE), (r, z1, CREAM, STONE)]
    b.lathe(m, middle, rings, 12)
    b.cone(m, middle, z1, r + 0.42, roof, r, 12, AZURE, 0.8)
    for d in (0, 75, -75):
        a = math.radians(out + d)
        b.window(m, b.around(middle, r, a, z1 - 2.6), (math.cos(a), math.sin(a), 0), 0.48, 1.5, 0.12, 4, 0.10)


def chapel(m):
    x, y, w, d, top = -7.9, -5.6, 5.0, 7.2, 8.6
    b.box(m, (x, y), (w, d), 2.5, top, IVORY, STONE, sides="lrfb")
    b.gable_roof(m, (x, y), (d, w), top, 5.0, math.pi / 2, 0.45, AZURE)
    b.window(m, (x, y - d / 2, 8.2), (0, -1, 0), 1.1, 2.9)
    x, y, w, d, top = 7.4, -6.6, 6.0, 5.0, 8.2
    b.box(m, (x, y), (w, d), 2.5, top, CREAM, STONE, sides="lrfb")
    b.hip_roof(m, (x, y), (w, d), top, 4.4, 1.6)


# --- the aqueduct -----------------------------------------------------------

SPAN = 40.5 / 4  # one module has four piers; its ends are the tops of half arches, so that modules join there
PIER, DEEP = 3.2, 2.9
SPRING, CROWN, DECK, FOOT = 16.6, 20.1, 24.0, -14.0


def aqueduct(m):
    """One module, 40.5 m long along Y. The game stretches it to the length between two towers."""
    half = SPAN * 2
    for i in range(4):
        pier(m, -half + SPAN * (i + 0.5))
    line = arch_ring()
    for i in range(5):
        y0 = -half + SPAN * i
        for s in (-1, 1):
            if (i == 0 and s < 0) or (i == 4 and s > 0):
                continue
            half_arch(m, y0, s, line)
    long = 2 * half
    for s in (-1, 1):
        out = (s, 0, 0)
        edge = s * DEEP / 2
        b.sheet(m, (edge, -half, CROWN + 0.75), (0, long, 0), (0, 0, DECK - CROWN - 1.75), IVORY, STONE, 2.6, out)
        for z, reach, high in ((DECK - 1.0, 0.34, 0.34), (DECK - 0.66, 0.20, 0.52), (DECK - 0.14, 0.42, 0.26)):
            x = s * (DEEP / 2 + reach)
            b.sheet(m, (x, -half, z), (0, long, 0), (0, 0, high), TRIM if reach > 0.3 else CREAM, SMOOTH if reach > 0.3 else STONE, 5.1, out)
            b.sheet(m, (edge, -half, z), (0, long, 0), (s * reach, 0, 0), SAND, SMOOTH, 5.1, (0, 0, -1))
            b.sheet(m, (edge, -half, z + high), (0, long, 0), (s * reach, 0, 0), TRIM, SMOOTH, 5.1, (0, 0, 1))
        for k in range(28):
            y = -half + long * (k + 0.5) / 28
            b.bracket(m, np.array([edge, y, DECK - 1.0]), np.array([0, 0.18, 0]), np.array([s * 0.30, 0, 0]), 0.60)
        # a low parapet with posts
        px = s * (DEEP / 2 + 0.12)
        b.box(m, (px, 0), (0.36, long), DECK + 0.12, DECK + 0.72, CREAM, STONE, sides="lr", cell=5.1)
        b.box(m, (px, 0), (0.50, long), DECK + 0.72, DECK + 0.88, TRIM, SMOOTH, sides="lrt", cell=5.1)
        for k in range(8):
            y = -half + long * (k + 0.5) / 8
            b.box(m, (px, y), (0.60, 0.75), DECK + 0.12, DECK + 1.15, IVORY, STONE, sides="lrfb", cell=9)
            b.box(m, (px, y), (0.76, 0.90), DECK + 1.15, DECK + 1.32, TRIM, SMOOTH, sides="lrfbt", cell=9)
    b.sheet(m, (-DEEP / 2, -half, DECK + 0.12), (DEEP, 0, 0), (0, long, 0), SAND, SMOOTH, 5.1, (0, 0, 1))


def arch_ring(steps=7):
    """Half an arch from its top to the pier, as (away from the middle, up)."""
    r = (SPAN - PIER) / 2
    a = np.linspace(math.pi / 2, 0, steps + 1)
    return [(r * math.cos(t), SPRING + (CROWN - SPRING) * math.sin(t)) for t in a]


def half_arch(m, y0, s, line):
    top = CROWN + 0.75
    for x in (-1, 1):
        edge, out = x * DEEP / 2, (x, 0, 0)
        for i, ((u0, z0), (u1, z1)) in enumerate(zip(line, line[1:])):
            q = [(u0, z0), (u1, z1), (SPAN / 2 * (i + 1) / (len(line) - 1), top), (SPAN / 2 * i / (len(line) - 1), top)]
            b.face(m, [(edge, y0 + s * u, z) for u, z in q], IVORY, STONE, [(y0 + s * u, z) for u, z in q], out)
            # wedge stones along the arch, light and dark in turn
            c = np.array([0.0, SPRING])
            grow = 1 + 0.72 / np.hypot(u0 - c[0], z0 - c[1]), 1 + 0.72 / np.hypot(u1 - c[0], z1 - c[1])
            o0, o1 = c + (np.array([u0, z0]) - c) * grow[0], c + (np.array([u1, z1]) - c) * grow[1]
            tint = np.array(TRIM) * (0.86 if i % 2 else 1.0)
            e = x * (DEEP / 2 + 0.13)
            b.face(m, [(e, y0 + s * u, z) for u, z in ((u0, z0), (u1, z1), o1, o0)], tint, normal=out)
            b.face(m, [(edge, y0 + s * o0[0], o0[1]), (edge, y0 + s * o1[0], o1[1]), (e, y0 + s * o1[0], o1[1]), (e, y0 + s * o0[0], o0[1])], tint, normal=(0, s * o0[0], 1))
            b.face(m, [(edge, y0 + s * u0, z0), (edge, y0 + s * u1, z1), (e, y0 + s * u1, z1), (e, y0 + s * u0, z0)], tint, normal=(0, -s * u1, -1))
        (u1, z1), wide = line[-1], SPAN / 2
        b.face(m, [(edge, y0 + s * u1, z1), (edge, y0 + s * wide, z1), (edge, y0 + s * wide, top)], IVORY, STONE, [(y0 + s * u1, z1), (y0 + s * wide, z1), (y0 + s * wide, top)], out)
    for (u0, z0), (u1, z1) in zip(line, line[1:]):
        b.sheet(m, (-DEEP / 2, y0 + s * u0, z0), (DEEP, 0, 0), (0, s * (u1 - u0), z1 - z0), SAND, SMOOTH, 1.6, (0, -s * u1, -1))


def pier(m, y):
    w, d = DEEP, PIER
    b.box(m, (0, y), (w, d), 0.6, SPRING - 0.9, CREAM, STONE, sides="lrfb", slope=0.22)
    b.box(m, (0, y), (w + 1.3, d + 1.3), FOOT, 0.2, IVORY, STONE, sides="lrfb", cell=5, slope=0.5)
    b.box(m, (0, y), (w + 1.5, d + 1.5), 0.2, 0.6, TRIM, SMOOTH, sides="lrfbt", cell=9)
    b.box(m, (0, y), (w + 0.36, d + 0.36), SPRING - 0.9, SPRING - 0.62, TRIM, SMOOTH, sides="lrfbtu", cell=9)
    b.box(m, (0, y), (w + 0.12, d + 0.06), SPRING - 0.62, SPRING - 0.30, CREAM, SMOOTH, sides="lrfb", cell=9)
    b.box(m, (0, y), (w + 0.62, d + 0.56), SPRING - 0.30, SPRING, TRIM, SMOOTH, sides="lrfbtu", cell=9)
    for s in (-1, 1):  # a slim pilaster up both faces to the cornice
        x = s * (DEEP / 2 + 0.10)
        b.box(m, (x, y), (0.36, 1.15), SPRING, DECK - 1.0, CREAM, STONE, sides="lrfb", cell=3)


def aqueduct_tower(m):
    """Stands where two modules meet and at both ends."""
    w, foot, top, slope = 5.4, 2.1, 27.0, 0.25
    b.box(m, (0, 0), (w + 1.5, w + 1.5), FOOT, 1.6, IVORY, STONE, sides="lrfb", cell=4, slope=0.6)
    b.box(m, (0, 0), (w + 1.7, w + 1.7), 1.6, foot, TRIM, SMOOTH, sides="lrfbt", cell=9)
    b.box(m, (0, 0), (w, w), foot, top, CREAM, STONE, sides="lrfb", slope=slope)
    b.box(m, (0, 0), (w + 0.3, w + 0.3), 15.6, 16.0, TRIM, SMOOTH, sides="lrfbtu", cell=9)
    g = w / 2 + 0.62
    b.box(m, (0, 0), (2 * g, 2 * g), top, top + 1.5, IVORY, STONE, sides="lrfbu", cell=3)
    b.box(m, (0, 0), (2 * g + 0.24, 2 * g + 0.24), top + 1.5, top + 1.76, TRIM, SMOOTH, sides="lrfbtu", cell=9)
    for i in range(4):
        a = i * math.pi / 2
        out, side = b.turned((0, -1, 0), a), b.turned((1, 0, 0), a)
        for k in range(5):
            spot = out * w / 2 + side * (k - 2) * 1.12 + [0, 0, top]
            b.bracket(m, spot, side * 0.20, out * 0.60, 1.25)
        for z, wide, high, frame, steps in ((21.0, 1.25, 3.6, 0.20, 7), (10.4, 0.7, 2.6, 0.18, 6)):
            wall = w / 2 + slope * (top - z) / (top - foot)
            b.window(m, out * wall + [0, 0, z], out, wide, high, frame, steps)
    b.hip_roof(m, (0, 0), (2 * g, 2 * g), top + 1.9, 9.0, 0, 0.55, BLUE, tip=1.3, flag=RED)


BUILDINGS = dict(kit_royal_castle_citadel=castle, kit_royal_viaduct_arch=aqueduct, kit_royal_viaduct_tower=aqueduct_tower)


def main():
    asked = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    for name in asked or BUILDINGS:
        m = Mesh()
        BUILDINGS[name](m)
        m = b.open_sky(m)
        count = save_glb(OUT_DIR / f"{name}.glb", name, [m], "PaintedBuilding")
        print(name, count, "triangles")


if __name__ == "__main__":
    main()
