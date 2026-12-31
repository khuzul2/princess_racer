"""Builds the rocks of the painted landscape from blocks of layered stone: a crag of ten pillars that stands beside the
waterfalls, and three single pillars that scripts/racing/cliff_pillars.gd stands on steep slopes.

  python build_rocks.py [name ...]      Blender 5.3 as the Python module bpy, or
  blender --background --factory-startup --python-exit-code 1 --python build_rocks.py -- [name ...]

It writes <name>.glb to assets/tracks/kit/. shaders/painted_stone.gdshader lays the painted cliff on them, with moss where
they are level, and reads:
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
SINGLE = dict(kit_cliff_pillar_a=(3, 7), kit_cliff_pillar_b=(5, 6), kit_cliff_pillar_c=(12, 8))  # seed, corners
SINGLE_RADIUS, SINGLE_FOOT, SINGLE_GROUND = 1.5, -9.0, -6.5  # their top lies at 0


def corners(rng, count, radius):
    """A polygon with unequal sides."""
    a = (np.arange(count) + rng.uniform(-0.28, 0.28, count)) * TURN / count + rng.uniform(0, TURN)
    r = radius * rng.uniform(0.88, 1.08, count)
    return np.stack([np.cos(a) * r, np.sin(a) * r], -1)


def block(m, rng, low, high, z0, z1, tilt, plain):
    """One convex block between two polygons, with worn edges and a top that is not quite level. plain: it lies in the
    ground and needs no detail."""
    bm = bmesh.new()
    lean = rng.uniform(-tilt, tilt, 2)
    for ring, z in ((low, z0), (high, z1)):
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
    light = rng.uniform(0.92, 1.06) * rng.uniform(0.985, 1.015, 3) * (1 + 0.16 * worn[:, None])
    m.add(p, unit(n), np.zeros((len(p), 2)), faces, light, (0.0, 1.0))


def pillar(m, rng, shape, x, y, foot, ground, top):
    """Blocks on top of each other, from the top down. Each stands a little farther out than the one above."""
    place, share, z = np.array([x, y]), 0.94, top

    def ring():
        return place + shape * share * rng.uniform(0.97, 1.03, (len(shape), 1))

    while z > foot:
        low = z - rng.uniform(1.6, 3.2)
        if low < max(ground, foot + 2.0):
            low = foot
        high = ring()
        share *= rng.uniform(1.00, 1.05)
        block(m, rng, ring(), high, low, z + 0.04, 0.16 if z == top else 0.06, z < ground)
        z = low
        share *= rng.uniform(0.97, 1.05)
        place = place + rng.uniform(-0.1, 0.1, 2)


def main():
    asked = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    for name in asked or [CRAG, *SINGLE]:
        m = Mesh()
        if name == CRAG:
            rng = np.random.default_rng(CRAG_SEED)
            for x, y, radius, top in CRAG_PILLARS:
                pillar(m, rng, corners(rng, int(rng.integers(5, 8)), radius), x, y, CRAG_FOOT, CRAG_GROUND, top)
        else:
            seed, count = SINGLE[name]
            rng = np.random.default_rng(seed)
            pillar(m, rng, corners(rng, count, SINGLE_RADIUS), 0.0, 0.0, SINGLE_FOOT, SINGLE_GROUND, 0.0)
        m = open_sky(m, ground=CRAG_GROUND - 3.0 if name == CRAG else SINGLE_GROUND)
        count = save_glb(OUT_DIR / f"{name}.glb", name, [m], "PaintedRock")
        p = m.arrays()[0]
        print(name, count, "triangles", p.min(0).round(2), p.max(0).round(2))


if __name__ == "__main__":
    main()
