"""Models all painted plants of the landscape and writes them as .glb files.

blender --background --factory-startup --python-exit-code 1 \
    --python tools/blender_mcp/painted_flora/build_plants.py -- [names]

Without names it builds every plant. "<name>_far" is the light version of a
tree or bush that the game shows from some distance on. The same seed gives the
same plant, so a second run changes nothing.
"""

import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))

import plant_parts as parts  # noqa: E402
from plant_mesh import CUT_OUT, Mesh, cell_uv, grid_faces, save_glb, unit  # noqa: E402
from plant_parts import TURN, UP, Clump, even_directions  # noqa: E402

OUT_DIR = Path(__file__).resolve().parents[3] / "assets" / "tracks" / "flora"
GOLDEN = 2.39996
# cells of flora_atlas.png
BROAD, OVAL, FINE, SERRATED, BLOSSOM_A, BLOSSOM_B, MAPLE, FIR = range(8)
WILLOW, FLORETS, ROSE, DAISY, GRASS, PETALS, COSMOS, PLAIN = range(8, 16)


def write(name, *meshes):
    triangles = save_glb(OUT_DIR / f"{name}.glb", name, meshes)
    print(f"{name:24s} {triangles:6d} triangles")


def around(a, r, z=0.0):
    return np.array([math.cos(a) * r, math.sin(a) * r, z])


# --- bushes -----------------------------------------------------------------


def bush(
    number, name, r, h, count, blooms, bloom_r, size, light, cells=(SERRATED,), bloom=parts.rose
):
    parts.seed(number)
    rng = parts.rng
    clumps = [Clump((0, 0, h * 0.52), (r * 0.74, r * 0.74, h * 0.50))]
    for i in range(count):
        a = i * TURN / count + rng.normal(0, 0.22)
        q = r * rng.uniform(0.46, 0.64)
        rr = r * rng.uniform(0.40, 0.54)
        z = h * rng.uniform(0.26, 0.46)
        clumps.append(Clump(around(a, q, z), (rr, rr, min(rr * 0.95, z * 1.12))))
    for _ in range(max(1, count // 2)):
        a = rng.uniform(0, TURN)
        top = around(a, r * 0.30, h * rng.uniform(0.66, 0.78))
        clumps.append(Clump(top, (r * 0.38, r * 0.38, h * 0.27)))
    m = Mesh()
    leaf, density = (size * 1.45, 0.95) if light else (size, 1.15)
    parts.crown(m, clumps, list(cells), leaf, density, 0.80, None, (0.15, 1.0), 0.6, 0)
    # flowers sit on the outside, turned to the light, never in each other; their own
    # chance puts them in the same places on the light version
    rng = np.random.default_rng(number)
    spots = []
    for _ in range(6000):
        if len(spots) >= blooms:
            break
        clump = clumps[rng.integers(len(clumps))]
        u = unit(rng.normal(size=3))
        u[2] = abs(u[2]) * 1.15 - 0.12
        u = unit(u)
        p = clump.c + u * clump.r * 1.10
        if p[2] < h * 0.22 or any(o.holds(p, 1.0) for o in clumps if o is not clump):
            continue
        if any(np.linalg.norm(p - q[0]) < bloom_r * 1.75 for q in spots):
            continue
        look = unit(u / clump.r * clump.r.mean() + UP * 0.38 + rng.normal(0, 0.10, 3))
        spots.append((p, look))
    for i, (p, look) in enumerate(spots):
        one = bloom_r * rng.uniform(0.88, 1.16)
        bloom(m, p + look * bloom_r * 0.10, look, one, rng.random(), 0.6, light)
        if bloom is parts.rose and i % 3 == 0:
            t, _ = parts.basis(look, rng.uniform(0, 6.28))
            at = p + t * bloom_r * 1.55 - look * bloom_r * 0.10
            small = bloom_r * rng.uniform(0.58, 0.76)
            bloom(m, at, unit(look + t * 0.45), small, rng.random(), 0.6, light)
    write(name, parts.bake_sky_light(m, clumps, 0.86, h * 0.35, 1.28, 0.04))


def hydrangea_ball(m, p, _look, r, chance, wind, light):
    clump = Clump(p, (r, r, r * 0.84))
    ball = Mesh()
    parts.dark_core(ball, clump, FLORETS, 0.80, 0 if light else 1, wind, chance, r * 2.2, 0.7)
    for u in even_directions(7 if light else 16):
        if u[2] < -0.45:
            continue
        size = r * (1.25 if light else parts.rng.uniform(0.62, 0.86))
        parts.leaf_dab(
            ball, clump.c + u * clump.r * 0.90, u, size, FLORETS, clump, None, wind, 0.0, chance
        )
    p0, n, uv, f, color, flag, way = ball.arrays()
    color[:, 0] *= np.clip(0.50 + 0.62 * (p0[:, 2] - p[2] + r) / (2 * r), 0, 1)
    m.add(p0, n, uv, f, color, flag, way)


def hanging(number, name, light):
    """Flowers that well over the rim of a basket and hang down from it in strands. The rim lies at z = 0, 0.22 from the
    middle."""
    parts.seed(number)
    rng = parts.rng
    clumps = [Clump((0, 0, 0.08), (0.22, 0.22, 0.16))]
    for i in range(7):
        a = i * TURN / 7 + rng.normal(0, 0.15)
        clumps.append(Clump(around(a, 0.20, rng.uniform(-0.03, 0.04)), (0.115, 0.115, 0.105)))
    m = Mesh()
    parts.crown(m, clumps, [OVAL], 0.20 if light else 0.14, 0.9 if light else 1.1, 0.80, None, (0.10, 0.45), 0.8, 0)
    balls = []
    for i, u in enumerate(even_directions(26)):
        if u[2] > 0.0:
            p = clumps[0].c + u * (0.31, 0.31, 0.185)
            balls.append((p, 0.054 * rng.uniform(0.85, 1.15), 0.4))
    strands = 9 if light else 15
    for i in range(strands):
        a = i * TURN * (3 if light else 4) / strands + rng.normal(0, 0.10)  # neighbours have different lengths
        out = around(a, 1)
        long = (0.24 + 0.42 * ((i * 0.618) % 1)) * rng.uniform(0.9, 1.1)
        reach = rng.uniform(0.09, 0.15)
        count = max(3, round(long / (0.105 if light else 0.068)))
        sway = rng.normal(0, 0.05)
        for k in range(count):
            u = (k + 0.4) / count
            bow = math.sin(min(u * 1.5, 1.0) * math.pi / 2)
            p = out * (0.235 + reach * bow) + around(a + math.pi / 2, sway * u) + UP * (0.05 - long * u**1.15)
            wind = 0.45 + 0.55 * u
            size = (0.118 if light else 0.092) * (1.0 - 0.45 * u)
            at = p - out * 0.02 + rng.normal(0, 0.012, 3)
            parts.leaf_dab(m, at, unit(out + UP * 0.3), size * 1.25, OVAL, clumps[0], None, wind, 0.0)
            balls.append((p + out * 0.012, (0.056 if light else 0.046) * (1.0 - 0.50 * u) * rng.uniform(0.88, 1.12), wind))
    chances = rng.uniform(0.25, 0.75, len(balls))
    for (p, r, wind), chance in zip(balls, chances):
        hydrangea_ball(m, p, None, r, chance, wind, True)
    write(name, parts.bake_sky_light(m, clumps, 0.86, None, 1.25, 0.03))


# --- small plants -----------------------------------------------------------


def leaf_tuft(m, count, spread, height, near, far, tall, wide, arch, lift):
    """Broad leaves at the foot of a flower."""
    rng = parts.rng
    for i in range(count):
        a = i * TURN / count + rng.normal(0, 0.2)
        foot = around(a, spread * rng.uniform(near, far), -0.02)
        length = height * rng.uniform(*tall)
        width = spread * (rng.uniform(*wide) if isinstance(wide, tuple) else wide)
        parts.blade(m, foot, around(a, 1), length, width, GRASS, arch, 2, 0.85, lift=lift)


def flower_group(number, name, cell, count, head, height, spread, cup):
    parts.seed(number)
    rng = parts.rng
    m = Mesh()
    clumps = [Clump((0, 0, height * 0.30), (spread * 0.9, spread * 0.9, height * 0.42))]
    leaf_tuft(m, 9, spread, height, 0.10, 0.62, (0.62, 0.95), (0.75, 1.05), 0.42, 1.35)
    heads = []
    while len(heads) < count:
        a = rng.uniform(0, TURN)
        q = spread * np.sqrt(rng.uniform(0, 1))
        p = around(a, q, height * rng.uniform(0.72, 1.12) * (1 - 0.22 * (q / spread) ** 2))
        crowded = any(np.linalg.norm((p - o)[:2]) < head * 1.35 for o in heads)
        if crowded and rng.random() < 0.96:
            continue
        heads.append(p)
        look = unit(around(a, q / spread * 0.75, 1.0) + rng.normal(0, 0.20, 3))
        chance = rng.random()
        parts.stem(m, (p[0] * 0.45, p[1] * 0.45, 0), p - look * 0.01, 0.0075, (0, 0.9))
        size = head * rng.uniform(0.85, 1.15)
        parts.flower_head(m, p, look, size, cell, cup, rng.uniform(0, 6), chance, 0.9)
    write(name, parts.bake_sky_light(m, clumps, 0.8, height * 0.5, 1.35, 0.03))


def lupine(number, name, count=8, height=0.92, spread=0.36):
    parts.seed(number)
    rng = parts.rng
    m = Mesh()
    clumps = [Clump((0, 0, height * 0.18), (spread * 0.9, spread * 0.9, height * 0.3))]
    leaf_tuft(m, 11, spread, height, 0.1, 0.6, (0.42, 0.62), 0.8, 0.45, 1.3)
    for i in range(count):
        a = i * 2.4
        q = spread * 0.92 * np.sqrt((i + 0.5) / count)
        tall = height * rng.uniform(0.80, 1.12) * (1 - 0.25 * (q / spread) ** 2)
        top, foot = around(a, q * 1.25, tall), around(a, q * 0.5)
        parts.stem(m, foot, top, 0.009, (0, 1.0))
        axis = unit(top - foot)
        chance = rng.random()
        t, b = parts.basis(axis)
        for j in range(8):
            u = j / 7
            c = top + axis * (0.02 - (1 - u) * tall * 0.50)
            r = height * 0.088 * (1.0 - 0.72 * u**1.5)
            for s in range(3):
                g = j * 1.05 + s * TURN / 3
                d = t * math.cos(g) + b * math.sin(g)
                look = unit(d + axis * 0.32)
                turn = rng.uniform(0, 6)
                light = 0.55 + 0.45 * u
                at = c + d * r * 0.62
                wind = 0.5 + 0.5 * u
                parts.flower_head(
                    m, at, look, r * 0.86, FLORETS, 0.30, turn, chance, wind, light, grid=1
                )
    write(name, parts.bake_sky_light(m, clumps, 0.8, height * 0.4, 1.3, 0.03))


def fern(number, name, count=12, length=0.80):
    parts.seed(number)
    rng = parts.rng
    m = Mesh()
    for i in range(count):
        a = i * GOLDEN + rng.normal(0, 0.16)
        k = i / count
        long = length * rng.uniform(0.80, 1.12) * (1 - 0.22 * k)
        arch, lift = 0.60 - 0.22 * k, 1.12 + 0.34 * k
        foot, toward = (0, 0, -0.03), around(a, 1)
        parts.blade(
            m, foot, toward, long, length * 0.36, PLAIN, arch, 5, 0.82, 0.488, 0.40, lift
        )
    write(name, m)


def grass_tuft(number, name, count=9, length=0.46, spread=0.24):
    parts.seed(number)
    rng = parts.rng
    m = Mesh()
    for i in range(count):
        a = i * 2.4 + rng.normal(0, 0.2)
        foot = around(a, spread * np.sqrt((i + 0.3) / count), -0.03)
        long, wide = length * rng.uniform(0.75, 1.15), length * rng.uniform(1.0, 1.4)
        parts.blade(
            m, foot, around(a, 1), long, wide, GRASS, 0.5, 3, 0.92, dark=0.30, lift=1.32
        )
    write(name, m)


# --- trees: where the clumps of leaves sit ----------------------------------


def ring(count, radius, z, r, flat=0.8, a0=0.0):
    rng, out = parts.rng, []
    for i in range(count):
        a = a0 + i * TURN / count + rng.normal(0, 0.12)
        q = radius * rng.uniform(0.88, 1.12)
        s = r * rng.uniform(0.88, 1.14)
        out.append((around(a, q, z + rng.normal(0, 0.12 * r)), (s, s, s * flat)))
    return out


def outer_twigs(count, radius, z0, z1, r):
    """Small clumps outside the big ones, so that the outline is no row of balls."""
    rng, out = parts.rng, []
    for i in range(count):
        a = i * GOLDEN + rng.normal(0, 0.2)
        q = radius * rng.uniform(0.90, 1.10)
        z = z0 + (z1 - z0) * rng.random()
        f = math.sqrt(max(0.05, 1 - ((z - z0) / (1.25 * (z1 - z0) + 0.01)) ** 2))
        s = r * rng.uniform(0.72, 1.25)
        out.append((around(a, q * f, z), (s, s, s * 0.8)))
    return out


def low_twigs(count, r0, r1, z, r):
    """Small clumps below the crown hide the ends of the boughs."""
    rng, out = parts.rng, []
    for i in range(count):
        k = ((i * 5) % count) / count
        at = around(i * GOLDEN + 0.5, r0 + (r1 - r0) * k, z + 0.30 * k + rng.normal(0, 0.10))
        out.append((at, (r * rng.uniform(0.8, 1.25),) * 2 + (r * rng.uniform(0.62, 0.85),)))
    return out


def root_paths(foot, trunk_r, count, r0, reach):
    rng, paths = parts.rng, []
    for i in range(count):
        a = i * TURN / count + rng.normal(0, 0.25)
        length = r0 * reach * rng.uniform(0.8, 1.25)
        out = foot + around(a, length * 0.55, -0.10 * r0)
        end = foot + around(a, length * 1.2, -0.75 * r0)
        paths.append(([foot, out, end], [trunk_r, r0 * 0.40, r0 * 0.15]))
    return paths


def bough_paths(clumps, trunk, radii, chosen, twigs):
    """One bough from the trunk into each chosen clump, with two side twigs."""
    paths, heights = [], [q[2] for q in trunk]
    for i in chosen:
        c, r = clumps[i].c, clumps[i].r
        reach = np.linalg.norm((c - trunk[-1])[:2])
        k = int(np.searchsorted(heights, c[2] - 1.1 * reach * 0.72 - 0.4))
        k = max(1, min(len(trunk) - 1, k))
        end = c + UP * r[2] * 0.35
        d = np.linalg.norm(end - trunk[k])
        points = parts.curve(trunk[k], end, 5, -0.09 * d, 0.06)
        ra = min(radii[k] * 0.60, 0.045 + 0.070 * d)
        paths.append((list(points), [radii[k] * 0.88, ra * 0.94, ra * 0.62, ra * 0.34, ra * 0.10]))
        if not twigs or d <= 1.6 or r.mean() <= 0.7:
            continue
        for side in (-1, 1):
            t, _ = parts.basis(points[3] - points[2])
            start = points[2 + (side > 0)]
            tip = start + (points[3] - points[2]) * 0.9 + t * side * r[0] * 0.62
            tip = tip + UP * r[2] * 0.42
            # a twig ends inside a clump, never in the open air below the crown
            near = min(clumps, key=lambda o: np.linalg.norm((o.c - tip) / o.r))
            if not near.holds(tip, 0.55):
                tip = tip + (near.c + UP * near.r[2] * 0.15 - tip) * 0.75
            if not near.holds(tip, 0.80) or not 0.5 < np.linalg.norm(tip - start) < 3.2:
                continue
            middle = (start + tip) / 2 - UP * 0.06 * d
            thick = ra * (0.58 if side < 0 else 0.34)
            paths.append(([start, middle, tip], [thick, ra * 0.26, ra * 0.07]))
    return paths


def tree(
    number,
    name,
    light,
    clumps,
    cells,
    size,
    trunk,
    density=1.0,
    extra=None,
    cell_chances=None,
    roots=(5, 0.42, 1.5),
    core=0.80,
    under=0.5,
    boughs=range(9),
    blend=0.28,
    twigs=True,
):
    parts.seed(number)
    clumps = [Clump(*c) for c in clumps]
    points, radii = [np.array(q, float) for q in trunk[0]], trunk[1]
    m = Mesh()
    if light:
        # the big clumps only, dabs almost twice as large, a plain trunk
        big = [c for c in clumps if c.r.mean() > 0.50]
        parts.crown(
            m, big, list(cells), size * 1.75, density * 1.05, core * 0.92,
            cell_chances, (0.35, 1.0), under * 0.7, 0, blend, None, 0.5,
        )  # fmt: skip
        if extra:
            extra(m, big, light)
        # without boughs, the trunk itself has to reach into the crown
        points.append(points[-1] + UP * 1.4)
        w = parts.wood([(points, [r * 1.12 for r in (*radii, radii[-1] * 0.6)])], 0, 60)
    else:
        parts.crown(
            m, clumps, list(cells), size, density, core,
            cell_chances, (0.35, 1.0), under, 1, blend, None, 0.5,
        )  # fmt: skip
        if extra:
            extra(m, clumps, light)
        paths = [(points, radii)] + root_paths(points[0], radii[0], *roots)
        w = parts.wood(paths + bough_paths(clumps, points, radii, boughs, twigs))
    m = parts.bake_sky_light(m, clumps, 0.80, None, 1.25)
    write(name, parts.bake_sky_light(w, clumps, 0.8, None, 1.2, 0.05), m)


# --- the nine trees ---------------------------------------------------------


def linden(name, light):
    parts.seed(11)
    clumps = ring(6, 2.35, 4.3, 1.5) + ring(5, 1.75, 6.0, 1.45, a0=0.5)
    clumps += [((0, 0, 7.35), (1.5, 1.5, 1.25)), ((0, 0, 5.2), (2.2, 2.2, 1.7))]
    clumps += outer_twigs(12, 3.55, 3.7, 7.3, 0.58)
    trunk = [(0, 0, 0), (0.05, 0.02, 1.1), (-0.06, 0.08, 2.3), (0.04, 0, 3.5), (0, 0, 4.9)]
    trunk = (trunk, [0.46, 0.36, 0.31, 0.27, 0.18])
    tree(11, name, light, clumps, (BROAD, OVAL), 1.25, trunk)


def sakura(name, light):
    parts.seed(12)
    clumps = ring(7, 2.85, 5.75, 1.18, 0.74) + ring(5, 1.75, 6.95, 1.20, 0.78, 0.3)
    clumps += ring(4, 3.75, 4.75, 0.82, 0.75, 0.8)
    clumps += [((0.2, 0.15, 7.85), (1.30, 1.30, 1.0)), ((0, 0, 6.2), (1.7, 1.7, 1.0))]
    clumps += outer_twigs(16, 3.95, 4.4, 7.7, 0.46) + low_twigs(11, 1.35, 3.05, 4.55, 0.46)
    if light:
        clumps.append(((0, 0, 4.95), (2.5, 2.5, 0.95)))  # where the boughs of the full tree are
    trunk = [(0, 0, 0), (0.12, 0.05, 1.0), (-0.10, 0.14, 2.2), (0.08, 0.05, 3.35)]
    trunk = (trunk, [0.60, 0.45, 0.38, 0.32])
    tree(
        12, name, light, clumps, (BLOSSOM_A, BLOSSOM_B), 1.02, trunk,
        roots=(5, 0.54, 1.7), under=1.0, blend=0.45, twigs=False,
    )  # fmt: skip


def sakura_young(name, light):
    parts.seed(13)
    clumps = ring(5, 1.75, 5.0, 1.05) + ring(4, 1.2, 6.4, 1.0, a0=0.4)
    clumps += [((0, 0.1, 7.5), (0.95, 0.95, 0.95)), ((0, 0, 5.7), (1.3, 1.3, 1.4))]
    clumps += [((2.5, 0.4, 4.2), (0.75, 0.75, 0.58)), ((-2.15, -1.3, 4.4), (0.78, 0.78, 0.62))]
    clumps += outer_twigs(10, 2.5, 4.1, 7.3, 0.40) + low_twigs(8, 0.95, 2.0, 4.15, 0.38)
    trunk = [(0, 0, 0), (-0.08, 0.05, 1.1), (0.12, -0.02, 2.3), (-0.02, 0.05, 3.6)]
    trunk = (trunk, [0.36, 0.27, 0.23, 0.19])
    tree(
        13, name, light, clumps, (BLOSSOM_B, BLOSSOM_A), 0.94, trunk,
        roots=(5, 0.34, 1.5), under=1.0, boughs=range(8), blend=0.45, twigs=False,
    )  # fmt: skip


def birch(name, light):
    parts.seed(14)
    clumps = [((0.1, 0, 9.2), (0.6, 0.6, 0.8))] + ring(3, 0.75, 8.1, 0.8, 1.0)
    clumps += ring(4, 1.10, 6.8, 0.85, 0.95, 0.7) + ring(4, 1.40, 5.4, 0.85, 0.9, 0.2)
    clumps += ring(3, 1.35, 4.1, 0.7, a0=1.2) + outer_twigs(12, 1.95, 3.4, 8.6, 0.42)
    trunk = [(0, 0, 0), (0.05, 0.03, 1.5), (0.18, -0.04, 3.2)]
    trunk += [(0.05, 0.06, 5.2), (0.12, 0, 7.2), (0.1, 0, 8.6)]
    trunk = (trunk, [0.21, 0.165, 0.145, 0.12, 0.085, 0.04])
    tree(
        14, name, light, clumps, (FINE,), 0.95, trunk, 0.8,
        roots=(4, 0.2, 1.5), core=0.55, boughs=range(1, 10),
    )  # fmt: skip


def poplar(name, light):
    parts.seed(15)
    clumps = []
    for i, z in enumerate(np.linspace(2.2, 11.6, 17)):
        w = 1.15 * math.sin(math.pi * min(1, (z - 0.6) / 13.2) ** 0.60) ** 0.75
        at = around(i * GOLDEN, (0.42 if i % 2 else 0.30) * w, z)
        clumps.append((at, (w * 0.72, w * 0.72, 1.25)))
    clumps.append(((0, 0, 12.6), (0.34, 0.34, 1.0)))
    trunk = [(0, 0, 0), (0.02, 0.02, 1.2), (0, 0, 4), (0, 0, 8), (0, 0, 11.5)]
    trunk = (trunk, [0.30, 0.23, 0.19, 0.12, 0.05])
    tree(
        15, name, light, clumps, (FINE, BROAD), 0.92, trunk,
        cell_chances=(0.6, 0.4), roots=(5, 0.27, 1.5), boughs=[2, 3, 5],
    )  # fmt: skip


def willow_strands(m, _clumps, light):
    """Hanging twigs start all over the crown, in three lengths."""
    rng, count, rows = parts.rng, 36 if light else 120, 2 if light else 4
    for i in range(count):
        a = i * GOLDEN
        f = ((i * 7) % count + 0.5) / count
        q = 1.2 + 2.55 * np.sqrt(f)
        d = around(a, 1)
        z = 6.95 - 0.30 * (q - 1.0) ** 1.55 + rng.normal(0, 0.22)
        length = min((1.5 + 2.7 * f) * rng.uniform(0.66, 1.15), z - 0.55)
        width = rng.uniform(0.62, 0.95) * (1.7 if light else 1.0)
        side = np.array([-d[1], d[0], 0])
        x0 = rng.uniform(0, 0.42)
        swing = rng.normal(0, 0.10)
        points, normals, uvs, colors = [], [], [], []
        for j in range(rows + 1):
            u = j / rows
            high = z + 0.10 * math.sin(u * 3.1) - length * u
            p = d * (q + 0.50 * math.sin(u * 1.8)) + UP * high + side * swing * u * length * 0.5
            for x in (0, 1):
                points.append(p + side * (x - 0.5) * width * (1.0 - 0.25 * u))
                out = d * (0.45 + 0.45 * u) + UP * (0.85 * (1 - u) + 0.18)
                normals.append(unit(out + side * (x - 0.5) * 0.9))
                uvs.append((x0 + x * 0.56, 1 - u))
                colors.append((1.0 - 0.22 * u, 0.5 + rng.normal(0, 0.12), 0.25 + 0.75 * u))
        uvs = np.array(uvs)
        uv = cell_uv(WILLOW, uvs[:, 0], uvs[:, 1])
        flag = (CUT_OUT, rng.random())
        m.add(points, normals, uv, grid_faces(1, rows), np.array(colors), flag)


def willow(name, light):
    parts.seed(16)
    clumps = ring(6, 2.2, 5.9, 1.25, 0.72) + ring(4, 1.2, 6.9, 1.25, 0.75, 0.4)
    clumps += [((0, 0, 6.3), (2.0, 2.0, 1.2))] + outer_twigs(8, 3.1, 5.3, 7.4, 0.5)
    trunk = [(0, 0, 0), (0.12, 0.05, 1.1), (-0.05, 0.1, 2.3), (0.08, 0, 3.7), (0, 0, 5.0)]
    trunk = (trunk, [0.56, 0.43, 0.37, 0.31, 0.2])
    tree(
        16, name, light, clumps, (FINE, BROAD), 1.0, trunk, 0.9, willow_strands,
        cell_chances=(0.55, 0.45), roots=(5, 0.5, 1.5),
    )  # fmt: skip


def maple(name, light):
    parts.seed(18)
    clumps = ring(6, 2.35, 3.9, 1.15, 0.46) + ring(4, 1.35, 4.9, 1.1, 0.48, 0.6)
    clumps += [((0.1, 0, 5.75), (1.05, 1.05, 0.52)), ((0, 0, 4.4), (1.4, 1.4, 0.5))]
    clumps += outer_twigs(10, 3.0, 3.4, 5.6, 0.42)
    trunk = [(0, 0, 0), (0.16, 0.05, 0.8), (-0.06, 0.15, 1.6), (0.15, 0.02, 2.5)]
    trunk = (trunk, [0.34, 0.25, 0.21, 0.18])
    tree(
        18, name, light, clumps, (MAPLE,), 1.0, trunk, 0.95,
        roots=(5, 0.3, 1.5), core=0.60, boughs=range(11),
    )  # fmt: skip


def apple_blossoms(m, clumps, light):
    """Few and large ones on the light version, so that it looks as white from afar."""
    rng, larger = parts.rng, 1.7 if light else 1.0
    for clump in clumps:
        for u in even_directions(max(5, int(26 * clump.r.mean() ** 2)) // (3 if light else 1)):
            p = clump.c + unit(u + rng.normal(0, 0.25, 3)) * clump.r * 1.04
            if u[2] < -0.35 or any(o.holds(p, 0.95) for o in clumps if o is not clump):
                continue
            size, cell = rng.uniform(0.26, 0.46) * larger, rng.choice((BLOSSOM_A, BLOSSOM_B))
            parts.leaf_dab(m, p, unit(p - clump.c), size, cell, clump, None, 0.8)


def apple(name, light):
    parts.seed(19)
    clumps = ring(5, 1.35, 2.9, 0.98) + ring(3, 0.8, 3.9, 0.90, a0=0.4)
    clumps += [((0, 0, 4.5), (0.80, 0.80, 0.7)), ((0, 0, 3.3), (1.15, 1.15, 0.95))]
    clumps += outer_twigs(8, 1.95, 2.5, 4.6, 0.36)
    trunk = [(0, 0, 0), (0.10, 0.02, 0.6), (-0.05, 0.08, 1.2), (0.06, 0, 1.9)]
    trunk = (trunk, [0.25, 0.19, 0.165, 0.14])
    tree(
        19, name, light, clumps, (OVAL,), 0.92, trunk, 1.0, apple_blossoms,
        roots=(5, 0.23, 1.5), boughs=range(8),
    )  # fmt: skip


def fir(name, light):
    """A fir has layers of boughs instead of round clumps."""
    parts.seed(17)
    rng = parts.rng
    height, layers = 11.5, 12 if light else 17
    m, clumps = Mesh(), []

    def reach(u):
        return 2.65 * (1 - u) ** 0.90 + 0.26

    def level(u):
        return 1.35 + (height - 1.75) * u**0.95

    for k in range(layers):
        u = k / (layers - 1)
        wide = reach(u) * 0.66
        clumps.append(Clump((0, 0, level(u) - 0.16 * reach(u)), (wide, wide, 0.60)))
    for k in range(layers):
        u = k / (layers - 1)
        r = reach(u)
        count = max(3, round(3 + 3 * (1 - u))) if light else max(5, round(5 + 7 * (1 - u)))
        for i in range(count):
            a = k * 1.17 + i * TURN / count + rng.normal(0, 0.16)
            z = level(min(1, max(0, u + rng.normal(0, 0.020)))) + 0.18
            d = around(a, 1)
            side = np.array([-d[1], d[0], 0])
            long = r * rng.uniform(0.74, 1.16)
            wide = max(0.62, TURN * r / count * 1.18) * rng.uniform(0.85, 1.15)
            droop, twist = rng.uniform(0.34, 0.56), rng.normal(0, 0.16)
            chance = rng.uniform(0.30, 0.70)
            points, normals, uvs, colors = [], [], [], []
            for j in range(4):
                v = j / 3
                sag = -droop * v - 0.10 * v * v + 0.26 * max(0, v - 0.60)
                p = d * long * v + UP * (z + sag * long)
                for x in (0, 0.5, 1):
                    bend = twist * (x - 0.5) - 0.22 * (2 * x - 1) ** 2 * (0.3 + 0.7 * v)
                    points.append(
                        p + side * (x - 0.5) * wide * (0.30 + 0.80 * v) + UP * bend * wide
                    )
                    normals.append(unit(d * 0.70 + UP * 0.72 + side * (x - 0.5) * 0.9))
                    uvs.append((0.10 + 0.80 * x, 1 - (0.02 + 0.93 * v)))
                    colors.append((0.24 + 0.76 * v**1.1, chance, 0.25 + 0.5 * u + 0.25 * v))
            uvs = np.array(uvs)
            uv = cell_uv(FIR, uvs[:, 0], uvs[:, 1])
            flag = (CUT_OUT, rng.random())
            m.add(points, normals, uv, grid_faces(2, 3), np.array(colors), flag)
    # dark heart, so that the sky does not shine through between the boughs
    for k in range(0, layers - (1 if light else 2), 2):
        u = k / (layers - 1)
        wide = reach(u) * 0.42
        heart = Clump((0, 0, level(u) - 0.05), (wide, wide, 1.0))
        parts.dark_core(m, heart, FIR, 1.0, 0, 0.3, 0.4, 1.2, 0.10)
    trunk = [
        ((0, 0, 0), (0, 0, 1.0), (0, 0, 5), (0, 0, height - 0.4)),
        (0.30, 0.22, 0.14, 0.03),
    ]
    roots = [((0, 0, 0), around(a, 0.3, -0.05), around(a, 0.6, -0.3)) for a in (0, 2.1, 4.2)]
    paths = [trunk] + [(r, (0.30, 0.12, 0.05)) for r in roots]
    w = parts.wood(paths, *((0, 60) if light else (1, 2600)))
    p, n, uv, f, color, flag, way = m.arrays()
    seen = parts.sky_light(p + n * 0.05, clumps, 0.95, 0.15)
    color[:, 0] *= np.clip(0.50 + 0.62 * seen, 0, 1)
    baked = Mesh()
    baked.add(p, n, uv, f, color, flag, way)
    write(name, parts.bake_sky_light(w, clumps, 0.9, None, 1.0, 0.1), baked)


TREES = dict(
    tree_linden=linden,
    tree_sakura=sakura,
    tree_sakura_young=sakura_young,
    tree_birch=birch,
    tree_poplar=poplar,
    tree_willow=willow,
    tree_fir=fir,
    tree_apple=apple,
)
LATER = dict(tree_maple=maple)  # for a track with maples; built only when asked for by name
BUSHES = dict(  # seed, radius, height, clumps, flowers, flower radius, leaf size
    rose_low=(21, 0.52, 0.46, 6, 12, 0.082, 0.34),
    rose_bush=(22, 0.66, 0.92, 6, 15, 0.094, 0.38),
    rose_wide=(23, 0.98, 0.78, 8, 21, 0.094, 0.40),
    bush_round=(24, 0.85, 1.02, 7, 0, 0.1, 0.50),
    hydrangea=(25, 0.78, 0.92, 5, 13, 0.135, 0.40),
)
SMALL = dict(
    daisy=lambda n: flower_group(26, n, DAISY, 15, 0.052, 0.40, 0.36, 0.12),
    cosmos=lambda n: flower_group(27, n, COSMOS, 13, 0.054, 0.60, 0.38, -0.30),
    lupine=lambda n: lupine(28, n),
    fern=lambda n: fern(29, n),
    grass_tuft=lambda n: grass_tuft(30, n),
)


def build(name):
    kind, light = name.removesuffix("_far"), name.endswith("_far")
    if kind == "hanging":
        hanging(31, name, light)
        return
    if kind in TREES or kind in LATER:
        (TREES | LATER)[kind](name, light)
    elif kind in BUSHES:
        number, *shape = BUSHES[kind]
        extra = {}
        if kind == "bush_round":
            extra = dict(cells=(BROAD, OVAL))
        elif kind == "hydrangea":
            extra = dict(cells=(OVAL,), bloom=hydrangea_ball)
        bush(number, name, *shape, light, **extra)
    else:
        SMALL[name](name)


if __name__ == "__main__":
    names = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    both = [n + end for n in (*TREES, *BUSHES, "hanging") for end in ("", "_far")]
    for plant in names or [*both, *SMALL]:
        build(plant)
