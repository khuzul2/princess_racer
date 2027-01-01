"""Builds the furniture of the court: the planter for flowers, its bowl alone, the parts of the balustrades and the lamp.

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


STEEL = (0.120, 0.120, 0.160)  # the painter's light line on iron
WICKER = (0.300, 0.165, 0.070)
GLOW = (0.950, 0.640, 0.240)  # a pane with a flame behind it


def curl(y, z, r0, r1, a0, a1, count=13):
    """Points of a spiral in the plane of the lamp, from radius r0 at the angle a0 to r1 at a1, in degrees."""
    t = np.linspace(0, 1, count)
    a, r = np.radians(a0 + (a1 - a0) * t), r0 + (r1 - r0) * t
    return [(0.0, y + q * math.cos(w), z + q * math.sin(w)) for q, w in zip(r, a)]


def lantern(m, y, top):
    """A lantern with six panes that hangs at top."""
    c = (0, y)
    I, S = b.IRON, STEEL
    b.tube(m, [(0, y, top + 0.11), (0, y, top - 0.02)], 0.009, I, 5)
    b.lathe(m, c, [(0.062, top - 0.545, I, SMOOTH), (0.028, top - 0.58, I, SMOOTH), (0.0, top - 0.62, I, SMOOTH)][::-1], 8)
    b.lathe(m, c, [(0.0, top - 0.545, I, SMOOTH), (0.108, top - 0.545, S, SMOOTH), (0.116, top - 0.515, I, SMOOTH), (0.100, top - 0.505, I, SMOOTH), (0.100, top - 0.500, GLOW, b.WINDOW), (0.142, top - 0.190, I, SMOOTH)], 6)
    b.lathe(m, c, [(0.150, top - 0.205, I, SMOOTH), (0.188, top - 0.190, S, SMOOTH), (0.190, top - 0.172, I, SMOOTH), (0.120, top - 0.110, I, SMOOTH), (0.074, top - 0.085, S, SMOOTH), (0.074, top - 0.050, I, SMOOTH), (0.040, top - 0.030, I, SMOOTH), (0.020, top, I, SMOOTH), (0.0, top + 0.012, I, SMOOTH)], 12)
    for i in range(6):  # the bars between the panes
        a = i * TURN / 6
        x0, x1 = (np.array([math.cos(a) * r, y + math.sin(a) * r, z]) for r, z in ((0.104, top - 0.510), (0.146, top - 0.190)))
        b.tube(m, [x0, x1], 0.0085, I, 4)


def basket(m, c, rim, hook):
    """A wicker basket on three chains. c: its middle, rim: the height of its rim."""
    dark, light = np.array(WICKER) * 0.72, np.array(WICKER) * 1.25
    rings = [(0.0, rim - 0.235), (0.085, rim - 0.225), (0.150, rim - 0.180), (0.195, rim - 0.115), (0.216, rim - 0.050), (0.222, rim)]
    b.lathe(m, c, [(r, z, dark if i % 2 else np.array(WICKER), SMOOTH) for i, (r, z) in enumerate(rings)], 18)
    b.lathe(m, c, [(0.216, rim - 0.022, light, SMOOTH), (0.240, rim - 0.010, light, SMOOTH), (0.240, rim + 0.014, light, SMOOTH), (0.212, rim + 0.022, light, SMOOTH), (0.205, rim - 0.01, dark, SMOOTH), (0.0, rim - 0.005, dark, SMOOTH)], 18)
    for i in range(3):
        a = i * TURN / 3 + 0.5
        b.tube(m, [(c[0] + math.cos(a) * 0.226, c[1] + math.sin(a) * 0.226, rim), (*c, hook)], 0.0055, b.IRON, 4)


def lamp():
    """A street lamp of cast iron on a foot of stone. Its arms run along y: above two lanterns, below them two baskets for
    flowers."""
    m = Mesh()
    I, S = b.IRON, STEEL
    square(m, [
        (0.300, -0.350, SAND), (0.300, 0.105, EDGE), (0.288, 0.118, TRIM), (0.262, 0.124, TRIM), (0.250, 0.158, EDGE), (0.236, 0.170, TRIM), (0.230, 0.185, CREAM),
        (0.230, 0.300, EDGE), (0.218, 0.313, TRIM), (0.0, 0.313, TRIM),
    ])  # fmt: skip
    bowl(m, [
        (0.178, 0.310, I, 0), (0.180, 0.332, S, 0), (0.168, 0.346, I, 0), (0.140, 0.356, I, 0), (0.140, 0.356, I, 0), (0.128, 0.385, I, 0.010), (0.124, 0.480, I, 0.014), (0.108, 0.640, I, 0.014), (0.086, 0.800, I, 0.011),
        (0.076, 0.890, I, 0.006), (0.078, 0.920, I, 0), (0.078, 0.920, S, 0), (0.104, 0.938, S, 0), (0.108, 0.960, I, 0), (0.100, 0.980, I, 0), (0.066, 0.998, I, 0), (0.060, 1.040, I, 0), (0.060, 1.040, I, 0),
    ], 32, 8)  # fmt: skip
    rings = [(0.060, 1.040)]
    for z, r0, r1, wide in ((1.70, 0.058, 0.056, 0.074), (2.44, 0.054, 0.052, 0.080), (3.12, 0.048, 0.046, 0.078), (3.98, 0.040, 0.030, 0.064)):
        rings += [(r0, z - 0.045), (wide * 0.92, z - 0.026), (wide, z), (wide * 0.92, z + 0.026), (r1, z + 0.045)]
    rings += [(0.030, 4.060), (0.050, 4.105), (0.062, 4.165), (0.050, 4.225), (0.024, 4.262), (0.020, 4.280), (0.034, 4.325), (0.026, 4.400), (0.0, 4.540)]
    bowl(m, [(r, z, S if r > 0.060 else I, 0) for r, z in rings], 14)
    for s in (1, -1):
        def bar(line, radius, bows=3, sides=6):
            b.tube(m, [(x, s * y, z) for x, y, z in line], radius, I, sides, bows)

        bar([(0, 0.030, 3.155), (0, 0.170, 3.190), (0, 0.330, 3.330), (0, 0.430, 3.600), (0, 0.510, 3.900), (0, 0.640, 4.080), (0, 0.790, 4.075), (0, 0.880, 3.970), (0, 0.860, 3.865), (0, 0.785, 3.850), (0, 0.760, 3.905)],
            [0.030, 0.029, 0.028, 0.026, 0.025, 0.024, 0.023, 0.020, 0.016, 0.012, 0.0])  # fmt: skip
        bar(curl(0.205, 3.540, 0.170, 0.035, 250, -150, 15), [0.020] * 13 + [0.014, 0.0], 2)
        bar(curl(0.130, 3.880, 0.095, 0.022, 190, -190, 12), [0.014] * 10 + [0.010, 0.0], 2)
        bar([(0, 0.415, 3.560), (0, 0.345, 3.565)], 0.013, 0)
        bar([(0, 0.030, 2.470), (0, 0.150, 2.480), (0, 0.300, 2.560), (0, 0.420, 2.640), (0, 0.520, 2.620), (0, 0.545, 2.540), (0, 0.490, 2.510), (0, 0.470, 2.550)], [0.022, 0.021, 0.020, 0.019, 0.017, 0.014, 0.010, 0.0])
        bar(curl(0.150, 2.325, 0.120, 0.025, 130, -230, 12), [0.014] * 10 + [0.010, 0.0], 2)
        lantern(m, s * 0.715, 3.980)
        basket(m, (0, s * 0.440), 2.230, 2.630)
    return m


# what scripts/racing/painted_court.gd finds in a model, in Godot's axes, see build_houses.py: what grows in it and what is solid
EXTRAS = {
    "lamp": dict(
        plants=[["hanging", 0.0, 2.235, side * 0.44, 0.92, 0.75 + 0.17 * (side < 0)] for side in (1, -1)],
        solid=[[0.0, 2.1, 0.0, 0.42, 4.6, 0.42, 0.0]],
    )
}
PIECES = {
    "planter": planter,
    "bowl": lambda: basin(Mesh()),
    "pier": pier,
    "ball": ball,
    "span_6": lambda: span(6, 1.85),
    "span_8": lambda: span(8, 2.45),
    "lamp": lamp,
}


def main():
    names = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    for name in names or PIECES:
        m = b.open_sky(PIECES[name](), reach=3.0, lift=0.012)
        count = save_glb(OUT / f"kit_court_{name}.glb", f"kit_court_{name}", [m], "PaintedBuilding", extras=EXTRAS.get(name))
        p = m.arrays()[0]
        print(name, count, "triangles", p.min(0).round(2), p.max(0).round(2))


if __name__ == "__main__":
    main()
