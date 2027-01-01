"""Builds the stone furniture of the court: the planter for flowers, its bowl alone, and the parts of the balustrades.

  python build_court.py [names]      Blender 5.3 as the Python module bpy, or
  blender --background --factory-startup --python-exit-code 1 --python build_court.py -- [names]

It writes kit_court_<name>.glb to assets/tracks/kit/, painted stone for shaders/painted_building.gdshader, see
building_parts.py. Z is up and every piece stands on its middle at 0, 0, 0. A balustrade runs along y: piers, and between
them spans, which scripts/racing/painted_court.gd stretches to the length it needs and tilts on a slope.
"""

import math
import sys
from pathlib import Path

import bpy  # noqa: F401  outside Blender it brings mathutils
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import building_parts as b
from building_parts import CREAM, SAND, SMOOTH, TRIM, TURN
from plant_mesh import Mesh, save_glb

OUT = Path(__file__).resolve().parents[3] / "assets" / "tracks" / "kit"

EDGE = tuple(np.array(TRIM) * 1.10)  # the painter's light line along an edge
DEEP = tuple(np.array(SAND) * 0.92)  # what lies back
EARTH = (0.070, 0.060, 0.045)


def square(m, rings, chamfer=0.16):
    """A square body of mouldings with cut corners. rings: (half width, height, colour) from below; the colour belongs to
    the part above a ring. chamfer: how much of the half width the corner loses."""

    def rim(h, z):
        c = h * (1 - chamfer * 0.25 / max(h, 0.05) * 0.4)
        q = [(-c, -h), (c, -h), (h, -c), (h, c), (c, h), (-c, h), (-h, c), (-h, -c)]
        return [np.array([x, y, z]) for x, y in q]

    for (h0, z0, color), (h1, z1, _) in zip(rings, rings[1:]):
        low, high = rim(h0, z0), rim(h1, z1)
        for i in range(8):
            j = (i + 1) % 8
            out = np.array([(low[i] + low[j])[0], (low[i] + low[j])[1], 0.0])
            lean = (h0 - h1) * np.linalg.norm(out) / max(abs(z1 - z0), 1e-4)
            normal = out + np.array([0, 0, np.clip(lean, -50, 50)])
            if abs(z1 - z0) < 1e-5:
                normal = np.array([0, 0, 1.0 if h1 < h0 else -1.0])
            tint = np.array(color) * (1.05 if i % 2 else 1.0)
            b.face(m, [low[i], low[j], high[j], high[i]], tint, normal=normal)


def panel(m, way, half, z0, z1, wide, deep=0.022, frame=0.016):
    """A field that lies back in one side of a square body, in a small frame."""
    out = np.array([math.cos(way), math.sin(way), 0.0])
    side = np.array([-out[1], out[0], 0.0])

    def at(x, z, d):
        return out * (half + d) + side * x + np.array([0, 0, z])

    a, c = wide / 2, frame
    outer = [(-a, z0), (a, z0), (a, z1), (-a, z1)]
    inner = [(-a + c, z0 + c), (a - c, z0 + c), (a - c, z1 - c), (-a + c, z1 - c)]
    rim = [0.012, 0.012, 0.012, 0.012]
    for i in range(4):
        j = (i + 1) % 4
        p, q, r, s = outer[i], outer[j], inner[j], inner[i]
        b.face(m, [at(*p, rim[i]), at(*q, rim[j]), at(*r, rim[j]), at(*s, rim[i])], EDGE, normal=out)
        middle = side * (p[0] + q[0]) + np.array([0, 0, p[1] + q[1] - z0 - z1])
        b.face(m, [at(*p, 0), at(*q, 0), at(*q, rim[j]), at(*p, rim[i])], TRIM, normal=middle)
        b.face(m, [at(*s, rim[i]), at(*r, rim[j]), at(*r, 0.002), at(*s, 0.002)], DEEP, normal=-middle)
    b.face(m, [at(*q, 0.002) for q in inner], tuple(np.array(CREAM) * 0.90), normal=out)


def bowl(m, rings, edges, lobes=0):
    """A round body whose radius may swell in lobes. rings: (radius, height, colour, depth of the lobes). Smooth all over:
    its normals follow the whole curve. Two rings at one place make an edge."""
    a = TURN * np.arange(edges + 1) / edges
    start = 0
    cuts = [0] + [i for i in range(1, len(rings)) if rings[i][:2] == rings[i - 1][:2]] + [len(rings)]
    for start, stop in zip(cuts, cuts[1:]):
        part = rings[start:stop]
        if len(part) < 2:
            continue
        p = []
        for r, z, _, deep in part:
            swell = np.abs(np.cos(a * lobes / 2)) ** 0.7 if lobes and deep else np.ones_like(a)
            q = r - deep * (1 - swell)
            p.append(np.stack([q * np.cos(a), q * np.sin(a), np.full_like(a, z)], -1))
        p = np.array(p)
        along = np.gradient(p, axis=1)
        along[:, 0] = along[:, -1] = (p[:, 1] - p[:, -2]) / 2
        up = np.gradient(p, axis=0)
        n = np.cross(along, up)
        n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
        length = np.concatenate([[0], np.cumsum([math.hypot(q[0] - o[0], q[1] - o[1]) for o, q in zip(part, part[1:])])])
        uv = np.stack(np.broadcast_arrays(a[None] * 0.42, part[0][1] + length[:, None]), -1)
        color = np.repeat(np.array([c for _, _, c, _ in part], float)[:, None], edges + 1, 1)
        if lobes:
            for k, (_, _, _, deep) in enumerate(part):
                if deep:
                    color[k] *= (0.80 + 0.24 * np.abs(np.cos(a * lobes / 2)) ** 0.7)[:, None]
        k = edges + 1
        faces = [t for j in range(len(part) - 1) for i in range(edges) for q in [j * k + i] for t in ((q, q + 1, q + k + 1), (q, q + k + 1, q + k))]
        m.add(p.reshape(-1, 3), n.reshape(-1, 3), uv.reshape(-1, 2), faces, color.reshape(-1, 3), (SMOOTH, 1.0))


def moulding(m, profile, cuts):
    """A moulding that runs along y, the same on both sides. profile: (half width, height, colour) from below to the middle;
    the colour belongs to the part above a point."""
    for (x0, z0, color), (x1, z1, _) in zip(profile, profile[1:]):
        for side in (1, -1):
            normal = (side * (z1 - z0), 0.0, x0 - x1)
            for y0, y1 in zip(cuts, cuts[1:]):
                b.face(m, [(side * x0, y0, z0), (side * x0, y1, z0), (side * x1, y1, z1), (side * x1, y0, z1)], color, normal=normal)


def at_y(m, build, y):
    """What build draws on a mesh of its own, moved along the balustrade."""
    part = Mesh()
    build(part)
    p, n, uv, faces, color, flag, _ = part.arrays()
    m.add(p + np.array([0, y, 0]), n, uv + np.array([y, 0]), faces, color, flag)


PLINTH_Z, RAIL_Z = 0.165, 0.930  # the balusters stand between them


def baluster(m):
    T, E, S = TRIM, EDGE, SAND
    square(m, [(0.088, PLINTH_Z - 0.004, T), (0.088, 0.205, E), (0.080, 0.212, T), (0.0, 0.212, T)])
    bowl(m, [
        (0.066, 0.210, S, 0), (0.076, 0.220, E, 0), (0.076, 0.232, T, 0), (0.060, 0.244, S, 0), (0.048, 0.262, S, 0), (0.062, 0.300, S, 0), (0.089, 0.352, T, 0), (0.106, 0.415, T, 0), (0.108, 0.470, E, 0),
        (0.098, 0.540, T, 0), (0.078, 0.620, T, 0), (0.057, 0.705, T, 0), (0.046, 0.775, S, 0), (0.046, 0.800, S, 0), (0.062, 0.812, E, 0), (0.064, 0.826, E, 0), (0.050, 0.838, S, 0), (0.052, 0.852, S, 0), (0.076, 0.884, T, 0),
    ], 14)  # fmt: skip
    square(m, [(0.076, 0.882, T), (0.088, 0.884, T), (0.088, RAIL_Z + 0.004, T)])


def span(number, length):
    """A piece of balustrade between two piers, with that number of balusters. Its ends reach into the piers, its foot into the
    ground."""
    m = Mesh()
    half = length / 2
    step = length / number
    inner = [-half + step * k / 2 for k in range(2 * number + 1)]
    cuts = [-half - 0.06, *inner[1:-1], half + 0.06]
    moulding(m, [
        (0.215, -0.350, SAND), (0.215, 0.085, EDGE), (0.206, 0.096, TRIM), (0.180, 0.104, TRIM), (0.166, 0.140, EDGE), (0.156, PLINTH_Z, TRIM), (0.060, PLINTH_Z, DEEP), (0.0, PLINTH_Z, DEEP),
    ], cuts)  # fmt: skip
    moulding(m, [
        (0.0, RAIL_Z, DEEP), (0.118, RAIL_Z, TRIM), (0.118, 0.948, TRIM), (0.140, 0.962, SAND), (0.158, 0.988, TRIM), (0.192, 1.002, EDGE), (0.200, 1.012, TRIM), (0.200, 1.058, EDGE), (0.188, 1.074, TRIM), (0.150, 1.082, TRIM),
        (0.0, 1.094, TRIM),
    ], cuts)  # fmt: skip
    for k in range(number):
        at_y(m, baluster, -half + step * (k + 0.5))
    return m


def pier():
    """A pier with a field on every side and a flat cap, on which a bowl or a ball may stand at PIER_TOP_M."""
    m = Mesh()
    square(m, [
        (0.285, -0.350, SAND), (0.285, 0.105, EDGE), (0.274, 0.117, TRIM), (0.250, 0.122, TRIM), (0.236, 0.160, EDGE), (0.222, 0.172, TRIM), (0.215, 0.190, CREAM),
        (0.215, 0.965, EDGE), (0.228, 0.974, TRIM), (0.228, 0.990, SAND), (0.246, 1.018, TRIM), (0.278, 1.034, EDGE), (0.290, 1.044, TRIM), (0.290, 1.100, EDGE), (0.276, 1.114, TRIM), (0.215, 1.132, TRIM), (0.205, 1.150, EDGE), (0.0, 1.150, TRIM),
    ])  # fmt: skip
    for i in range(4):
        panel(m, i * TURN / 4, 0.215, 0.255, 0.905, 0.29)
    return m


def ball():
    """A stone ball on a foot, for the piers at the ends."""
    m = Mesh()
    T, E, S = TRIM, EDGE, SAND
    ring = [(0.168 * math.sin(a), 0.262 - 0.168 * math.cos(a), E if 1.5 < a < 1.9 else T, 0) for a in np.linspace(0.42, math.pi - 0.02, 12)]
    bowl(m, [
        (0.185, 0.000, T, 0), (0.185, 0.030, E, 0), (0.172, 0.042, T, 0), (0.172, 0.042, T, 0), (0.120, 0.052, S, 0), (0.074, 0.074, S, 0), (0.066, 0.094, S, 0), (ring[0][0], ring[0][1], S, 0), (ring[0][0], ring[0][1], S, 0), *ring,
    ], 20)  # fmt: skip
    return m


def pedestal(m):
    square(m, [
        (0.420, 0.000, SAND), (0.420, 0.095, EDGE), (0.408, 0.107, TRIM), (0.384, 0.107, TRIM), (0.380, 0.125, EDGE),
        (0.352, 0.165, TRIM), (0.326, 0.180, TRIM), (0.326, 0.195, SAND), (0.310, 0.205, CREAM), (0.310, 0.655, EDGE), (0.326, 0.665, TRIM),
        (0.326, 0.680, TRIM), (0.350, 0.700, TRIM), (0.392, 0.725, EDGE), (0.392, 0.735, TRIM), (0.428, 0.740, TRIM),
        (0.428, 0.795, EDGE), (0.414, 0.808, TRIM), (0.0, 0.808, TRIM),
    ])  # fmt: skip
    for i in range(4):
        panel(m, i * TURN / 4, 0.310, 0.250, 0.610, 0.43)


def basin(m, up=0.0):
    """A bowl with lobes like a melon on a round foot, 0.64 high. Earth fills it up to 0.60."""
    T, E, S = TRIM, EDGE, SAND

    def part(rings, edges, lobes=0):
        bowl(m, [(r, z - 0.806 + up, c, d) for r, z, c, d in rings], edges, lobes)

    part([
        (0.250, 0.806, T, 0), (0.256, 0.824, E, 0), (0.246, 0.842, T, 0), (0.246, 0.842, T, 0), (0.200, 0.856, T, 0), (0.158, 0.884, S, 0), (0.140, 0.915, S, 0), (0.140, 0.915, E, 0),
        (0.166, 0.926, E, 0), (0.172, 0.940, E, 0), (0.160, 0.955, T, 0), (0.160, 0.955, S, 0),
    ], 24)  # fmt: skip
    part([
        (0.160, 0.952, S, 0.000), (0.226, 0.972, S, 0.020), (0.300, 1.014, T, 0.030), (0.360, 1.070, T, 0.036), (0.398, 1.130, T, 0.036), (0.414, 1.185, E, 0.030), (0.404, 1.222, E, 0.012), (0.392, 1.232, T, 0.0),
    ], 64, 16)  # fmt: skip
    part([
        (0.392, 1.232, S, 0), (0.386, 1.244, T, 0), (0.386, 1.244, E, 0), (0.404, 1.250, E, 0), (0.410, 1.262, E, 0), (0.402, 1.274, T, 0), (0.402, 1.274, T, 0),
        (0.392, 1.290, S, 0), (0.402, 1.325, T, 0), (0.440, 1.362, T, 0), (0.492, 1.384, T, 0), (0.492, 1.384, E, 0), (0.510, 1.392, E, 0), (0.514, 1.410, E, 0), (0.506, 1.428, E, 0), (0.480, 1.436, T, 0),
        (0.455, 1.428, S, 0), (0.442, 1.390, S, 0),
    ], 32)  # fmt: skip
    b.lathe(m, (0, 0), [(0.445, 0.592 + up, EARTH, SMOOTH), (0.0, 0.609 + up, EARTH, SMOOTH)], 16)
    return m


def planter():
    """A pedestal with a bowl. Flowers grow from 1.40 up."""
    m = Mesh()
    pedestal(m)
    return basin(m, 0.806)


PIECES = {
    "planter": planter,
    "bowl": lambda: basin(Mesh()),
    "pier": pier,
    "ball": ball,
    "span_6": lambda: span(6, 1.85),
    "span_8": lambda: span(8, 2.45),
}


def main():
    names = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    for name in names or PIECES:
        m = b.open_sky(PIECES[name](), reach=3.0, lift=0.012)
        count = save_glb(OUT / f"kit_court_{name}.glb", f"kit_court_{name}", [m], "PaintedBuilding")
        p = m.arrays()[0]
        print(name, count, "triangles", p.min(0).round(2), p.max(0).round(2))


if __name__ == "__main__":
    main()
