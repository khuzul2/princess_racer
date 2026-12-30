"""Hair designs of the ground mounts, after the approved Gate A sheets 6 (horse), 7 (unicorn) and 8 (kirin).

Each function places the locks of one mount with the tools of `ground_hair.py` and returns its spring
chains and its hair meshes by name. Side-view points are (y, z): +Y is forward, +Z is up; `side` is -1 for the left.
"""
import math

import numpy as np

from ground_hair import HairMesh, along, chain_weight, curve, smoothstep, unit


def neck_axis(surf, depth):
    """Outward direction from a line `depth` metres below the crest of the neck."""
    ys = np.linspace(surf.bone["Chest"][1] - 0.40, surf.bone["Head"][1] + 0.05, 24)
    zs = [surf.top(y) for y in ys]
    good = [(y, z) for y, z in zip(ys, zs) if z is not None]
    gy, gz = np.array([g[0] for g in good]), np.array([g[1] for g in good]) - depth

    def fn(p):
        return unit((p[0], 0.0, p[2] - float(np.interp(p[1], gy, gz))))

    return fn


def neck_path(surf, side, y0, y1, z1, *, lift=0.03, near=0.012, far=0.03, cross=0.012, bulge=0.0, hook=0.0, sweep=1.15,
              steps=(0.12, 0.28, 0.46, 0.64, 0.80, 0.92, 1.0), flick=0.0):
    """Centre line of a lock that rises from the crest at y0, turns over it and falls to (y1, z1).

    bulge  how far the middle of the lock swings back (positive) or forward     hook   how far the tip curls forward
    near, far, flick  distance from the neck near the crest, at the tip, and extra lift of the tip
    """
    zc = surf.top(y0)
    pts = [(-side * cross, y0 + 0.012, surf.top(y0 + 0.012, -side * (cross + 0.012)) - 0.022), (side * 0.10 * cross, y0 + 0.002, zc + lift)]
    zt = zc + lift
    rows, xs = [], []
    for f in steps:
        tip = max(0.0, (f - 0.66) / 0.34) ** 1.7
        y = y0 + (y1 - y0) * f ** sweep - bulge * math.sin(math.pi * f) + hook * tip
        z = zt + (z1 - zt) * (f + 0.05 * math.sin(math.pi * f)) + 0.35 * abs(hook) * tip
        rows.append((f, y, z))
        xs.append(surf.side(y, z, side))
    xs = np.array(xs)
    for i in range(1, len(xs)):  # the curtain hangs; it does not follow hollows under the jaw or the shoulder
        xs[i] = max(xs[i], xs[i - 1] * 0.985)
    for (f, y, z), x in zip(rows, xs):
        pts.append((side * (x + near + (far - near) * f + flick * max(0.0, f - 0.66) / 0.34), y, z))
    return pts


def crest_cap(surf, mesh, y_from, y_to, normal, weight, *, reach, lift=0.010, count=10, columns=7):
    """Closed dark cap that hides the skin between the locks. `reach(y)` is its length down each side."""
    rows = []
    for y in np.linspace(y_from, y_to, count):
        zc = surf.top(y)
        r = reach(y)
        row = []
        for k in range(columns):
            a = 2.0 * k / (columns - 1) - 1.0  # -1 left hem, 0 crest, 1 right hem
            side = -1.0 if a < 0 else 1.0
            z = zc - r * abs(a) ** 1.25
            x = 0.0 if abs(a) < 1e-6 else surf.side(y, z - 0.002, side)
            p = np.array([side * x, y, z])
            hem = abs(a) > 0.99
            n = normal(p)
            row.append(p + n * (-0.012 if hem else lift))
        rows.append(row)
    mesh.shell(rows, normal, weight)


OVER_CREST = (0.0, 0.05, 0.105, 0.165, 0.235, 0.33, 0.46, 0.60, 0.74, 0.88, 1.0)  # rings close together where a lock turns over the crest
UNDER = (0.0, 0.16, 0.34, 0.50, 0.64, 0.77, 0.89, 1.0)  # the upper half is hidden, the curled tip is not


def neck_static(surf, up=0.10):
    b = surf.bone
    return along([(b["Chest"] + (0, -0.06, up), "Chest"), (b["Neck_01"] + (0, 0, up), "Neck_01"),
                  (b["Neck_02"] + (0, 0.02, up), "Neck_02"), (b["Neck_03"] + (0, 0.01, up + 0.02), "Neck_03"),
                  (b["Head"] + (0, 0.02, up + 0.03), "Head")])


def side_chains(surf, spots, tags=((-1, "L"), (1, "R"))):
    """Three short spring chains per side of the neck. spots: (key, parent bone, crest y, tip y, drop)."""
    chains = []
    for side, tag in tags:
        for key, parent, y0, y1, dz in spots:
            path = neck_path(surf, side, y0, y1, surf.top(y0) - dz, lift=0.02, near=0.02, far=0.035, cross=0.0)
            chains.append((f"ManeDynSide{key}_{tag}", parent, [tuple(p) for p in curve(path[1:], (0.10, 0.48, 0.90))]))
    return chains


def horse(surf):
    """Royal Courser: swept forelock, two-tier cavalier mane, high plume tail. No fetlock hair, no chest ruff."""
    b = surf.bone
    mane = HairMesh()
    out = neck_axis(surf, 0.17)
    static = neck_static(surf)
    chains = side_chains(surf, (("A", "Neck_03", 1.24, 1.10, 0.40), ("B", "Neck_02", 1.05, 0.90, 0.38), ("C", "Neck_01", 0.85, 0.72, 0.30)))
    chains.append(("ManeDynCrown", "Head", [(0, 1.385, 1.975), (0, 1.462, 1.915), (0, 1.510, 1.835)]))

    def hang(side, y, **kw):
        key = "A" if y > 1.145 else ("B" if y > 0.945 else "C")
        return chain_weight(static, f"ManeDynSide{key}_{'L' if side < 0 else 'R'}", 2, **kw)

    crest_cap(surf, mane, 0.775, 1.325, out, lambda t, p: static(p),
              reach=lambda y: float(np.interp(y, [0.77, 0.85, 1.05, 1.20, 1.335], [0.05, 0.12, 0.20, 0.20, 0.10])))

    # Under tier: long locks that make the curled lower edge of the curtain
    under = {  # crest y, tip y, tip z, half width, bulge, hook
        -1: [(1.300, 1.235, 1.590, 0.044, 0.030, 0.050), (1.240, 1.120, 1.490, 0.050, 0.020, 0.045), (1.170, 1.045, 1.415, 0.054, 0.035, 0.055),
             (1.095, 0.935, 1.400, 0.055, -0.020, -0.045), (1.020, 0.880, 1.405, 0.054, 0.034, 0.050), (0.945, 0.795, 1.440, 0.050, -0.018, -0.040),
             (0.870, 0.752, 1.465, 0.047, 0.026, 0.040), (0.795, 0.700, 1.505, 0.040, 0.010, -0.020)],
        1: [(1.285, 1.205, 1.640, 0.044, 0.028, 0.045), (1.210, 1.085, 1.560, 0.050, -0.018, -0.040), (1.125, 1.005, 1.500, 0.053, 0.034, 0.050),
            (1.035, 0.885, 1.480, 0.053, -0.018, -0.040), (0.945, 0.815, 1.485, 0.049, 0.030, 0.045), (0.860, 0.735, 1.500, 0.043, -0.012, -0.030),
            (0.785, 0.700, 1.530, 0.036, 0.012, 0.024)],
    }
    for side, rows in under.items():
        for i, (y0, y1, z1, w, bulge, hook) in enumerate(rows):
            path = neck_path(surf, side, y0, y1, z1, lift=0.018, near=0.012, far=0.026, cross=0.0, bulge=bulge, hook=hook, flick=0.020)
            mane.lock(path, w, 0.018, out, hang(side, y0, start=0.12, gain=0.94), sides=4, stamp=(2 * i + (side > 0)) % 7, v0=0.05,
                      ts=UNDER, root=0.64, belly=0.42, power=1.45, cup=0.10, twist=side * 0.25, surf=surf, gap=0.005)

    # Over tier: broad locks that cross the crest and overlap like tiles
    over = {
        -1: [(1.268, 1.170, 1.715, 0.056, 0.026, 0.045), (1.190, 1.050, 1.640, 0.062, 0.020, 0.050), (1.105, 0.950, 1.585, 0.064, 0.030, -0.040),
             (1.015, 0.870, 1.545, 0.064, 0.030, 0.050), (0.925, 0.780, 1.530, 0.060, 0.016, -0.035), (0.840, 0.722, 1.545, 0.052, 0.020, 0.035)],
        1: [(1.235, 1.120, 1.755, 0.053, 0.024, 0.040), (1.148, 1.010, 1.700, 0.057, 0.022, -0.038), (1.058, 0.920, 1.650, 0.058, 0.028, 0.044),
            (0.968, 0.825, 1.610, 0.056, 0.016, -0.034), (0.878, 0.760, 1.590, 0.050, 0.020, 0.034)],
    }
    for side, rows in over.items():
        for i, (y0, y1, z1, w, bulge, hook) in enumerate(rows):
            path = neck_path(surf, side, y0, y1, z1, lift=0.050 if side < 0 else 0.036, near=0.032, far=0.044, cross=0.034 if side < 0 else 0.010,
                             bulge=bulge, hook=hook, flick=0.026)
            mane.lock(path, w, 0.024, out, hang(side, y0, start=0.20, gain=0.86, reach=0.85), sides=5, stamp=(3 * i + 2 + (side > 0)) % 7,
                      ts=OVER_CREST, v0=0.06, root=0.72, belly=0.38, power=1.5, cup=0.12, dome=0.42, twist=side * 0.30, surf=surf, gap=0.022, free=0.25)

    # Short tufts that lie along the crest and close the mane toward the withers
    for x, y0, y1, w in ((-0.020, 0.860, 0.690, 0.044), (0.024, 0.815, 0.672, 0.036)):
        pts = [(x, y0 + 0.02, surf.top(y0) - 0.010), (x, y0 - 0.02, surf.top(y0 - 0.02) + 0.034)]
        pts += [(x * (1 + 1.6 * f), y0 + (y1 - y0) * f, surf.top(y0 + (y1 - y0) * f) + 0.030 - 0.022 * f) for f in (0.45, 0.75, 1.0)]
        mane.lock(pts, w, 0.018, out, lambda t, p: static(p), rings=7, sides=4, stamp=5 if x < 0 else 2, v0=0.06, root=0.6, belly=0.35, power=1.4, cup=0.35)

    # Forelock: parted over the star, swept to both temples
    head_c = np.array([0.0, 1.36, 1.72])

    def face(p):
        return unit((p[0] * 0.9, p[1] - head_c[1], p[2] - head_c[2]))

    crown = chain_weight(lambda p: {"Head": 1.0}, "ManeDynCrown", 2, start=0.24, gain=0.78)
    for pts, w, h, stamp, tw in (
        ([(-0.012, 1.325, 1.940), (-0.020, 1.372, 1.986), (-0.052, 1.436, 1.960), (-0.090, 1.466, 1.908), (-0.124, 1.462, 1.856), (-0.156, 1.432, 1.806)], 0.036, 0.020, 0, 0.35),
        ([(0.014, 1.325, 1.940), (0.024, 1.374, 1.984), (0.056, 1.438, 1.954), (0.092, 1.466, 1.900), (0.124, 1.460, 1.850), (0.152, 1.428, 1.812)], 0.038, 0.020, 3, -0.35),
        ([(-0.006, 1.335, 1.942), (-0.012, 1.388, 1.970), (-0.036, 1.450, 1.925), (-0.062, 1.486, 1.870), (-0.092, 1.500, 1.822)], 0.026, 0.016, 5, 0.2),
        ([(0.006, 1.335, 1.942), (0.016, 1.388, 1.968), (0.040, 1.452, 1.920), (0.064, 1.488, 1.862), (0.088, 1.500, 1.812)], 0.026, 0.016, 1, -0.2),
        ([(0.000, 1.295, 1.946), (0.004, 1.350, 1.996), (0.012, 1.420, 1.986), (0.030, 1.480, 1.930), (0.036, 1.512, 1.872)], 0.022, 0.016, 6, 0.0),
    ):
        mane.lock(pts, w, h, face, crown, sides=5 if w > 0.03 else 4, ts=(0.0, 0.13, 0.27, 0.42, 0.58, 0.74, 0.88, 1.0), stamp=stamp, v0=0.06,
                  root=0.62, belly=0.40, power=1.5, cup=0.10, twist=tw)

    # Tail: starts inside the end of the croup, rises a little and falls to the hocks
    core = [(0, -0.430, 1.262), (0, -0.525, 1.338), (0, -0.600, 1.378), (0, -0.690, 1.362), (0, -0.765, 1.240), (0, -0.800, 1.050),
            (0, -0.806, 0.850), (0, -0.838, 0.660), (0, -0.910, 0.490)]
    dock = along([((0, -0.52, 1.33), "Pelvis"), ((0, -0.62, 1.38), "Tail_01")])
    tail(mane, chains, core, dock, seed=16, width=0.086, depth=0.062)
    return chains, {"Mount_Mane": mane}


def tail(mesh, chains, core, static, *, seed, width, depth, joints=5, locks=None, base=0.14):
    """Plume tail: `core` is its centre line; locks lie around it and part toward the tips."""
    rng = np.random.default_rng(seed)
    dense_t = np.linspace(0, 1, 80)
    dense = curve(core, dense_t)
    chains.append(("TailDyn", "Tail_01", [tuple(p) for p in curve(core, np.linspace(base, 0.97, joints + 1))]))

    def frame(t):
        T = unit(curve(core, [min(1.0, t + 0.01)])[0] - curve(core, [max(0.0, t - 0.01)])[0])
        return T, unit(np.cross((-1.0, 0.0, 0.0), T))  # second value: outer side, up at the dock and rearward further down

    def around(p):
        i = int(np.argmin(np.linalg.norm(dense - p, axis=1)))
        T, back = frame(dense_t[i])
        d = p - dense[i]
        d = d - T * float(d @ T)
        return unit(d + back * 0.02)

    weight = chain_weight(static, "TailDyn", joints, start=base, full=0.55, gain=0.97)

    def girth(t):
        return float(np.interp(t, [0, 0.08, 0.16, 0.26, 0.38, 0.52, 0.68, 0.84, 1.0], [0.22, 0.34, 0.52, 0.76, 0.96, 1.0, 0.93, 0.70, 0.35]))

    rows = curve(core, np.linspace(0, 0.93, 9))
    mesh.lock(rows, width * 0.70, depth * 0.80, lambda p: frame(dense_t[int(np.argmin(np.linalg.norm(dense - p, axis=1)))])[1],
              weight, ts=(0, 0.10, 0.20, 0.32, 0.48, 0.66, 0.84, 1.0), sides=6, stamp=4, root=0.36, belly=0.60, power=1.5, bury=2, soft=0.6)
    spec = locks if locks is not None else [
        # angle around the core (0 = outer side), start, end, half width, spread of the tip, stamp, layer
        (3.05, 0.20, 0.86, 0.044, 0.020, 1, 0.95), (2.10, 0.17, 0.95, 0.046, 0.040, 5, 1.0), (-2.10, 0.17, 0.82, 0.046, 0.046, 6, 1.0),
        (1.35, 0.07, 0.88, 0.050, 0.055, 3, 1.0), (-1.35, 0.07, 0.96, 0.050, 0.050, 4, 1.0), (0.66, 0.01, 0.97, 0.054, 0.034, 1, 1.0),
        (-0.66, 0.02, 1.02, 0.054, 0.030, 2, 1.0), (0.05, 0.00, 0.90, 0.056, 0.030, 0, 1.12), (0.42, 0.02, 0.66, 0.046, 0.060, 2, 1.28), (-0.36, 0.01, 0.56, 0.044, 0.060, 5, 1.30),
    ]
    right = np.array([1.0, 0.0, 0.0])
    for ang, t0, t1, w, spread, stamp, layer in spec:
        ph = rng.uniform(0, 2 * math.pi)
        path = []
        for f in (0.0, 0.10, 0.22, 0.38, 0.55, 0.72, 0.87, 1.0):
            t = min(1.0, t0 + (t1 - t0) * f)
            c = curve(core, [t])[0]
            T, back = frame(t)
            if t0 + (t1 - t0) * f > 1.0:
                c = c + T * 0.05
            a = ang + 0.26 * math.sin(2 * math.pi * 0.95 * f + ph) * f
            g = girth(t) * layer * (0.60 + 0.40 * float(smoothstep(0.0, 0.22, f)))
            d = back * math.cos(a) * depth + right * math.sin(a) * width
            tipout = float(smoothstep(0.60, 1.0, f)) * spread
            path.append(c + d * g + unit(d) * tipout + right * 0.020 * math.sin(2 * math.pi * 1.2 * f + ph) * f)
        mesh.lock(path, w, 0.024, around, weight, ts=(0, 0.06, 0.13, 0.21, 0.31, 0.44, 0.59, 0.74, 0.88, 1.0), sides=5 if layer >= 1.1 else 4, stamp=stamp, v0=0.04,
                  root=0.20 if abs(ang) > 1.0 else 0.34, belly=0.46, power=1.45, cup=0.16, twist=rng.uniform(-0.35, 0.35))
