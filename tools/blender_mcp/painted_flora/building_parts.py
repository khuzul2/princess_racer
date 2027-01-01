"""Pieces of painted buildings: walls, round towers, roofs, windows and battlements.

A building is one mesh with one surface. shaders/painted_building.gdshader reads:
  COLOR  r g b the paint of the finished picture (linear)
  UV     metres along the wall and up
  UV2.x  0 smooth paint, 1 courses of stone, 2 rows of slates, 3 a window that is lit in the evening, 7 cloth that waves;
         4 to 6 are in house_parts.py
  UV2.y  open sky, 0 in the darkest corner to 1
Z is up and the front looks along -Y, which is +Z in Godot.
"""

import math

import bpy  # noqa: F401  outside Blender it brings mathutils
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from plant_mesh import Mesh, unit

TURN = 2 * math.pi
SMOOTH, STONE, SLATE, WINDOW = 0.0, 1.0, 2.0, 3.0
CLOTH = 7.0  # waves in the wind, the more the farther it is from where it is tied: UV.x counts the metres
CELL = 2.2  # walls are cut into pieces of this size, so that the shade in their corners can be painted on them

IVORY = (0.800, 0.690, 0.520)
CREAM = (0.860, 0.770, 0.610)
SAND = (0.700, 0.590, 0.440)
TRIM = (0.900, 0.820, 0.660)
BLUE = (0.055, 0.125, 0.300)
AZURE = (0.080, 0.170, 0.360)
GLASS = (0.030, 0.075, 0.140)
SKY_GLASS = (0.200, 0.340, 0.470)
WOOD = (0.165, 0.085, 0.040)
IRON = (0.050, 0.050, 0.065)
GOLD = (0.800, 0.500, 0.130)
RED = (0.520, 0.030, 0.035)
DARK = (0.120, 0.115, 0.140)


def face(m, points, color, kind=SMOOTH, uv=None, normal=None):
    """One flat convex polygon; its points may run either way when a normal is given."""
    p = np.asarray(points, float)
    n = np.cross(p[1] - p[0], p[2] - p[0])
    if normal is not None and n @ np.asarray(normal, float) < 0:
        p, n = p[::-1], -n
        uv = None if uv is None else np.asarray(uv, float)[::-1]
        if np.ndim(color) == 2:
            color = np.asarray(color)[::-1]
    n = unit(n)
    if uv is None:
        side = unit(np.cross([0, 0, 1], n)) if abs(n[2]) < 0.95 else np.array([1.0, 0, 0])
        up = np.cross(n, side)
        uv = np.stack([p @ side, p @ up], -1)
    fan = [(0, i, i + 1) for i in range(1, len(p) - 1)]
    m.add(p, np.broadcast_to(n, p.shape), uv, fan, color, (kind, 1.0))


def sheet(m, corner, a, b, color, kind=STONE, cell=CELL, toward=None, uv0=(0.0, 0.0), wider=0.0):
    """A rectangle from a corner along a and b, cut into cells; b points up on a wall.

    wider: so much longer is the lower edge at both ends, so that the sides of a sloping box meet at its corners."""
    corner, a, b = (np.asarray(v, float) for v in (corner, a, b))
    la, lb = np.linalg.norm(a), np.linalg.norm(b)
    nx, ny = max(1, round(la / cell)), max(1, round(lb / cell))
    n = unit(np.cross(a, b))
    flip = toward is not None and n @ np.asarray(toward, float) < 0
    x, y = np.meshgrid(np.linspace(0, 1, nx + 1), np.linspace(0, 1, ny + 1))
    x, y = x.reshape(-1, 1), y.reshape(-1, 1)
    x = x + (x - 0.5) * (1 - y) * 2 * wider / la
    p = corner + a * x + b * y
    faces = []
    for j in range(ny):
        for i in range(nx):
            q = j * (nx + 1) + i
            square = [(q, q + 1, q + nx + 2), (q, q + nx + 2, q + nx + 1)]
            faces += [t[::-1] for t in square] if flip else square
    base = corner[2] if abs(b[2]) > 0.3 * lb else 0.0
    uv = np.concatenate([x * la + uv0[0], y * lb + base + uv0[1]], 1)
    m.add(p, np.broadcast_to(-n if flip else n, p.shape), uv, faces, color, (kind, 1.0))


def turned(v, angle):
    c, s = math.cos(angle), math.sin(angle)
    return np.array([v[0] * c - v[1] * s, v[0] * s + v[1] * c, v[2]])


def box(m, middle, size, z0, z1, color, kind=STONE, angle=0.0, sides="lrfbt", cell=CELL, slope=0.0):
    """An upright box, turned around its middle. slope makes its foot wider by so much on every side."""
    c = np.array([middle[0], middle[1], 0.0])
    hx, hy = size[0] / 2, size[1] / 2
    rim = [(-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy)]
    names, along = "frbl", 0.0
    for i in range(4):
        (ax, ay), (bx, by) = rim[i], rim[(i + 1) % 4]
        a, b = turned((ax, ay, 0), angle), turned((bx, by, 0), angle)
        out = turned([(0, -1, 0), (1, 0, 0), (0, 1, 0), (-1, 0, 0)][i], angle)
        if names[i] in sides:
            low = c + a + out * slope + [0, 0, z0]
            sheet(m, low, b - a, np.array([0, 0, z1 - z0]) - out * slope, color, kind, cell, out, (along, 0), slope)
        along += np.linalg.norm(b - a)
    for side, z in (("t", z1), ("u", z0)):
        if side in sides:
            a, b, d = (turned((*rim[i], 0), angle) for i in (0, 1, 3))
            sheet(m, c + a + [0, 0, z], b - a, d - a, color, SMOOTH, cell, (0, 0, 1 if side == "t" else -1))


def lathe(m, middle, rings, edges, arc=(0.0, TURN), cell=CELL):
    """A round body. rings: (radius, height, colour, kind) from below; colour and kind belong to the part above a ring."""
    whole = arc[1] - arc[0] > TURN - 0.01
    a = arc[0] + (arc[1] - arc[0]) * np.arange(edges + 1) / edges
    way = np.stack([np.cos(a), np.sin(a), 0 * a], -1)
    for (r0, z0, color, kind), (r1, z1, *_) in zip(rings, rings[1:]):
        length = math.hypot(r1 - r0, z1 - z0)
        if length < 1e-4:
            continue
        parts = max(1, round(length / cell))
        t = np.linspace(0, 1, parts + 1)
        r, z = r0 + (r1 - r0) * t, z0 + (z1 - z0) * t
        p = np.concatenate([way * q + [middle[0], middle[1], h] for q, h in zip(r, z)])
        n = np.tile(way * (z1 - z0) / length + np.array([0, 0, (r0 - r1) / length]), (parts + 1, 1))
        wide = max(r0, r1) if kind == STONE else (r0 + r1) / 2
        u = np.tile((a - arc[0]) * wide, parts + 1)
        v = np.repeat(z0 + length * t if abs(z1 - z0) < length * 0.9 else z, edges + 1)
        faces = []
        for j in range(parts):
            for i in range(edges):
                q = j * (edges + 1) + i
                faces += [(q, q + 1, q + edges + 2), (q, q + edges + 2, q + edges + 1)]
        m.add(p, n, np.stack([u, v], -1), faces, color, (kind, 1.0))
    return whole


def tube(m, line, radius, color, sides=6, bows=0, kind=SMOOTH):
    """A round bar along a line. radius: one number, or one for every point of the line; 0 ends it in a point. bows: so many
    pieces from one point to the next, on a curve through all of them."""
    p = np.asarray(line, float)
    r = np.array(np.broadcast_to(radius, len(p)), float)
    if bows:
        q = np.concatenate([[2 * p[0] - p[1]], p, [2 * p[-1] - p[-2]]])
        u = np.arange(bows)[:, None] / bows
        part = [0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u**2 + (3 * b - a - 3 * c + d) * u**3) for a, b, c, d in zip(q, q[1:], q[2:], q[3:])]
        p = np.concatenate([*part, p[-1:]])
        r = np.interp(np.arange(len(p)) / bows, np.arange(len(r)), r)
    way = np.gradient(p, axis=0)
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    side = np.cross(way[0], [1.0, 0, 0] if abs(way[0][0]) < 0.8 else [0, 1.0, 0])
    across = []
    for w in way:
        side = unit(side - w * (side @ w))
        across.append(side)
    across = np.array(across)
    other = np.cross(way, across)
    a = TURN * np.arange(sides + 1) / sides
    n = across[:, None] * np.cos(a)[None, :, None] + other[:, None] * np.sin(a)[None, :, None]
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
    uv = np.stack(np.broadcast_arrays(a[None] * r.max(), along[:, None]), -1)
    k = sides + 1
    faces = [t for j in range(len(p) - 1) for i in range(sides) for q in [j * k + i] for t in ((q, q + 1, q + k + 1), (q, q + k + 1, q + k))]
    m.add((p[:, None] + n * r[:, None, None]).reshape(-1, 3), n.reshape(-1, 3), uv.reshape(-1, 2), faces, color, (kind, 1.0))


def around(middle, radius, angle, z):
    return np.array([middle[0] + radius * math.cos(angle), middle[1] + radius * math.sin(angle), z])


def spike(m, middle, z, size=1.0, flag=None):
    """A golden ball and point, with a pennant if a colour is given."""
    s = size
    lathe(
        m, middle,
        [(0.10 * s, z - 0.3 * s, GOLD, SMOOTH), (0.10 * s, z, GOLD, SMOOTH), (0.24 * s, z + 0.22 * s, GOLD, SMOOTH),
         (0.08 * s, z + 0.46 * s, GOLD, SMOOTH), (0.05 * s, z + 1.7 * s, GOLD, SMOOTH), (0.0, z + 1.9 * s, GOLD, SMOOTH)],
        6,
    )  # fmt: skip
    if flag is not None:
        x, y, h = middle[0], middle[1], z + 1.62 * s
        points = [(0.05, 0.0, 0), (0.05, 0.0, -0.62), (0.75, 0.10, -0.50), (1.7, -0.05, -0.36), (0.8, 0.06, -0.12)]
        points = np.array(points) * s + [x, y, h]
        for way in (1, -1):
            face(m, points[::way], flag)


def cone(m, middle, z, radius, height, inner, edges=16, color=BLUE, tip=1.0, flag=None):
    """A pointed roof with a wide brim and a hollow curve, as on fairy-tale castles."""
    rings = [(inner, z + 0.10, DARK, SMOOTH), (radius, z - 0.12, TRIM, SMOOTH), (radius * 0.985, z + 0.06, color, SLATE)]
    for t in (0.10, 0.28, 0.52, 0.76):
        rings.append((radius * (1 - t) * (1 - 0.26 * math.sin(math.pi * t)), z + 0.06 + height * t, color, SLATE))
    rings.append((0.04, z + height, color, SLATE))
    lathe(m, middle, rings, edges)
    spike(m, middle, z + height, tip, flag)


def battlement(m, a, b, z, out, depth=0.42, wide=0.95, gap=0.75, high=0.95, color=CREAM):
    """Merlons with light caps from a to b."""
    a, b = np.array([*a, 0.0]), np.array([*b, 0.0])
    way = unit(b - a)
    length = np.linalg.norm(b - a)
    count = max(1, round((length + gap) / (wide + gap)))
    step = (length + gap) / count
    angle = math.atan2(way[1], way[0])
    for i in range(count):
        c = a + way * (step * (i + 0.5) - gap / 2) - np.array([*out, 0.0]) * depth / 2
        box(m, c, (step - gap, depth), z, z + high, color, STONE, angle, "lrfb", 9)
        box(m, c, (step - gap + 0.14, depth + 0.14), z + high, z + high + 0.14, TRIM, SMOOTH, angle, "lrfbt", 9)


def corbels(m, a, b, z, out, reach=0.40, step=1.05, color=TRIM):
    """Small stone brackets in a row that carry a parapet."""
    a, b, out = np.array([*a, 0.0]), np.array([*b, 0.0]), np.array([*out, 0.0])
    way, length = unit(b - a), np.linalg.norm(b - a)
    count = max(1, int(length / step))
    for i in range(count):
        c = a + way * (length * (i + 0.5) / count)
        bracket(m, c + [0, 0, z], way * 0.20, out * reach, 0.62, color)


def bracket(m, top, side, out, high, color=TRIM):
    """A wedge below top: as deep as out above, nothing below."""
    a, b = top - side, top + side
    low = np.array([0, 0, -high])
    lip = np.array([0, 0, -high * 0.34])
    face(m, [a + out, b + out, b + out + lip, a + out + lip], color, normal=out)
    face(m, [a + out + lip, b + out + lip, b + low, a + low], color, normal=out + low)
    face(m, [a, a + out, a + out + lip, a + low], color, normal=-side)
    face(m, [b, b + out, b + out + lip, b + low], color, normal=side)


def arch_line(width, height, steps=6, pointed=0.0):
    """Outline of an arched opening from the lower left corner to the lower right one, as (across, up)."""
    r = width / 2
    spring = height - r * (1 + pointed)
    a = np.linspace(math.pi, 0, steps + 1)
    top = [(r * math.cos(t), spring + r * (1 + pointed) * math.sin(t)) for t in a]
    return [(-r, 0.0), *top, (r, 0.0)]


def window(m, foot, out, width, height, frame=0.16, steps=6, depth=0.12, glass=WINDOW, sill=True, bars=True):
    """An arched window in a stone frame. foot: the middle of its lower edge on the wall; out: away from the wall.

    Walls have no openings, so the pane lies just in front of them. foot has to be where the wall stands farthest out."""
    foot, out = np.asarray(foot, float), unit(out)
    side = unit(np.cross([0, 0, 1], out))
    up = np.array([0, 0, 1.0])

    def at(q, d):
        return foot + side * q[0] + up * q[1] + out * d

    inner = arch_line(width, height, steps)
    outer = [(x * (1 + 2 * frame / width), y + (frame if y > 0 else 0)) for x, y in inner]
    for i in range(len(inner) - 1):
        a, b, c, d = inner[i], inner[i + 1], outer[i + 1], outer[i]
        tint = np.array(TRIM) * (0.93 if i % 2 else 1.0)
        face(m, [at(d, depth), at(c, depth), at(b, depth), at(a, depth)], tint, normal=out)
        middle = side * (c[0] + d[0]) + up * ((c[1] + d[1]) / 2 - height * 0.5) * 2
        face(m, [at(d, -0.25), at(c, -0.25), at(c, depth), at(d, depth)], TRIM, normal=middle)
        face(m, [at(a, depth), at(b, depth), at(b, -0.06), at(a, -0.06)], SAND, normal=-middle)
    pane = np.array([at(q, 0.02) for q in inner])
    t = np.clip((pane[:, 2] - foot[2]) / height, 0, 1)[:, None]
    face(m, pane, np.array(GLASS) * (1 - t) + np.array(SKY_GLASS) * t, glass, normal=out)
    if bars:
        thin = 0.045
        for q in ([(-thin, 0), (thin, 0), (thin, height), (-thin, height)],
                  [(-width / 2, height * 0.5), (width / 2, height * 0.5), (width / 2, height * 0.5 + 2 * thin), (-width / 2, height * 0.5 + 2 * thin)]):  # fmt: skip
            face(m, [at(p, 0.045) for p in q], WOOD, normal=out)
    if sill:
        angle = math.atan2(side[1], side[0])
        box(m, foot + out * 0.10, (width + 2 * frame + 0.16, 0.40), foot[2] - 0.20, foot[2], TRIM, SMOOTH, angle, "lrfbtu", 9)


def round_tower(
    m, middle, radius, z0, z1, roof, edges=16, color=IVORY, foot=0.0, windows=(), crown=0.55, tip=1.0,
    flag=None, blue=BLUE, merlons=True, bands=(),
):  # fmt: skip
    """A round tower with a wider gallery below its pointed roof. windows: (angle in degrees, height, width, tall)."""
    r = radius
    rings = [(r + foot, z0, color, STONE)]
    if foot:
        rings += [(r + foot * 0.45, z0 + 4.6, color, STONE), (r, z0 + 5.4, color, STONE)]
    for z in sorted(bands):
        rings += [(r, z, TRIM, SMOOTH), (r + 0.12, z + 0.06, TRIM, SMOOTH), (r + 0.12, z + 0.30, TRIM, SMOOTH), (r, z + 0.36, color, STONE)]
    g = r + crown
    rings += [
        (r, z1 - 2.6, TRIM, SMOOTH), (r + 0.10, z1 - 2.5, TRIM, SMOOTH), (g, z1 - 1.75, TRIM, SMOOTH), (g, z1 - 1.60, color, STONE),
        (g, z1 - 0.10, TRIM, SMOOTH), (g + 0.10, z1 - 0.06, TRIM, SMOOTH), (g + 0.10, z1 + 0.10, TRIM, SMOOTH), (g - 0.4, z1 + 0.12, TRIM, SMOOTH),
    ]  # fmt: skip
    lathe(m, middle, rings, edges)
    count = max(6, round(g * TURN / 1.25))
    for i in range(count):
        a = (i + 0.5) * TURN / count
        out = np.array([math.cos(a), math.sin(a), 0.0])
        side = np.array([-out[1], out[0], 0.0])
        bracket(m, around(middle, r, a, z1 - 1.72), side * 0.17, out * (crown - 0.04), 0.95)
        if merlons and roof is None:
            c = around(middle, g - 0.12, a, 0)
            box(m, c, (0.62, 0.34), z1 + 0.10, z1 + 0.95, color, STONE, a + math.pi / 2, "lrfbt", 9)
    if roof is None:
        lathe(m, middle, [(g - 0.2, z1 + 0.08, SAND, SMOOTH), (0.0, z1 + 0.10, SAND, SMOOTH)], edges)
        lathe(m, middle, [(0.07, z1, WOOD, SMOOTH), (0.05, z1 + 4.4, WOOD, SMOOTH)], 5)
        spike(m, middle, z1 + 4.4, 0.8, flag)
    else:
        drum = g - 0.45
        lathe(m, middle, [(drum, z1 + 0.10, color, STONE), (drum, z1 + 0.95, color, STONE)], edges)
        cone(m, middle, z1 + 0.95, g + 0.42, roof, drum, edges, blue, tip, flag)
    for angle, z, width, tall in windows:
        a = math.radians(angle)
        window(m, around(middle, r, a, z), (math.cos(a), math.sin(a), 0.0), width, tall)


def gable_roof(m, middle, size, z, height, angle=0.0, over=0.55, color=BLUE, wall=IVORY, ends=(True, True)):
    """A steep roof. Its ridge runs along the first number of size; angle turns it."""
    c = np.array([middle[0], middle[1], 0.0])
    hx, hy = size[0] / 2, size[1] / 2
    drop = over * height / hy

    def at(x, y, h):
        return c + turned((x, y, h), angle)

    lx = hx + over
    for s in (-1, 1):
        a, b = at(-lx, s * (hy + over), z - drop), at(lx, s * (hy + over), z - drop)
        ridge = at(-lx, 0, z + height) - a
        out = turned((0, s * height, hy), angle)
        sheet(m, a, b - a, ridge, color, SLATE, 1.9, out)
        sheet(m, a - np.array([0, 0, 0.22]), b - a, ridge, DARK, SMOOTH, 6, -out)
        sheet(m, a - np.array([0, 0, 0.22]), b - a, (0, 0, 0.22), TRIM, SMOOTH, 9, turned((0, s, 0), angle))
        for e in (-1, 1):  # the light board along the slope of the gable
            foot, top = at(e * lx, s * (hy + over), z - drop), at(e * lx, 0, z + height)
            low = np.array([0, 0, -0.34])
            face(m, [foot, top, top + low, foot + low], TRIM, normal=turned((e, 0, 0), angle))
    for e, there in zip((-1, 1), ends):
        if there:
            n = turned((e, 0, 0), angle)
            face(m, [at(e * hx, -hy, z), at(e * hx, hy, z), at(e * hx, 0, z + height)], wall, STONE, normal=n)
    ridge = [at(e * lx, 0, z + height) for e in (-1, 1)]
    way = unit(ridge[1] - ridge[0])
    box(m, (ridge[0] + ridge[1]) / 2, (2 * lx, 0.26), z + height - 0.16, z + height + 0.14, AZURE, SMOOTH, math.atan2(way[1], way[0]), "lrfbt", 9)
    return ridge


def hip_roof(m, middle, size, z, height, ridge=0.0, over=0.5, color=BLUE, angle=0.0, tip=0.8, flag=None):
    """Four slopes, with a hollow curve near the eaves. ridge: length of the ridge along the first number of size."""
    c = np.array([middle[0], middle[1], 0.0])
    hx, hy = size[0] / 2 + over, size[1] / 2 + over
    levels = [(0.0, 0.0), (0.16, 0.10), (0.42, 0.36), (1.0, 1.0)]  # share of the way in, share of the height

    def rim(t, h):
        x, y = hx + (ridge / 2 - hx) * t, hy * (1 - t)
        return [c + turned((sx * x, sy * y, z - 0.25 + (height + 0.25) * h), angle) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]

    rims = [rim(*q) for q in levels]
    for i in range(4):
        out = turned([(0, -1, 0.6), (1, 0, 0.6), (0, 1, 0.6), (-1, 0, 0.6)][i], angle)
        v = z
        for low, high in zip(rims, rims[1:]):
            a, b, d, e = low[i], low[(i + 1) % 4], high[(i + 1) % 4], high[i]
            wide, narrow = np.linalg.norm(b - a) / 2, np.linalg.norm(d - e) / 2
            tall = np.linalg.norm((d + e - a - b) / 2)
            uv = [(-wide, v), (wide, v), (narrow, v + tall), (-narrow, v + tall)]
            if narrow < 0.01:
                face(m, [a, b, d], color, SLATE, uv[:3], out)
            else:
                face(m, [a, b, d, e], color, SLATE, uv, out)
            v += tall
        a, b = rims[0][i], rims[0][(i + 1) % 4]
        low = np.array([0, 0, -0.24])
        face(m, [a, b, b + low, a + low], TRIM, normal=out)
    face(m, [q + low for q in rims[0]], DARK, normal=(0, 0, -1))
    for s in (-1, 1) if ridge else (0,):
        top = c + turned((s * ridge / 2, 0, z + height), angle)
        spike(m, top, z + height, tip, flag if s >= 0 else None)


def banner(m, top, out, width=1.0, tall=3.4):
    """A long red banner with a golden border and a crown."""
    top, out = np.asarray(top, float), unit(out)
    side = unit(np.cross([0, 0, 1], out))
    up = np.array([0, 0, 1.0])

    def at(x, y, d):
        return top + side * x * width / 2 + up * y + out * d

    face(m, [at(-1, 0, 0.16), at(1, 0, 0.16), at(1, -tall, 0.16), at(0, -tall - width * 0.45, 0.16), at(-1, -tall, 0.16)], GOLD, normal=out)
    k = 0.80
    face(m, [at(-k, -0.12, 0.19), at(k, -0.12, 0.19), at(k, -tall + 0.05, 0.19), at(0, -tall - width * 0.45 + 0.17, 0.19), at(-k, -tall + 0.05, 0.19)], RED, normal=out)
    y = -tall * 0.42
    for x in (-0.36, 0.0, 0.36):
        face(m, [at(x - 0.18, y, 0.22), at(x + 0.18, y, 0.22), at(x * 1.25, y + 0.42 * width, 0.22)], GOLD, normal=out)
    face(m, [at(-0.54, y - 0.12, 0.22), at(0.54, y - 0.12, 0.22), at(0.54, y + 0.03, 0.22), at(-0.54, y + 0.03, 0.22)], GOLD, normal=out)
    rod = math.atan2(side[1], side[0])
    box(m, top + out * 0.12, (width + 0.3, 0.12), top[2] - 0.05, top[2] + 0.07, WOOD, SMOOTH, rod, "lrfbtu", 9)


def open_sky(m, rays=48, reach=11.0, ground=0.0, lift=0.05):
    """Measures at every corner how much sky it sees and writes it to UV2.y. lift: how far before the face it looks, less for
    small things."""
    p, n, uv, f, color, flag, way = m.arrays()
    wide = 90.0
    floor = [(-wide, -wide, ground), (wide, -wide, ground), (wide, wide, ground), (-wide, wide, ground)]
    points = [Vector(q) for q in p] + [Vector(q) for q in floor]
    k = len(p)
    tree = BVHTree.FromPolygons(points, [tuple(t) for t in f] + [(k, k + 1, k + 2), (k, k + 2, k + 3)], all_triangles=True)
    i = np.arange(rays) + 0.5
    z = np.sqrt(1 - i / rays)  # more rays along the normal, as light counts
    a = i * TURN * 0.6180339887
    local = np.stack([np.cos(a) * np.sqrt(1 - z**2), np.sin(a) * np.sqrt(1 - z**2), z], -1)
    middle = p[f].mean(1)
    total, count = np.zeros(len(p)), np.zeros(len(p))
    for t, corners in enumerate(f):
        for v in corners:
            normal = n[v]
            side = unit(np.cross(normal, [1.0, 0, 0] if abs(normal[0]) < 0.8 else [0, 1.0, 0]))
            frame = np.stack([side, np.cross(normal, side), normal])
            start = Vector(p[v] * 0.88 + middle[t] * 0.12 + normal * lift)
            seen = 0.0
            for d in local @ frame:
                _, _, _, far = tree.ray_cast(start, Vector(d), reach)
                seen += 1.0 if far is None else 0.35 * far / reach
            total[v] += seen / rays
            count[v] += 1
    value = total / np.maximum(count, 1)
    # corners at one place with one normal get one value, or edges would show
    key = np.concatenate([(p * 0.05 / lift).round(2), n.round(1)], 1)
    _, inverse = np.unique(key, axis=0, return_inverse=True)
    inverse = inverse.reshape(-1)
    mean = np.bincount(inverse, value) / np.bincount(inverse)
    flag[:, 1] = np.clip(mean[inverse], 0, 1)
    out = Mesh()
    out.add(p, n, uv, f, color, flag)
    return out
