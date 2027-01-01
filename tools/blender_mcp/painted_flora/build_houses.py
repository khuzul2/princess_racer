"""Builds the half-timbered houses of the hamlet: cottages with a roof of straw and taller houses with a roof of clay tiles.

  python build_houses.py [name ...]      Blender 5.3 as the Python module bpy, or
  blender --background --factory-startup --python-exit-code 1 --python build_houses.py -- [name ...]

It writes kit_house_<name>.glb to assets/tracks/kit/, painted for shaders/painted_building.gdshader, see house_parts.py. The
front with the door looks along -Y, which is +Z in Godot. scripts/racing/painted_court.gd sets the houses up; it finds in
their extras
  plants  [kind, x, y, z, size, petal]       what grows in the boxes at the windows and at the walls, in Godot's axes
  solid   [x, y, z, wide, high, deep, lean]  boxes that stop a rider; lean: turned around the x axis, in degrees
"""

import math
import sys
from pathlib import Path

import bpy  # noqa: F401  outside Blender it brings mathutils
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import building_parts as b
import house_parts as h
from building_parts import SMOOTH
from house_parts import CLAY, FIELD, LIME, OAK, OCHRE, UP, Hand
from plant_mesh import Mesh, save_glb

OUT = Path(__file__).resolve().parents[3] / "assets" / "tracks" / "kit"
LOW = -0.9  # walls go on below the ground, which is not level
FRONT, BACK, LEFT, RIGHT = (np.array(v, float) for v in ((0, -1, 0), (0, 1, 0), (-1, 0, 0), (1, 0, 0)))


class House:
    def __init__(self, seed):
        self.m, self.hand = Mesh(), Hand(seed)
        self.plants, self.solid = [], []

    def grow(self, places, kinds, size=0.5):
        """Flowers at places; the kinds take turns. kinds: (name, petal colour 0..1)."""
        for i, p in enumerate(places):
            kind, petal = kinds[i % len(kinds)]
            k = size * self.hand.rng.uniform(0.86, 1.18)
            self.plants.append([kind, *(round(float(v), 3) for v in (p[0], p[2], -p[1])), round(k, 3), round(petal + float(self.hand.off(0.03)), 3)])

    def block(self, middle, size, lean=0.0):
        x, y, z = middle
        self.solid.append([round(float(v), 3) for v in (x, z, -y, size[0], size[2], size[1], lean)])

    def save(self, name, **more):
        light = b.open_sky(self.m, 40, 5.0, 0.0, 0.02)
        path = OUT / f"kit_house_{name}.glb"
        count = save_glb(path, f"kit_house_{name}", [light], "PaintedBuilding", extras=dict(plants=self.plants, solid=self.solid, **more))
        print(f"{path.name}: {count} triangles, {path.stat().st_size // 1024} KB, {len(self.plants)} plants", flush=True)


def framed(house, a, c, out, z0, z1, posts, rails=(), braces=(), deep=0.07, wide=0.17, corner=True):
    """Posts, rails and braces of one storey on a wall from a to c. posts and braces count metres from a; rails: (height, from,
    to); braces: (from, height, to, height)."""
    m, hand = house.m, house.hand
    a, c = np.array([a[0], a[1], 0.0]), np.array([c[0], c[1], 0.0])
    way = b.unit(c - a)
    length = np.linalg.norm(c - a)

    def at(x, z):
        return a + way * x + UP * z

    for x0, y0, x1, y1 in braces:
        h.beam(m, hand, at(x0, y0), at(x1, y1), wide * 0.80, deep * 0.82, out, OAK, bend=0.022)
    for z, x0, x1 in rails:
        h.beam(m, hand, at(x0, z), at(x1, z), wide * 0.86, deep * 0.90, out)
    for x in posts:
        h.beam(m, hand, at(x, z0), at(x, z1), wide * 0.92, deep, out)
    if corner:
        for x in (wide * 0.52, length - wide * 0.52):
            h.beam(m, hand, at(x, z0), at(x, z1), wide * 1.16, deep * 1.15, out)
    return at


def lantern(m, hand, hook, out, size=1.0):
    """A small iron lantern on a curled bracket at a wall."""
    hook, out = np.asarray(hook, float), b.unit(out)
    s = size
    reach = 0.34 * s
    line = [hook + out * 0.02 - UP * 0.16 * s, hook + out * reach * 0.45 - UP * 0.02 * s, hook + out * reach, hook + out * reach * 1.12 - UP * 0.03 * s]
    for p, q in zip(line, line[1:]):
        h.post(m, hand, p, q, 0.024 * s, b.IRON)
    c = hook + out * reach - UP * 0.10 * s
    b.lathe(m, c, [(0.075 * s, c[2] - 0.24 * s, b.IRON, SMOOTH), (0.085 * s, c[2] - 0.22 * s, b.IRON, SMOOTH), (0.055 * s, c[2] - 0.215 * s, (0.95, 0.62, 0.22), b.WINDOW), (0.085 * s, c[2] - 0.04 * s, b.IRON, SMOOTH), (0.10 * s, c[2] - 0.02 * s, b.IRON, SMOOTH), (0.03 * s, c[2] + 0.06 * s, b.IRON, SMOOTH), (0.0, c[2] + 0.10 * s, b.IRON, SMOOTH)], 6)  # fmt: skip


def bench(m, hand, middle, out, width=1.3):
    side = b.unit(np.cross(UP, out))
    c = np.array([middle[0], middle[1], 0.0]) + out * 0.34
    for s in (-1, 1):
        h.post(m, hand, c + side * s * width * 0.38 + UP * LOW * 0.3, c + side * s * width * 0.38 + UP * 0.43, 0.14)
    for d in (-0.11, 0.08):
        p = c + out * d
        h.beam(m, hand, p - side * width / 2 + UP * 0.43, p + side * width / 2 + UP * 0.43, 0.17, 0.055, UP, np.array(OAK) * 1.35, behind=0.0)


def barrel(m, hand, middle, z=0.0, size=0.30, tall=0.82):
    wood = np.array(OAK) * 1.5
    rings = [(size * 0.82, z - 0.3, wood * 0.8, h.TIMBER), (size * 0.82, z + 0.02, wood, h.TIMBER), (size * 0.95, z + tall * 0.25, wood * 1.08, h.TIMBER), (size, z + tall * 0.5, wood * 1.1, h.TIMBER), (size * 0.95, z + tall * 0.75, wood, h.TIMBER), (size * 0.82, z + tall, wood, SMOOTH), (size * 0.76, z + tall, wood * 0.4, SMOOTH), (size * 0.76, z + tall - 0.05, wood * 0.55, h.TIMBER), (0.0, z + tall - 0.05, wood * 0.55, h.TIMBER)]  # fmt: skip
    b.lathe(m, middle, rings, 14)
    for t in (0.14, 0.33, 0.68, 0.88):
        r = size * (1.0 - 0.72 * (t - 0.5) ** 2) + 0.012
        b.lathe(m, middle, [(r - 0.02, z + tall * t - 0.026, b.IRON, SMOOTH), (r, z + tall * t - 0.022, b.IRON, SMOOTH), (r, z + tall * t + 0.022, b.IRON, SMOOTH), (r - 0.02, z + tall * t + 0.026, b.IRON, SMOOTH)], 14)


def stack(house, middle, size, z0, z1, pots=2):
    """A chimney of field stones with a cap and clay pots."""
    m, hand = house.m, house.hand
    x, y = middle
    w, d = size[0] / 2, size[1] / 2
    ring = [(x - w, y - d), (x + w, y - d), (x + w, y + d), (x - w, y + d)]
    for i, out in enumerate((FRONT, RIGHT, BACK, LEFT)):
        h.stones(m, hand, ring[i], ring[(i + 1) % 4], z0, z1, out, FIELD, 0.24, 0.38, 0.055)
    b.box(m, middle, (size[0] + 0.22, size[1] + 0.22), z1, z1 + 0.13, np.array(FIELD) * 1.15, SMOOTH, 0, "lrfbtu", 9)
    b.box(m, middle, (size[0] + 0.06, size[1] + 0.06), z1 + 0.13, z1 + 0.22, np.array(FIELD) * 0.95, SMOOTH, 0, "lrfbt", 9)
    for i in range(pots):
        c = (x + (i - (pots - 1) / 2) * size[0] * 0.5, y)
        t = z1 + 0.20
        b.lathe(m, c, [(0.13, t, CLAY, SMOOTH), (0.105, t + 0.30, CLAY, SMOOTH), (0.14, t + 0.33, np.array(CLAY) * 1.3, SMOOTH), (0.14, t + 0.40, np.array(CLAY) * 1.2, SMOOTH), (0.09, t + 0.40, (0.02, 0.015, 0.012), SMOOTH), (0.0, t + 0.34, (0.01, 0.01, 0.01), SMOOTH)], 9)  # fmt: skip


def straw_cottage(name, seed, shutter, door, petals, turn=1, plaster=LIME):
    """One storey under a high roof of straw that rises in a bow over the door. turn: -1 mirrors the plan."""
    house = House(seed)
    m, hand = house.m, house.hand
    X, Y, E, R = 3.7, 2.55, 2.62, 6.15  # half length, half depth, where the roof meets the walls, the ridge
    over, side_over = 0.42, 0.40
    tan = (R - E) / Y
    bow_x, bow_w, bow_h = -0.35 * turn, 1.95, 1.50
    plinth = 0.48

    def bow(x):
        q = abs(x - bow_x) / bow_w
        return 0.5 * (1 + math.cos(math.pi * q)) if q < 1 else 0.0

    # walls
    ring = [((-X, -Y), (X, -Y), FRONT), ((X, -Y), (X, Y), RIGHT), ((X, Y), (-X, Y), BACK), ((-X, Y), (-X, -Y), LEFT)]
    for a, c, out in ring:
        a3, c3 = np.array([*a, 0.0]), np.array([*c, 0.0])
        h.stones(m, hand, a, c, LOW, plinth, out, FIELD, 0.30, 0.52, 0.085)
        h.plaster(m, a3 + UP * plinth, c3 - a3, UP * (E - 0.08 - plinth), out, plaster)
    steps = 12
    for i in range(steps):  # the front wall goes up below the bow of the roof
        x0, x1 = bow_x + bow_w * (2 * i / steps - 1), bow_x + bow_w * (2 * (i + 1) / steps - 1)
        k = (1 - over / (Y + over)) ** 1.3 * bow_h
        q = [(x0, -Y, E - 0.10), (x1, -Y, E - 0.10), (x1, -Y, E - 0.14 + k * bow(x1)), (x0, -Y, E - 0.14 + k * bow(x0))]
        b.face(m, q, plaster, h.PLASTER, [(p[0], p[2]) for p in q], FRONT)
    for s, out in ((-1, LEFT), (1, RIGHT)):
        h.gable_plaster(m, (s * X, -Y, E - 0.1), (s * X, Y, E - 0.1), (s * X, 0, R - 0.1), out, plaster)

    # timber of the long sides
    L = 2 * X
    door_x = X + bow_x
    top = E - 0.12
    at = framed(house, (-X, -Y), (X, -Y), FRONT, plinth, top, [door_x - 1.16, door_x + 1.16, *([1.1] if turn > 0 else [L - 1.1])],
                [(1.02, 0.1, door_x - 1.1), (1.02, door_x + 1.1, L - 0.1)], [(0.25, top, 0.98, 1.05), (L - 0.25, top, L - 0.98, 1.05)])  # fmt: skip
    framed(house, (X, Y), (-X, Y), BACK, plinth, top, [1.15, 3.1, 4.35, 6.25], [(1.02, 0.1, L - 0.1)], [(0.25, top, 1.06, 1.05), (L - 0.25, top, L - 1.06, 1.05), (3.2, 0.5, 4.25, 1.0)])
    for y, out in ((-Y, FRONT), (Y, BACK)):
        h.beam(m, hand, (-X - 0.06, y, plinth + 0.04), (X + 0.06, y, plinth + 0.04), 0.20, 0.10, out)
    # the bay with the door: posts up to the bow, a rail and a window above the door
    for s in (-1, 1):
        x = bow_x + s * 0.86
        h.beam(m, hand, (x, -Y, plinth), (x, -Y, E + 0.62), 0.17, 0.085, FRONT)
    h.beam(m, hand, (bow_x - 1.0, -Y, 2.50), (bow_x + 1.0, -Y, 2.50), 0.18, 0.10, FRONT)
    h.casement(m, hand, (bow_x, -Y, 2.78), FRONT, 0.78, 0.66, 2, None, False)

    # gables
    for s, out in ((-1, LEFT), (1, RIGHT)):
        chimney = s == turn
        a, c = ((s * X, s * -Y), (s * X, s * Y))
        D = 2 * Y
        if not chimney:
            framed(house, a, c, out, plinth, E - 0.12, [1.52, D - 1.52], [(1.02, 0.1, D - 0.1)], [(0.22, E - 0.2, 1.36, 1.1), (D - 0.22, E - 0.2, D - 1.36, 1.1)])
            house.grow(h.casement(m, hand, (s * X, 0, 1.18), out, 1.02, 0.98, 2, shutter), petals, 0.44)
        else:
            framed(house, a, c, out, plinth, E - 0.12, [0.95, D - 0.95], [(1.50, 0.1, D - 0.1)], [(0.2, 1.4, 0.9, 0.6), (D - 0.2, 1.4, D - 0.9, 0.6)])
        h.beam(m, hand, (s * X, -Y, plinth + 0.04), (s * X, Y, plinth + 0.04), 0.20, 0.10, out)
        h.beam(m, hand, (s * X, -Y - 0.05, E - 0.24), (s * X, Y + 0.05, E - 0.24), 0.25, 0.13, out)  # the tie
        half = lambda z: (R - z) / tan  # noqa: E731
        for z in (4.25,):
            h.beam(m, hand, (s * X, -half(z) + 0.05, z), (s * X, half(z) - 0.05, z), 0.18, 0.09, out)
        for y in (-0.62, 0.62):
            h.beam(m, hand, (s * X, y, E + 0.1), (s * X, y, 4.20), 0.16, 0.08, out)
        h.beam(m, hand, (s * X, 0, 4.3), (s * X, 0, R - 0.35), 0.16, 0.08, out)
        for q in (-1, 1):
            h.beam(m, hand, (s * X, q * (Y - 0.35), E + 0.1), (s * X, q * 0.72, 3.95), 0.14, 0.065, out, bend=0.03)
            h.beam(m, hand, (s * X, q * 0.95, 4.3), (s * X, q * 0.10, 5.10), 0.13, 0.06, out, bend=0.02)
        if not chimney:
            h.casement(m, hand, (s * X, 0, 3.05), out, 0.72, 0.80, 2, None, False)

    # door, lantern, steps, windows
    h.door(m, hand, (bow_x, -Y - 0.02, 0.30), FRONT, 1.02, 2.02, door)
    h.step_stone(m, hand, (bow_x, -Y - 0.42), (1.50, 0.86), LOW, 0.14)
    h.step_stone(m, hand, (bow_x, -Y - 0.22), (1.26, 0.50), LOW, 0.29)
    lantern(m, hand, (bow_x + 1.02 * turn, -Y - 0.09, 2.05), FRONT, 1.1)
    for x in (bow_x - 2.05, bow_x + 2.22):
        x = float(np.clip(x, -X + 1.05, X - 1.05))
        house.grow(h.casement(m, hand, (x, -Y, 1.16), FRONT, 0.92, 0.94, 2, shutter), petals, 0.44)
    for x in (2.05, -2.05 + 0.45):
        house.grow(h.casement(m, hand, (x * turn, Y, 1.16), BACK, 0.98, 0.94, 2, shutter), petals, 0.44)
    bench(m, hand, (-0.05 * turn, Y), BACK, 1.30)
    barrel(m, hand, ((-X - 0.42) * turn, Y - 0.55))

    # roof
    def lift(x, t):
        return bow_h * bow(x - X - side_over) * (1 - t) ** 1.3 - 0.11 * math.sin(math.pi * np.clip(x / (2 * X + 2 * side_over), 0, 1))

    def flat(x, t):
        return -0.11 * math.sin(math.pi * np.clip(x / (2 * X + 2 * side_over), 0, 1))

    lx, ey, ez = X + side_over, Y + over, E - over * tan
    h.straw_roof(m, hand, [(-lx, -ey, ez), (lx, -ey, ez), (lx, 0, R), (-lx, 0, R)], lift)
    h.straw_roof(m, hand, [(lx, ey, ez), (-lx, ey, ez), (-lx, 0, R), (lx, 0, R)], flat)
    for s in (-1, 1):
        for q in (-1, 1):
            h.straw_verge(m, hand, (s * lx, q * ey, ez), (s * lx, 0, R), (s, 0, 0), (0, -q * tan * 0.8, -1))
            foot, ridge = np.array([s * lx, q * ey, ez]), np.array([s * lx, 0, R])
            n = b.unit(np.array([0, q * (R - E), Y]))
            low = n * -0.30
            b.face(m, [foot + low, ridge + low + UP * -0.1, ridge + low + UP * -0.1 - np.array([s * side_over, 0, 0]), foot + low - np.array([s * side_over, 0, 0])], np.array(h.THATCH) * 0.30, h.STRAW, [(0, 0), (0, 4), (0.5, 4), (0.5, 0)], -n)
    h.straw_ridge(m, hand, (-lx - 0.04, 0, R), (lx + 0.04, 0, R), 0.50, 0.50 * tan)

    # the chimney stands before one gable and narrows in two steps
    s = turn
    out = RIGHT if s > 0 else LEFT
    for half, z0, z1, deep in ((0.86, LOW, 2.15, 0.62), (0.44, 2.75, 6.75, 0.56)):
        x0, x1 = s * X, s * (X + deep)
        h.stones(m, hand, (x1, -half), (x1, half), z0, z1, out, FIELD, 0.27, 0.44, 0.075)
        for q in (-1, 1):
            h.stones(m, hand, (x0, q * half), (x1, q * half), z0, z1, (0, q, 0), FIELD, 0.27, 0.40, 0.075, past=(0, 1))
    for q in (-1, 1):  # its shoulders
        a = [(s * X, q * 0.86, 2.15), (s * (X + 0.62), q * 0.86, 2.15), (s * (X + 0.56), q * 0.44, 2.75), (s * X, q * 0.44, 2.75)]
        b.face(m, a, np.array(FIELD) * 1.1, SMOOTH, normal=(0, q, 0.7))
    b.face(m, [(s * (X + 0.62), -0.86, 2.15), (s * (X + 0.62), 0.86, 2.15), (s * (X + 0.56), 0.44, 2.75), (s * (X + 0.56), -0.44, 2.75)], np.array(FIELD) * 0.95, SMOOTH, normal=(s, 0, 0.2))
    b.face(m, [(s * X, -0.44, 6.75), (s * X, 0.44, 6.75), (s * X, 0.44, 4.0), (s * X, -0.44, 4.0)], np.array(FIELD) * 0.9, b.STONE, normal=(-s, 0, 0))
    c = (s * (X + 0.28), 0.0)
    b.box(m, c, (0.80, 1.10), 6.75, 6.88, np.array(FIELD) * 1.15, SMOOTH, 0, "lrfbtu", 9)
    for y in (-0.22, 0.22):
        b.lathe(m, (c[0], y), [(0.13, 6.86, CLAY, SMOOTH), (0.105, 7.16, CLAY, SMOOTH), (0.14, 7.19, np.array(CLAY) * 1.3, SMOOTH), (0.14, 7.26, np.array(CLAY) * 1.2, SMOOTH), (0.09, 7.26, (0.02, 0.015, 0.012), SMOOTH), (0.0, 7.20, (0.01, 0.01, 0.01), SMOOTH)], 9)  # fmt: skip

    # what grows at the walls
    for x, y, kind, petal, size in (
        (-2.9, -Y - 0.45, "hydrangea", 0.3, 0.62), (2.9, -Y - 0.45, "rose_low", 0.15, 0.95), (1.6, -Y - 0.40, "lupine", 0.4, 0.9), (-3.0, Y + 0.45, "rose_low", 0.7, 0.95),
        (2.9, Y + 0.45, "hydrangea", 0.7, 0.60), (-1.3, Y + 0.38, "fern", 0.5, 0.9), (1.25, Y + 0.38, "fern", 0.5, 0.8),
    ):  # fmt: skip
        house.grow([(x * turn, y, -0.05)], [(kind, petal)], size)
    lean = math.degrees(math.atan(tan))
    house.block((0, 0, E / 2), (2 * X + 0.1, 2 * Y + 0.1, E))
    long = math.hypot(ey, R - ez)
    for q in (-1, 1):
        house.block((0, q * ey / 2, (ez + R) / 2 - 0.12), (2 * lx, long, 0.34), -q * lean)
    house.block((0, 0, (E + R) / 2 - 0.5), (2 * X, 1.6, R - E - 0.6))
    house.block((s * (X + 0.30), 0, 3.4), (0.66, 1.3, 6.9))
    house.save(name)


def tiled_house(name, seed, shutter, door, petals, turn=1, plaster=LIME, clay=CLAY):
    """Two storeys, the upper one wider, under a steep roof of clay tiles with a dormer."""
    house = House(seed)
    m, hand = house.m, house.hand
    X, Y, plinth, F = 3.0, 2.45, 0.62, 2.72  # ground floor: half length, half depth, its stones and its height
    jut = 0.32
    U, V, E = X + jut * 0.8, Y + jut, 4.92  # the upper floor and where the roof begins
    tan = 1.18
    R = E + V * tan
    over = 0.34
    G = F + 0.26  # the floor between them

    low = [((-X, -Y), (X, -Y), FRONT), ((X, -Y), (X, Y), RIGHT), ((X, Y), (-X, Y), BACK), ((-X, Y), (-X, -Y), LEFT)]
    for a, c, out in low:
        a3, c3 = np.array([*a, 0.0]), np.array([*c, 0.0])
        h.stones(m, hand, a, c, LOW, plinth, out, FIELD, 0.31, 0.55, 0.09)
        h.plaster(m, a3 + UP * plinth, c3 - a3, UP * (F - plinth), out, np.array(plaster) * 0.94)
    # large stones at the corners of the ground floor
    for sx in (-1, 1):
        for sy in (-1, 1):
            z = plinth
            k = 0
            while z < F - 0.15:
                tall = min(0.30, F - z)
                long, short = (0.46, 0.28) if k % 2 else (0.28, 0.46)
                x0, y0 = sx * X, sy * Y
                h.stones(m, hand, (x0 - sx * long, y0), (x0, y0), z, z + tall, (0, sy, 0), np.array(FIELD) * 1.1, 0.4, 0.9, 0.07, past=(0, 1))
                h.stones(m, hand, (x0, y0 - sy * short), (x0, y0), z, z + tall, (sx, 0, 0), np.array(FIELD) * 1.1, 0.4, 0.9, 0.07, past=(0, 1))
                z += tall
                k += 1

    # the floor: ends of the joists, a carved beam over them
    for s, out in ((-1, FRONT), (1, BACK)):
        count = 11
        for i in range(count):
            x = -X + 0.12 + (2 * X - 0.24) * i / (count - 1)
            h.post(m, hand, (x, s * (Y - 0.15), F + 0.08), (x, s * (V + 0.05), F + 0.08), 0.17)
        b.sheet(m, (-U, s * Y, F + 0.17), (2 * U, 0, 0), (0, s * jut, 0), np.array(OAK) * 0.5, SMOOTH, 1.2, (0, 0, -1))
        h.beam(m, hand, (-U - 0.05, s * V, G + 0.02), (U + 0.05, s * V, G + 0.02), 0.27, 0.11, out)
    for s, out in ((-1, LEFT), (1, RIGHT)):
        b.sheet(m, (s * X, -V, F + 0.17), (0, 2 * V, 0), (s * jut * 0.8, 0, 0), np.array(OAK) * 0.5, SMOOTH, 1.2, (0, 0, -1))
        for i in range(7):
            y = -Y + 0.2 + (2 * Y - 0.4) * i / 6
            h.post(m, hand, (s * (X - 0.15), y, F + 0.08), (s * (U + 0.05), y, F + 0.08), 0.16)
        h.beam(m, hand, (s * U, -V - 0.05, G + 0.02), (s * U, V + 0.05, G + 0.02), 0.27, 0.11, out)
    for sx in (-1, 1):  # carved braces carry the corners
        for sy in (-1, 1):
            h.post(m, hand, (sx * (X + 0.02), sy * (Y - 0.18), F - 0.62), (sx * (U - 0.02), sy * (Y - 0.18), F + 0.02), 0.14)
            h.post(m, hand, (sx * (X - 0.18), sy * (Y + 0.02), F - 0.62), (sx * (X - 0.18), sy * (V - 0.02), F + 0.02), 0.14)

    # upper floor
    high = [((-U, -V), (U, -V), FRONT), ((U, -V), (U, V), RIGHT), ((U, V), (-U, V), BACK), ((-U, V), (-U, -V), LEFT)]
    for a, c, out in high:
        a3, c3 = np.array([*a, 0.0]), np.array([*c, 0.0])
        h.plaster(m, a3 + UP * (G - 0.1), c3 - a3, UP * (E - G + 0.1), out, plaster)
    sill, L, D = G + 0.86, 2 * U, 2 * V
    first, second = L * 0.27, L * 0.73
    for (a, c, out), wins in ((high[0], (first, second)), (high[2], (first, second))):
        posts, rails, braces = [], [(sill - 0.10, 0.1, L - 0.1), (E - 0.12, 0.0, L)], []
        for w in wins:
            posts += [w - 0.62, w + 0.62]
            for x0, x1 in ((w - 0.55, w + 0.55), (w + 0.55, w - 0.55)):
                braces.append((x0, G + 0.14, x1, sill - 0.16))
        posts.append(L / 2)
        braces += [(0.24, E - 0.2, first - 0.72, sill), (L - 0.24, E - 0.2, second + 0.72, sill), (L / 2 - 0.1, G + 0.2, first + 0.72, E - 0.25), (L / 2 + 0.1, G + 0.2, second - 0.72, E - 0.25)]
        framed(house, a, c, out, G + 0.12, E, posts, rails, braces, wide=0.155)
        a3, way = np.array([*a, 0.0]), b.unit(np.array([c[0] - a[0], c[1] - a[1], 0.0]))
        for w in wins:
            house.grow(h.casement(m, hand, a3 + way * w + UP * sill, out, 0.98, 0.90, 2, shutter), petals, 0.44)
    for a, c, out in (high[1], high[3]):
        posts, rails = [D / 2 - 0.62, D / 2 + 0.62], [(sill - 0.10, 0.1, D - 0.1)]
        braces = [(0.24, E - 0.2, D / 2 - 0.72, G + 0.2), (D - 0.24, E - 0.2, D / 2 + 0.72, G + 0.2), (D / 2 - 0.5, G + 0.14, D / 2 + 0.5, sill - 0.16), (D / 2 + 0.5, G + 0.14, D / 2 - 0.5, sill - 0.16)]
        framed(house, a, c, out, G + 0.12, E, posts, rails, braces, wide=0.155)
        house.grow(h.casement(m, hand, (a[0], 0, sill), out, 0.98, 0.90, 2, shutter), petals, 0.44)

    # gables
    for s, out in ((-1, LEFT), (1, RIGHT)):
        h.gable_plaster(m, (s * U, -V, E), (s * U, V, E), (s * U, 0, R), out, plaster)
        half = lambda z: (R - z) / tan  # noqa: E731
        h.beam(m, hand, (s * U, -V - 0.1, E + 0.05), (s * U, V + 0.1, E + 0.05), 0.24, 0.12, out)
        z = E + 1.55
        h.beam(m, hand, (s * U, -half(z), z), (s * U, half(z), z), 0.17, 0.085, out)
        for q in (-1, 1):
            h.beam(m, hand, (s * U, q * 0.52, E + 0.15), (s * U, q * 0.52, z - 0.05), 0.15, 0.08, out)
            h.beam(m, hand, (s * U, q * (V - 0.45), E + 0.15), (s * U, q * 0.62, z - 0.25), 0.14, 0.065, out, bend=0.03)
            h.beam(m, hand, (s * U, q * (half(z) - 0.15), z + 0.08), (s * U, q * 0.06, z + 1.05), 0.13, 0.06, out, bend=0.02)
        h.beam(m, hand, (s * U, 0, z + 0.05), (s * U, 0, R - 0.25), 0.15, 0.08, out)
        h.casement(m, hand, (s * U, 0, E + 0.42), out, 0.66, 0.78, 2, None, False)

    # roof with its dormers at the front and at the back
    lx, ey, ez = U + over, V + over, E - over * tan
    slope = math.hypot(ey, R - ez)
    dw, dz0, dz1 = 0.78, E + 0.55, E + 1.62  # half width of a dormer, its sill and where its own roof begins
    d_front = V - (dz0 - E) / tan  # where its front stands
    d_back = V - (dz1 + dw * 1.1 + 0.1 - E) / tan

    def hole(x, y):
        z = ez + y * (R - ez) / slope
        return abs(x - lx) < dw - 0.05 and dz0 < z < dz1 + 0.35

    for q in (-1, 1):
        h.tile_roof(m, hand, [(-q * -lx, q * ey, ez), (q * -lx, q * ey, ez), (q * -lx, 0, R), (-q * -lx, 0, R)], clay, 0.31, 0.30, hole=hole)
        foot, up = np.array([0, q * ey, ez]), b.unit(np.array([0, -q * ey, R - ez]))
        n = b.unit(np.array([0, q * (R - ez), ey]))
        b.face(m, [foot + [-lx, 0, 0] - n * 0.05, foot + [lx, 0, 0] - n * 0.05, foot + [lx, 0, 0] + up * slope - n * 0.05, foot + [-lx, 0, 0] + up * slope - n * 0.05], np.array(OAK) * 0.55, h.TIMBER, normal=-n)
        h.beam(m, hand, foot + [-lx, 0, -0.10], foot + [lx, 0, -0.10], 0.15, 0.05, (0, q, 0), np.array(OAK) * 1.1)
        for s in (-1, 1):
            p = foot + [s * lx, 0, -0.07]
            h.beam(m, hand, p, p + up * (slope + 0.02), 0.24, 0.06, (s, 0, 0), np.array(OAK) * 1.15, bend=0.006)
        for i in range(9):  # ends of the rafters below the eave
            x = -U + 2 * U * i / 8
            h.post(m, hand, (x, q * (V - 0.05), E - 0.17), (x, q * (ey - 0.03), ez - 0.06), 0.11)
        # the dormer
        out = np.array([0, q, 0.0])
        y = q * d_front
        h.plaster(m, (-dw, y, dz0 - 0.25), (2 * dw, 0, 0), (0, 0, dz1 - dz0 + 0.25), out, plaster)
        h.gable_plaster(m, (-dw, y, dz1), (dw, y, dz1), (0, y, dz1 + dw * 1.1), out, plaster, 3)
        for s in (-1, 1):
            b.sheet(m, (s * dw, y, dz0 - 0.3), (0, -q * (d_front - d_back + 0.3), 0), (0, 0, dz1 - dz0 + 0.3), np.array(clay) * 0.8, b.SLATE, 1.0, (s, 0, 0))
            h.beam(m, hand, (s * (dw - 0.07), y, dz0 - 0.2), (s * (dw - 0.07), y, dz1 + 0.05), 0.15, 0.075, out)
            e0, e1 = np.array([s * (dw + 0.24), y + q * 0.28, dz1 - 0.26]), np.array([s * (dw + 0.24), q * (d_back - 0.10), dz1 - 0.26])
            r0, r1 = np.array([0, y + q * 0.28, dz1 + dw * 1.1]), np.array([0, q * (d_back - 0.55), dz1 + dw * 1.1])
            h.tile_roof(m, hand, [e0, e1, r1, r0], clay, 0.27, 0.26)
            h.beam(m, hand, e0 + [0, 0, -0.05], r0 + [0, 0, -0.05], 0.17, 0.05, out, np.array(OAK) * 1.15, bend=0.004)
        h.beam(m, hand, (-dw - 0.05, y, dz1), (dw + 0.05, y, dz1), 0.15, 0.085, out)
        h.tile_ridge(m, hand, (0, y + q * 0.30, dz1 + dw * 1.1 + 0.01), (0, q * (d_back - 0.5), dz1 + dw * 1.1 + 0.01), 0.8, clay, 0.11, 0.34)
        h.casement(m, hand, (0, y, dz0 + 0.10), out, 0.84, 0.80, 2, None, False, frame=0.08)
    h.tile_ridge(m, hand, (-lx - 0.03, 0, R + 0.01), (lx + 0.03, 0, R + 0.01), math.atan(tan), clay)
    stack(house, (1.95 * turn, 0.62), (0.86, 0.66), E + 1.0, R + 0.75)

    # ground floor: door, windows, lantern, a bench
    dx = 1.15 * turn
    h.door(m, hand, (dx, -Y - 0.02, 0.30), FRONT, 1.08, 2.10, door)
    h.step_stone(m, hand, (dx, -Y - 0.44), (1.56, 0.90), LOW, 0.14)
    h.step_stone(m, hand, (dx, -Y - 0.23), (1.32, 0.52), LOW, 0.29)
    lantern(m, hand, (dx - 0.98 * turn, -Y - 0.03, 2.22), FRONT, 1.15)
    house.grow(h.casement(m, hand, (-1.25 * turn, -Y, 1.14), FRONT, 1.30, 1.00, 3, shutter), petals, 0.46)
    house.grow(h.casement(m, hand, (-1.15 * turn, Y, 1.14), BACK, 1.30, 1.00, 3, shutter), petals, 0.46)
    h.door(m, hand, (1.35 * turn, Y + 0.02, 0.12), BACK, 0.94, 1.92, door, arch=False)
    h.step_stone(m, hand, (1.35 * turn, Y + 0.30), (1.30, 0.62), LOW, 0.11)
    for s, out in ((-1, LEFT), (1, RIGHT)):
        h.casement(m, hand, (s * X, 0.35 * s, 1.28), out, 0.70, 0.84, 2, shutter, False)
    bench(m, hand, (-1.15 * turn, Y), BACK, 1.25)
    barrel(m, hand, (-2.62 * turn, Y + 0.42))
    barrel(m, hand, (-2.05 * turn, Y + 0.38), 0.0, 0.24, 0.62)
    for x, y, kind, petal, size in (
        (-2.7, -Y - 0.45, "hydrangea", 0.25, 0.66), (2.75, -Y - 0.42, "rose_low", 0.65, 0.95), (0.05, -Y - 0.38, "lupine", 0.6, 0.9), (2.65, Y + 0.45, "hydrangea", 0.75, 0.66),
        (0.45, Y + 0.38, "fern", 0.5, 0.9), (-1.9, -Y - 0.50, "fern", 0.5, 0.85),
    ):  # fmt: skip
        house.grow([(x * turn, y, -0.05)], [(kind, petal)], size)
    house.block((0, 0, F / 2), (2 * X + 0.1, 2 * Y + 0.1, F))
    house.block((0, 0, (F + E) / 2 + 0.05), (2 * U + 0.1, 2 * V + 0.1, E - F))
    lean = math.degrees(math.atan2(R - ez, ey))
    for q in (-1, 1):
        house.block((0, q * ey / 2, (ez + R) / 2 - 0.08), (2 * lx, slope, 0.24), -q * lean)
    house.block((0, 0, (E + R) / 2 - 0.4), (2 * U, 1.8, R - E - 0.8))
    house.save(name)


GREEN, BLUE, WINE, MOSS = (0.085, 0.165, 0.110), (0.090, 0.190, 0.260), (0.300, 0.055, 0.045), (0.200, 0.235, 0.090)
RED_FLOWERS = [("rose_low", 0.12), ("rose_low", 0.16), ("rose_low", 0.62)]
PINK_FLOWERS = [("rose_low", 0.70), ("rose_low", 0.86), ("hydrangea", 0.75)]
BLUE_FLOWERS = [("hydrangea", 0.20), ("rose_low", 0.62), ("hydrangea", 0.42)]
HOUSES = {
    "straw_1": lambda n: straw_cottage(n, 11, GREEN, WINE, RED_FLOWERS, 1),
    "straw_2": lambda n: straw_cottage(n, 12, BLUE, BLUE, PINK_FLOWERS, -1, (0.790, 0.690, 0.560)),
    "tile_1": lambda n: tiled_house(n, 21, BLUE, GREEN, RED_FLOWERS, 1, OCHRE),
    "tile_2": lambda n: tiled_house(n, 22, WINE, WINE, BLUE_FLOWERS, -1, LIME, (0.420, 0.140, 0.085)),
}

if __name__ == "__main__":
    names = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    for name in names or HOUSES:
        HOUSES[name](name)
