"""Builds the stone terrace around the platform of the flying mounts: a level floor up to its rim, a bed for the roses outside
the balustrade, and below them small arches on corbels. Without it the drawn ground falls away under both.

  python build_eyrie_terrace.py      Blender 5.3 as the Python module bpy, or
  blender --background --factory-startup --python-exit-code 1 --python build_eyrie_terrace.py

It writes kit_eyrie_terrace.glb to assets/tracks/kit/, with two parts:
  kit_eyrie_terrace                  painted stone for shaders/painted_building.gdshader, see building_parts.py. Its value
                                     "plants" lists what PaintedLandscape plants between the roses, as for the cliff.
  kit_eyrie_terrace_body-colonly     the same without arches. Godot makes the body from it that one stands on.
Z is up, the middle of the platform is at 0, 0 and the height is that of the track. Angles are degrees in the track, from +X
towards +Z, as in royal_proving_grounds.gd.
"""

import math
import sys
from pathlib import Path

import bpy  # noqa: F401  outside Blender it brings mathutils
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import building_parts as b
from building_parts import SMOOTH, STONE
from plant_mesh import Mesh, save_glb

NAME = "kit_eyrie_terrace"
OUT = Path(__file__).resolve().parents[3] / "assets" / "tracks" / "kit" / f"{NAME}.glb"
SEED = 11

MIDDLE = (64.0, -58.0)
FLOOR = 21.955  # the painted floor of the platform lies at 22.00 and covers this one where it is level
FROM, TO = 146.5, 481.5  # the ramp comes up between 121.5 and 146.5 degrees
OPEN = (220.6, 233.4)  # here the mounts take off: no balustrade, no roses
ROSES = [  # first angle, step and count of the balustrades; roses grow outside of every second one
    (148.0, 6.8, 11), (238.0, 242.0 / 38.0, 39),
]  # fmt: skip
WATER = [(163.4, 185.8), (185.8, 201.3)]  # the waterfalls come out from under the terrace through two wide arches
INSIDE, BED, KERB, RIM = 15.9, 18.66, 19.72, 20.14  # metres from the middle
WALL, FRONT, UNDER = 18.95, 19.62, 21.46  # the wall, the arches before it, and the underside of the slab
SPRING = 18.1  # the back of the two caves from which the water comes

PAVING = (0.860, 0.700, 0.490)
EARTH = (0.105, 0.190, 0.055)
STONE_PAINT = (0.850, 0.745, 0.575)
WALL_PAINT = (0.700, 0.600, 0.450)
CAVE = [(17.6, (0.200, 0.235, 0.270)), (20.3, (0.170, 0.205, 0.245)), (20.9, (0.105, 0.125, 0.160)), (UNDER, (0.060, 0.070, 0.095))]


def arc(a, c):
    """The same arc for Blender, whose Y runs the other way."""
    return (-math.radians(c), -math.radians(a))


def steps(a, c, wide=1.1):
    return max(1, round(math.radians(c - a) * 19.5 / wide))


def spot(angle, r, z):
    return np.array([r * math.cos(math.radians(angle)), -r * math.sin(math.radians(angle)), z])


def tinted(rings, light):
    return [(r, z, tuple(np.array(color) * light), kind) for r, z, color, kind in rings]


def cornice(top_z):
    """The edge of the slab, from its underside up to its top. Every stone is laid by itself."""
    return [
        (19.88, UNDER, STONE_PAINT, SMOOTH), (20.00, 21.58, STONE_PAINT, SMOOTH), (20.00, 21.70, STONE_PAINT, SMOOTH),
        (RIM, 21.80, STONE_PAINT, SMOOTH), (RIM, top_z - 0.05, STONE_PAINT, SMOOTH), (RIM - 0.05, top_z, STONE_PAINT, SMOOTH),
    ]  # fmt: skip


def stones(m, rng, a, c, rings):
    """Stones of a metre and a half in a row, each with its own paint and a dark joint beside it."""
    count = max(1, round(math.radians(c - a) * 20.0 / 1.45))
    joint = math.degrees(0.012 / 20.0)
    for i in range(count):
        a0, a1 = a + (c - a) * i / count, a + (c - a) * (i + 1) / count
        light = rng.uniform(0.90, 1.05) * rng.uniform(0.985, 1.015, 3)
        b.lathe(m, (0, 0), tinted(rings, light), 2, arc(a0 + joint, a1 - joint))
        b.lathe(m, (0, 0), tinted(rings, 0.45), 1, arc(a1 - joint, a1 + joint))


def end(m, angle, outline, toward):
    """Closes a profile at one of its ends."""
    points = [spot(angle, r, z) for r, z in outline]
    way = spot(angle + 90 * toward, 1, 0)
    b.face(m, points, STONE_PAINT, normal=way)


def ring(m, a, c, rings, wide=1.1):
    b.lathe(m, (0, 0), rings, steps(a, c, wide), arc(a, c))


def cave(m, a, c):
    """A hollow behind a waterfall, dark below the slab and lighter where the water throws light on it."""
    line = [(a, WALL), *((x, SPRING) for x in np.linspace(a, c, steps(a, c) + 1)), (c, WALL)]
    k = len(line)
    p = np.array([spot(x, r, z) for z, _ in CAVE for x, r in line])
    n = np.array([spot(x, 1, 0) for _ in CAVE for x, _ in line])
    faces = [t for j in range(len(CAVE) - 1) for i in range(k - 1) for q in [j * k + i] for t in ((q, q + k, q + 1), (q + 1, q + k, q + k + 1))]
    m.add(p, n, np.zeros((len(p), 2)), faces, np.repeat([color for _, color in CAVE], k, 0), (SMOOTH, 1.0))
    ring(m, a, c, [(SPRING, UNDER, CAVE[-1][1], SMOOTH), (WALL, UNDER, CAVE[-1][1], SMOOTH)])


def arch(m, a, c, pier, low, spring, crown, color, parts=7):
    """One arch between the middles of two piers, and the corbel below the first of them. pier: half its width in degrees,
    low: where its front ends, spring and crown: where the arch begins and how high it reaches."""
    turn = np.linspace(-math.pi / 2, math.pi / 2, parts + 1)
    middle, half = (a + c) / 2, (c - a) / 2 - pier
    line = [(a, low), (a + pier, low)]
    line += [(middle + half * math.sin(t), spring + (crown - spring) * math.cos(t)) for t in turn]
    line += [(c - pier, low), (c, low)]
    for (x0, z0), (x1, z1) in zip(line, line[1:]):
        if x1 - x0 > 1e-6:
            corners = [spot(x0, FRONT, z0), spot(x1, FRONT, z1), spot(x1, FRONT, UNDER), spot(x0, FRONT, UNDER)]
            b.face(m, corners, color, normal=spot((x0 + x1) / 2, 1, 0))
        if x0 >= a + pier - 1e-6 and x1 <= c - pier + 1e-6 and abs(x1 - x0) + abs(z1 - z0) > 1e-6:
            inner = [spot(x0, FRONT, z0), spot(x1, FRONT, z1), spot(x1, WALL, z1), spot(x0, WALL, z0)]
            b.face(m, inner, WALL_PAINT, normal=spot(middle, WALL, min(low, spring) - 0.2) - np.mean(inner, 0))


def corbel(m, angle, pier, low, high, color):
    """Carries a pier: it swings in to the wall in three steps."""
    side = spot(angle + 90, 1, 0) * (math.radians(pier) * FRONT)
    reach = FRONT - WALL
    line = [(reach, 0.0), (reach, 0.10), (reach * 0.90, 0.17), (reach * 0.66, 0.24), (reach * 0.56, 0.42), (reach * 0.48, 0.48), (reach * 0.26, 0.58), (reach * 0.14, 0.86), (0.0, 1.0)]
    line = [spot(angle, WALL + r, low - z * high) for r, z in line]
    for p, q in zip(line, line[1:]):
        b.face(m, [p - side, p + side, q + side, q - side], color, normal=np.cross(q - p, side) * np.sign(np.dot(np.cross(q - p, side), spot(angle, 1, -0.5))))
    for way in (-1, 1):
        root = spot(angle, WALL, low)
        for p, q in zip(line, line[1:]):
            b.face(m, [root + side * way, p + side * way, q + side * way], color, normal=side * way)


def build(rng):
    m = Mesh()
    ring(m, FROM, TO, [(KERB, FLOOR, PAVING, STONE), (INSIDE, FLOOR, PAVING, STONE)])
    # the wall, and arches before it that carry the edge
    last, bay = FROM, 1.12
    for a, c in [*WATER, (TO, TO)]:
        if a > last:
            ring(m, last, a, [(WALL, 17.6, WALL_PAINT, STONE), (WALL, UNDER, WALL_PAINT, STONE)])
            count = round(math.radians(a - last) * FRONT / bay)
            for i in range(count):
                angle, wide = last + (a - last) * i / count, (a - last) / count
                color = tuple(np.array(STONE_PAINT) * rng.uniform(0.90, 1.0))
                arch(m, angle, angle + wide, 0.47, 20.98, 20.98, 21.36, color)
                if i:
                    corbel(m, angle, 0.47, 20.98, 0.62, color)
        if c > a:
            cave(m, a, c)
            wide = (c - a) * FRONT > 400
            arch(m, a, c, 0.9, 20.72, 21.06 if wide else 20.86, 21.40 if wide else 21.38, STONE_PAINT, 16)
        last = c
    for angle, outer in ((WATER[0][0], -1), (WATER[0][1], 0), (WATER[1][1], 1)):
        corbel(m, angle, 0.9, 20.72, 1.5, STONE_PAINT)
        if outer:  # beside the small arches it is a pier of its own
            a, c = sorted((angle, angle + 0.9 * outer))
            b.face(m, [spot(a, FRONT + 0.02, 20.72), spot(c, FRONT + 0.02, 20.72), spot(c, FRONT + 0.02, UNDER), spot(a, FRONT + 0.02, UNDER)], STONE_PAINT, normal=spot(angle, 1, 0))
            side = angle + 0.9 * outer
            b.face(m, [spot(side, FRONT + 0.02, 20.72), spot(side, WALL, 20.72), spot(side, WALL, UNDER), spot(side, FRONT + 0.02, UNDER)], STONE_PAINT, normal=spot(side + 90 * outer, 1, 0))
    ring(m, FROM, TO, [(WALL, UNDER, WALL_PAINT, SMOOTH), (19.90, UNDER, WALL_PAINT, SMOOTH)])
    # the edge, with a bed for roses behind a kerb but where the mounts take off
    flat, kerb = cornice(FLOOR), cornice(22.10)
    kerb += [(KERB + 0.05, 22.10, STONE_PAINT, SMOOTH), (KERB, 22.06, STONE_PAINT, SMOOTH), (KERB, 21.9, STONE_PAINT, SMOOTH)]
    flat += [(KERB, FLOOR, STONE_PAINT, SMOOTH)]
    for a, c in ((FROM, OPEN[0]), (OPEN[1], TO)):
        stones(m, rng, a, c, kerb)
        earth = [(KERB, 21.99, EARTH, SMOOTH), ((KERB + BED) / 2, 22.05, EARTH, SMOOTH), (BED, 21.97, EARTH, SMOOTH)]
        ring(m, a, c, earth, 0.7)
    stones(m, rng, *OPEN, flat)
    profile = [(r, z) for r, z, _, _ in kerb]
    for angle, toward in ((OPEN[0], 1), (OPEN[1], -1)):
        end(m, angle, profile[3:], toward)
        end(m, angle, [(KERB, 21.9), (KERB, 21.99), ((KERB + BED) / 2, 22.05), (BED, 21.97), (BED, 21.9)], toward)
    for angle, toward in ((FROM, -1), (TO, 1)):
        end(m, angle, [*profile[:7], (INSIDE, FLOOR), (INSIDE, UNDER)], toward)
        end(m, angle, [(WALL, 17.6), (WALL, UNDER), (INSIDE, UNDER), (INSIDE, 17.6)], toward)
    return m


def body():
    """The slab, its kerb and the wall without detail."""
    m = Mesh()
    for a, c, outer in ((FROM, OPEN[0], 22.10), (*OPEN, FLOOR), (OPEN[1], TO, 22.10)):
        rings = [(WALL, 17.6), (WALL, UNDER), (RIM, UNDER), (RIM, outer), (KERB, outer), (KERB - 0.1, 22.0 if outer > 22 else FLOOR), (BED, FLOOR), (INSIDE, FLOOR)]
        ring(m, a, c, [(r, z, STONE_PAINT, SMOOTH) for r, z in rings], 2.0)
    p, _, _, f, *_ = m.arrays()
    return p, f


def plants(rng):
    """Small plants in the bed, in the gaps between the roses. Rows as in eyrie_cliff_plants.py."""
    rows, u = [], rng.uniform

    def grow(kind, angle, r, size, high=22.0, sunk=0.03):
        x, y, _ = spot(angle, r, 0)
        row = (MIDDLE[0] + x, high - sunk, MIDDLE[1] - y, size, u(0, 1), u(0.9, 1.1))
        rows.append([kind] + [round(float(v), 3) for v in row])

    for k, (first, step, count) in enumerate(ROSES):
        for i in range(0, count, 2):
            angle = first + step * i
            if not (FROM + 1.0 < angle < OPEN[0] - 1.0 or OPEN[1] + 1.0 < angle < TO - 1.0):
                continue
            tall = ["lupine", "hydrangea", "cosmos", "fern"][(i // 2 + k) % 4]
            if tall == "hydrangea":
                grow(tall, angle, 19.2, u(0.55, 0.68))
            else:
                for _ in range(7):
                    grow(tall, angle + u(-1.5, 1.5), u(18.95, 19.5), u(0.75, 1.05))
            for _ in range(5):
                grow("daisy", angle + u(-2.4, 2.4), u(18.9, 19.6), u(0.7, 1.0))
            for _ in range(6):  # over the kerb
                grow("grass_tuft", angle + u(-3.0, 3.0), u(19.45, 19.66), u(0.8, 1.15))
    return rows


def main():
    rng = np.random.default_rng(SEED)
    m = b.open_sky(build(rng), ground=20.4, reach=6.0)
    rows = plants(rng)
    count = save_glb(OUT, NAME, [m], "PaintedBuilding", body(), dict(plants=rows))
    p = m.arrays()[0]
    print(NAME, count, "triangles,", len(rows), "plants", p.min(0).round(2), p.max(0).round(2))


if __name__ == "__main__":
    main()
