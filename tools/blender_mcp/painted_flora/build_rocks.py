"""Builds the crag beside the water mill's waterfall from ten pillars, each a stack of blocks of layered stone, and three groups
of boulders for the brook.

  python build_rocks.py [name ...]      Blender 5.3 as the Python module bpy, or
  blender --background --factory-startup --python-exit-code 1 --python build_rocks.py [-- name ...]

It writes kit_cliff_rock_buttress.glb and kit_river_boulders_1.glb to _3.glb to assets/tracks/kit/. shaders/painted_stone.gdshader lays
the painted cliff on them, with moss where they are level, and reads:
  COLOR  r g b how light this part of the stone is, lighter on worn edges
  UV2.y  open sky, 0 in the darkest corner to 1
Z is up. The front of the crag looks along -Y, which is +Z in Godot, and its back leans on a hill.
"""

import math
import sys
from pathlib import Path

import bpy  # noqa: F401  outside Blender it brings bmesh
import bmesh
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from building_parts import open_sky
from plant_mesh import Mesh, save_glb, unit

OUT_DIR = Path(__file__).resolve().parents[3] / "assets" / "tracks" / "kit"
TURN = 2 * math.pi
BIG = 0.9  # square metres; larger faces are the clear sides of a block, smaller ones its worn edges

CRAG = "kit_cliff_rock_buttress"
CRAG_SEED = 7
CRAG_PILLARS = [  # across, back, radius, top; together 14.8 x 15.8 m and 19.4 m high
    (0.6, 4.3, 3.5, 19.4), (-4.1, 3.6, 3.0, 16.4), (4.7, 3.4, 2.7, 14.6), (-1.6, 0.4, 3.0, 13.2), (3.0, -0.6, 2.7, 10.4),
    (-5.0, -1.0, 2.2, 8.8), (0.3, -4.0, 2.6, 6.8), (5.4, -3.4, 1.9, 5.2), (-3.5, -4.9, 2.1, 3.9), (2.9, -6.1, 1.6, 2.2),
]  # fmt: skip
CRAG_FOOT, CRAG_GROUND = -9.7, -1.0  # it goes on below the ground, because hills are not level

BOULDERS = "kit_river_boulders"  # each group about 3 x 3 m and 1.5 m high, half of it in the ground or in the water
BOULDER_GROUPS = {  # middle: across, back, up; half width, half depth, half height
    f"{BOULDERS}_1": [  # a high one that leans on a second, and pebbles
        ((0.15, 0.20, 0.42), (0.92, 0.78, 1.10)), ((-0.82, -0.42, 0.10), (0.62, 0.56, 0.58)), ((0.98, -0.62, 0.00), (0.42, 0.46, 0.36)),
        ((0.12, -1.16, -0.05), (0.30, 0.24, 0.24)), ((-1.28, 0.52, -0.04), (0.26, 0.30, 0.22)),
    ],
    f"{BOULDERS}_2": [  # broad slabs, one on the other
        ((0.00, 0.10, 0.02), (1.38, 1.02, 0.56)), ((-0.34, 0.34, 0.66), (0.78, 0.62, 0.34)), ((1.02, -0.92, -0.04), (0.50, 0.40, 0.32)),
        ((-1.02, -0.98, -0.06), (0.36, 0.42, 0.26)),
    ],
    f"{BOULDERS}_3": [  # round ones side by side
        ((-0.62, 0.30, 0.24), (0.74, 0.70, 0.78)), ((0.66, 0.44, 0.12), (0.66, 0.60, 0.56)), ((0.22, -0.62, 0.02), (0.58, 0.50, 0.44)),
        ((-0.86, -0.86, -0.06), (0.34, 0.32, 0.26)), ((1.22, -0.46, -0.06), (0.30, 0.34, 0.24)), ((0.10, 1.18, -0.02), (0.36, 0.30, 0.28)),
    ],
}  # fmt: skip


def corners(rng, count, radius):
    """A polygon with unequal sides."""
    a = (np.arange(count) + rng.uniform(-0.28, 0.28, count)) * TURN / count + rng.uniform(0, TURN)
    r = radius * rng.uniform(0.88, 1.08, count)
    return np.stack([np.cos(a) * r, np.sin(a) * r], -1)


def block(m, rng, low, high, z0, z1, lean_low, lean_high, plain):
    """One convex block between two polygons that are not quite level, with worn edges. plain: it lies in the ground and
    needs no detail."""
    bm = bmesh.new()
    for ring, z, lean in ((low, z0, lean_low), (high, z1, lean_high)):
        for x, y in ring:
            bm.verts.new((x, y, z + (x - ring[:, 0].mean()) * lean[0] + (y - ring[:, 1].mean()) * lean[1]))
    bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(9), verts=bm.verts, edges=bm.edges)
    wide = min(0.055 * np.ptp(low, axis=0).min() + 0.04, 0.18 * (z1 - z0))
    lower = [e for e in bm.edges if plain or max(v.co.z for v in e.verts) < z0 + 0.35 * (z1 - z0)]
    upper = [e for e in bm.edges if e not in set(lower)]
    for edges, rows in ((lower, 1), (upper, 2)):  # two rows leave a light line in the middle of the edge
        edges = [e for e in edges if e.is_valid]
        if edges:
            bmesh.ops.bevel(bm, geom=edges, offset=wide, segments=rows, profile=0.5, affect="EDGES", clamp_overlap=True)
    if not plain:  # so that the shade in corners can be painted on the large sides
        long = [e for e in bm.edges if e.calc_length() > 2.4]
        bmesh.ops.subdivide_edges(bm, edges=long, cuts=1, use_grid_fill=True)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.normal_update()
    bm.verts.index_update()
    p = np.array([v.co for v in bm.verts])
    n, worn = np.zeros_like(p), np.ones(len(p))
    faces = []
    for f in bm.faces:
        ids = [v.index for v in f.verts]
        faces.append(ids)
        area = f.calc_area()
        n[ids] += np.array(f.normal) * area * area  # large sides stay flat, only their edges are round
        if area > BIG * 0.35:
            worn[ids] = 0.0
    bm.free()
    # painted_stone.gdshader multiplies this by 1.25, so that worn edges can be lighter than the picture of the stone
    light = rng.uniform(0.92, 1.06) * rng.uniform(0.985, 1.015, 3) * (1 + 0.16 * worn[:, None]) / 1.25
    m.add(p, unit(n), np.zeros((len(p), 2)), faces, light, (0.0, 1.0))


def boulder(m, rng, middle, half):
    """A stone that the water has worn: few large faces that lean in all directions, and round edges between them."""
    count = 20
    i = np.arange(count) + 0.5
    z = 1 - 2 * i / count
    a = i * TURN * 0.6180339887 + rng.uniform(0, TURN)
    ball = np.stack([np.cos(a) * np.sqrt(1 - z * z), np.sin(a) * np.sqrt(1 - z * z), z], -1) + rng.uniform(-0.20, 0.20, (count, 3))
    ball = ball / np.linalg.norm(ball, axis=1, keepdims=True) ** 0.85
    bm = bmesh.new()
    for q in np.asarray(middle) + ball * half * 1.06:
        bm.verts.new(q)
    hull = bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.delete(bm, geom=[v for v in hull["geom_interior"] if isinstance(v, bmesh.types.BMVert)], context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(16), verts=bm.verts, edges=bm.edges)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.17 * min(half), segments=3, profile=0.5, affect="EDGES", clamp_overlap=True)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.normal_update()
    bm.verts.index_update()
    p = np.array([v.co for v in bm.verts])
    n, worn = np.zeros_like(p), np.ones(len(p))
    faces, large = [], 0.10 * min(half) * max(half)
    for f in bm.faces:
        ids = [v.index for v in f.verts]
        faces.append(ids)
        area = f.calc_area()
        n[ids] += np.array(f.normal) * area * area
        if area > large:
            worn[ids] = 0.0
    bm.free()
    light = rng.uniform(0.90, 1.08) * rng.uniform(0.985, 1.015, 3) * (1 + 0.14 * worn[:, None]) / 1.25
    m.add(p, unit(n), np.zeros((len(p), 2)), faces, light, (0.0, 1.0))


def pillar(m, rng, shape, x, y, foot, ground, top):
    """Blocks on top of each other, from the top down. Each stands a little farther out than the one above and leans as
    that one does where they meet, so that no gap opens between them."""
    place, share, z = np.array([x, y]), 0.94, top
    lean = rng.uniform(-0.16, 0.16, 2)

    def ring():
        return place + shape * share * rng.uniform(0.97, 1.03, (len(shape), 1))

    while z > foot:
        low = z - rng.uniform(1.6, 3.2)
        if low < max(ground, foot + 2.0):
            low = foot
        high = ring()
        share *= rng.uniform(1.00, 1.05)
        lean_low = rng.uniform(-0.06, 0.06, 2)
        block(m, rng, ring(), high, low, z + (0.04 if z == top else 0.12), lean_low, lean, z < ground)
        z, lean = low, lean_low
        share *= rng.uniform(0.97, 1.05)
        place = place + rng.uniform(-0.1, 0.1, 2)


def crag(m, rng):
    for x, y, radius, top in CRAG_PILLARS:
        pillar(m, rng, corners(rng, int(rng.integers(5, 8)), radius), x, y, CRAG_FOOT, CRAG_GROUND, top)


def main():
    asked = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    for name in asked or [CRAG, *BOULDER_GROUPS]:
        m = Mesh()
        if name == CRAG:
            crag(m, np.random.default_rng(CRAG_SEED))
            m = open_sky(m, ground=CRAG_GROUND - 3.0)
        else:
            rng = np.random.default_rng(list(BOULDER_GROUPS).index(name) + 31)
            for middle, half in BOULDER_GROUPS[name]:
                boulder(m, rng, middle, half)
            m = open_sky(m, ground=-0.35, reach=3.0)
        count = save_glb(OUT_DIR / f"{name}.glb", name, [m], "PaintedRock")
        p = m.arrays()[0]
        print(name, count, "triangles", p.min(0).round(2), p.max(0).round(2))


if __name__ == "__main__":
    main()
