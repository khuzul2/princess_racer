"""Parts of the painted plants: leaf crowns, wood, flowers, stems and blades.

A crown is a set of round clumps. Leaf dabs hug the clumps like brush dabs, a
dark core fills each clump, and every point stores how much sky it can see.
All chance comes from `rng`, so a plant with the same seed is always the same.
"""

import math

import bpy
import numpy as np

from plant_mesh import CUT_OUT, SOLID, WOOD, Mesh, cell_uv, grid_faces, unit

rng = np.random.default_rng(0)
UP = np.array([0.0, 0.0, 1.0])
TURN = 2 * math.pi
BARK_WIDE, BARK_LONG = 0.9, 1.7  # metres that flora_bark.png covers around and along a bough


def seed(number):
    global rng
    rng = np.random.default_rng(number)


def basis(normal, roll=0.0):
    n = unit(normal)
    up = np.array([1.0, 0.0, 0.0]) if abs(n[2]) > 0.97 else UP
    t = unit(np.cross(up, n))
    b = np.cross(n, t)
    c, s = math.cos(roll), math.sin(roll)
    return t * c + b * s, -t * s + b * c


class Clump:
    """An ellipsoid of leaves."""

    def __init__(self, centre, radii):
        self.c = np.array(centre, float)
        self.r = np.array(radii if np.ndim(radii) else (radii,) * 3, float)

    def holds(self, points, scale):
        return (((points - self.c) / (self.r * scale)) ** 2).sum(-1) < 1


def even_directions(n):
    i = np.arange(n) + 0.5
    z = 1 - 2 * i / n
    a = TURN * i / ((1 + 5**0.5) / 2)
    r = np.sqrt(1 - z * z)
    return np.stack([r * np.cos(a), r * np.sin(a), z], -1)


SKY_RAYS = even_directions(56)
SKY_RAYS = SKY_RAYS[SKY_RAYS[:, 2] > -0.12]
SKY_WEIGHTS = 0.35 + 0.65 * np.clip(SKY_RAYS[:, 2], 0, 1)


def sky_light(points, clumps, scale, push):
    """Share of the sky that each point sees between the clumps."""
    seen = np.ones((len(points), len(SKY_RAYS)))
    for clump in clumps:
        o = (points - clump.c) / (clump.r * scale)
        d = SKY_RAYS / (clump.r * scale)
        a = (d * d).sum(-1)[None]
        b = (o[:, None] * d[None]).sum(-1)
        c = ((o * o).sum(-1) - 1)[:, None]
        root = b * b - a * c
        t = (-b + np.sqrt(np.maximum(root, 0))) / a
        seen *= 1 - 0.92 * np.clip((root > 0) * (t - push) / (0.25 * clump.r.mean()), 0, 1)
    return (seen * SKY_WEIGHTS).sum(1) / SKY_WEIGHTS.sum()


def bake_sky_light(m, clumps, scale=0.84, floor=None, gain=1.15, push=0.1):
    p, n, uv, f, color, flag, way = m.arrays()
    middle = np.where(way[:, 3:4] > 0.5, p + way[:, :3], p) + n * 0.03
    steps = range(0, len(p), 4000)
    light = [sky_light(middle[i : i + 4000], clumps, scale, push) for i in steps]
    light = np.concatenate(light)
    if floor:
        light = light * np.clip(0.45 + 0.55 * (p[:, 2] / floor), 0, 1)
    color[:, 0] *= np.clip(light * gain, 0, 1)
    baked = Mesh()
    baked.add(p, n, uv, f, color, flag, way)
    return baked


# --- leaves -----------------------------------------------------------------


def leaf_dab(m, c, n, size, cell, clump, crown, wind=1.0, blend=0.28, chance=None):
    """One leaf cluster: a square around c that the shader turns to the camera."""
    roll = rng.random()
    t, b = basis(n)
    x = np.array([-1.0, 1.0, -1.0, 1.0])
    y = np.array([-1.0, -1.0, 1.0, 1.0])
    p = c + np.outer(x * size / 2, t) + np.outer(y * size / 2, b)
    nn = unit((c - clump.c) / clump.r**2)
    if crown is not None:
        nn = unit(nn * (1 - blend) + unit((c - crown.c) / crown.r**2) * blend)
    chance = rng.random() if chance is None else chance
    way = np.concatenate([c - p, np.ones((4, 1))], 1)
    uv = cell_uv(cell, (x + 1) / 2, (y + 1) / 2)
    normals = np.repeat(nn[None], 4, 0)
    m.add(p, normals, uv, [(0, 1, 3), (0, 3, 2)], (1, chance, wind), (CUT_OUT, roll), way)


def icosphere(splits):
    g = (1 + 5**0.5) / 2
    points = [(-1, g, 0), (1, g, 0), (-1, -g, 0), (1, -g, 0), (0, -1, g), (0, 1, g)]
    points += [(0, -1, -g), (0, 1, -g), (g, 0, -1), (g, 0, 1), (-g, 0, -1), (-g, 0, 1)]
    faces = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4)]
    faces += [(11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8)]
    faces += [(3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    points = [tuple(unit(x)) for x in points]
    for _ in range(splits):
        middle, finer = {}, []

        def between(a, b):
            key = (min(a, b), max(a, b))
            if key not in middle:
                points.append(tuple(unit(np.array(points[a]) + np.array(points[b]))))
                middle[key] = len(points) - 1
            return middle[key]

        for a, b, c in faces:
            ab, bc, ca = between(a, b), between(b, c), between(c, a)
            finer += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
        faces = finer
    return np.array(points), faces


def dark_core(m, clump, cell, scale=0.80, splits=1, wind=0.8, chance=0.5, size=1.0, dark=0.55):
    """Fills a clump with dark leaves, so that no sky shows through its middle."""
    v, f = icosphere(splits)
    v = v * (1 + rng.normal(0, 0.045, (len(v), 1)))
    p = clump.c + v * clump.r * scale
    corners = unit(v / clump.r)[f]
    n = np.repeat(corners.mean(1), 3, 0) * 0.3 + corners.reshape(-1, 3) * 0.7
    uv = []
    for tri in p[f]:
        e = unit(tri[1] - tri[0])
        g = unit(np.cross(np.cross(e, tri[2] - tri[0]), e))
        flat = tri - tri.mean(0)
        q = np.stack([flat @ e, flat @ g], 1) / size
        q = q * min(1.0, 0.30 / max(np.abs(q).max(), 1e-6))
        a = rng.uniform(0, 6.28)
        turn = np.array([[math.cos(a), math.sin(a)], [-math.sin(a), math.cos(a)]])
        uv.append(q @ turn * 0.8 + 0.5 + rng.uniform(-0.06, 0.06, 2))
    uv = np.concatenate(uv)
    corners = p[f].reshape(-1, 3)
    faces = np.arange(len(corners)).reshape(-1, 3)
    flag = (SOLID, rng.random())
    m.add(corners, n, cell_uv(cell, uv[:, 0], uv[:, 1]), faces, (dark, chance, wind), flag)


def crown(
    m,
    clumps,
    cells,
    size,
    density=1.0,
    core=0.80,
    cell_chances=None,
    wind=(0.35, 1.0),
    under=0.55,
    splits=1,
    blend=0.28,
    core_cell=None,
    dark=0.55,
):
    """Covers all clumps with leaf dabs and returns the shape of the whole crown."""
    low = min((c.c - c.r)[2] for c in clumps)
    high = max((c.c + c.r)[2] for c in clumps)
    centres = np.array([c.c for c in clumps])
    wide = np.ptp(centres[:, :2], axis=0) / 2 + 1.0
    whole = Clump(centres.mean(0), (*wide, (high - low) / 2))

    def wind_at(z):
        return wind[0] + (wind[1] - wind[0]) * (z - low) / max(0.01, high - low)

    for i, clump in enumerate(clumps):
        a, b, c = clump.r
        area = 4 * np.pi
        area *= ((a * b) ** 1.6 / 3 + (a * c) ** 1.6 / 3 + (b * c) ** 1.6 / 3) ** (1 / 1.6)
        dab = min(size, clump.r.mean() * 1.25)
        count = max(6, int(round(area / dab**2 * 2.6 * density)))
        turn = np.linalg.qr(rng.normal(size=(3, 3)))[0]
        for u in even_directions(count) @ turn:
            p = clump.c + u * clump.r * rng.uniform(0.80, 1.06)
            if any(o.holds(p, 0.80) for j, o in enumerate(clumps) if j != i):
                continue
            if u[2] < -0.25 and rng.random() > under:
                continue
            # smaller dabs near the outline: light catches single twigs there
            small = rng.random() < 0.42
            one = dab * (rng.uniform(0.62, 0.86) if small else rng.uniform(0.92, 1.22))
            strength = wind_at(p[2])
            at = p + unit(u) * (dab - one) * 0.35
            cell = rng.choice(cells, p=cell_chances)
            leaf_dab(m, at, unit(u / clump.r), one, cell, clump, whole, strength, blend)
        if core:
            dark_core(
                m,
                clump,
                cells[0] if core_cell is None else core_cell,
                core,
                splits if clump.r.mean() > 0.7 else 0,
                wind_at(clump.c[2]),
                rng.random(),
                size,
                dark,
            )
    return whole


# --- wood -------------------------------------------------------------------


def curve(a, b, count, lift=0.0, wobble=0.0):
    a, b = np.array(a, float), np.array(b, float)
    t = np.linspace(0, 1, count)[:, None]
    p = a + (b - a) * t
    p[:, 2] += lift * np.sin(np.pi * t[:, 0])
    d = rng.normal(0, wobble, (count, 3))
    d[0] = d[-1] = 0
    return p + d * np.array([1, 1, 0.4])


def skin(points, radii, edges, smooth, budget):
    """Blender's skin modifier turns the skeleton into one closed trunk."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    data = bpy.data.meshes.new("wood")
    data.from_pydata(points, edges, [])
    data.update()
    thing = bpy.data.objects.new("wood", data)
    bpy.context.scene.collection.objects.link(thing)
    bpy.context.view_layer.objects.active = thing
    thing.select_set(True)
    modifier = thing.modifiers.new("skin", "SKIN")
    modifier.branch_smoothing = 0.6
    modifier.use_smooth_shade = True
    for i, r in enumerate(radii):
        data.skin_vertices[0].data[i].radius = (r, r)
    data.skin_vertices[0].data[0].use_root = True
    if smooth:
        round_off = thing.modifiers.new("smooth", "SUBSURF")
        round_off.levels = round_off.render_levels = smooth
    solid = thing.evaluated_get(bpy.context.evaluated_depsgraph_get())
    result = solid.to_mesh()
    result.calc_loop_triangles()
    have = len(result.loop_triangles)
    if have > budget:
        solid.to_mesh_clear()
        thing.modifiers.new("budget", "DECIMATE").ratio = budget / have
        solid = thing.evaluated_get(bpy.context.evaluated_depsgraph_get())
        result = solid.to_mesh()
        result.calc_loop_triangles()
    p = np.array([v.co[:] for v in result.vertices])
    n = np.array([v.normal[:] for v in result.vertices])
    return p, n, np.array([t.vertices[:] for t in result.loop_triangles])


def bough_line(points, radii, steps=14):
    """A bough as a smooth line: places, direction, a side that never twists, length, radius."""
    q = np.array(points, float)
    ends = np.concatenate([[2 * q[0] - q[1]], q, [2 * q[-1] - q[-2]]])
    a, b, c, d = (ends[i : len(q) - 1 + i, None] for i in range(4))
    t = (np.arange(steps) / steps)[None, :, None]
    line = 2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t**2 + (3 * (b - c) + d - a) * t**3
    line = np.concatenate([line.reshape(-1, 3) / 2, q[-1:]])
    way = unit(np.gradient(line, axis=0))
    side = np.zeros_like(line)
    side[0] = unit(np.cross([0, 1, 0.0] if abs(way[0, 1]) < 0.9 else [1, 0, 0.0], way[0]))
    for i in range(1, len(line)):
        side[i] = unit(side[i - 1] - way[i] * (side[i - 1] @ way[i]))
    length = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
    thick = np.interp(np.arange(len(line)) / steps, np.arange(len(q)), radii)
    return line, way, side, length, thick


def bark_uv(p, f, paths):
    """Bark runs along each bough and once or more around it.

    A face takes its bough as a whole, the one that it lies closest to in terms
    of thickness. The bark of two boughs meets in a seam at the fork and never
    blends from one direction into the other. Between the boughs the bark of the
    trunk runs on up into the fork, so that the seam is no ring around the trunk.
    """
    lines = [bough_line(*path) for path in paths]
    middle = p[f].mean(1)
    far = [np.linalg.norm(middle[:, None] - x[0], axis=2) / np.maximum(x[4], 0.02) for x in lines]
    far = np.stack([d.min(1) for d in far])
    for i, (line, way, _, _, thick) in enumerate(lines[1:], 1):
        out = ((middle - line[0]) @ way[0]) / thick[0]
        far[i] += np.clip(0.9 - out, 0, 2) * (np.linalg.norm(middle - line[0], axis=1) < 4 * thick[0])
    chosen = far.argmin(0)
    uv = np.zeros((*f.shape, 2))
    for i, (line, way, side, length, thick) in enumerate(lines):
        mine = chosen == i
        x = p[f[mine]].reshape(-1, 3)
        if not len(x):
            continue
        k = np.linalg.norm(x[:, None] - line, axis=2).argmin(1)
        r = x - line[k]
        angle = np.arctan2((r * np.cross(way[k], side[k])).sum(1), (r * side[k]).sum(1)) / TURN
        angle = angle.reshape(-1, 3)
        angle = angle - np.round(angle - angle[:, :1])
        times = max(1, round(TURN * float(np.median(thick)) / BARK_WIDE))
        uv[mine, :, 0] = angle * times + i * 0.37
        along = length[k] + (r * way[k]).sum(1)
        uv[mine, :, 1] = along.reshape(-1, 3) / BARK_LONG + i * 0.61
    return uv.reshape(-1, 2)


def wood(paths, smooth=1, budget=2600):
    """paths: (points, radii) each; a path that starts on another one joins it."""
    points, edges, radii = [], [], []

    def find(p):
        d = [np.linalg.norm(np.array(v) - p) for v in points]
        i = int(np.argmin(d)) if d else -1
        return i if d and d[i] < 1e-4 else -1

    for path, path_radii in paths:
        last = None
        for p, r in zip(path, path_radii):
            i = find(np.array(p))
            if i < 0:
                points.append(tuple(map(float, p)))
                radii.append(float(r))
                i = len(points) - 1
            if last is not None and last != i:
                edges.append((last, i))
            last = i
    p, n, f = skin(points, radii, edges, smooth, budget)
    uv = bark_uv(p, f, paths)
    height = np.clip(p[f][..., 2] / max(1e-6, p[:, 2].max()), 0, 1).ravel()
    color = np.stack([np.ones(f.size), np.full(f.size, 0.5), height**2 * 0.5], -1)
    m = Mesh()
    faces = np.arange(f.size).reshape(-1, 3)
    m.add(p[f].reshape(-1, 3), n[f].reshape(-1, 3), uv, faces, color, (WOOD, 0.5))
    return m


# --- flowers, stems, blades -------------------------------------------------


def flower_head(
    m, c, n, r, cell, height=0.35, roll=0.0, chance=0.5, wind=1.0, light=1.0, grid=2, front=0.0
):
    """A curved card with a painted flower."""
    t, b = basis(n, roll)
    x, y = [v.ravel() for v in np.meshgrid(*[np.linspace(-1, 1, grid + 1)] * 2)]
    d = np.minimum(1, np.hypot(x, y))
    p = c + np.outer(x * r, t) + np.outer(y * r, b) - np.outer(height * r * d**1.6, unit(n))
    nn = unit(n)[None] * (1.15 - 0.35 * d[:, None])
    nn = nn + np.outer(x * 0.75, t) + np.outer(y * 0.75, b)
    way = np.tile([front, 0, 0, -1.0 if front else 0.0], (len(p), 1))
    uv = cell_uv(cell, (x + 1) / 2, (y + 1) / 2)
    m.add(
        p, nn, uv, grid_faces(grid, grid), (light, chance, wind), (CUT_OUT, rng.random()), way
    )


def rose(m, c, n, r, chance=0.5, wind=1.0, light=False, front=0.13):
    """An open rose: wide outer petals, a cup of inner petals and a closed heart.

    light=True: a single painted flower for roses that stand far away.
    """
    n = unit(n)
    a0 = rng.uniform(0, 6.28)
    t, b = basis(n)
    if light:
        flower_head(m, c + n * r * 0.15, n, r * 1.05, 10, 0.5, a0, chance, wind, front=front)
        return

    def ring(count, turn, profile, width, x0, tone, curl):
        for i in range(count):
            a = a0 + turn + i * TURN / count + rng.normal(0, 0.10)
            d = t * math.cos(a) + b * math.sin(a)
            s = np.cross(n, d)
            lift = rng.normal(0, 0.05)
            points, normals, uvs, colors = [], [], [], []
            for j, (out, high) in enumerate(profile):
                u = j / (len(profile) - 1)
                e = np.array(profile[min(len(profile) - 1, j + 1)])
                e = unit(e - np.array(profile[max(0, j - 1)]))
                up = n * e[0] - d * e[1]
                for v in (-1, 0, 1):
                    angle = v * width * r / max(out * r + 0.32 * r, 0.05 * r) * 0.55
                    dd = d * math.cos(angle) + s * math.sin(angle)
                    rise = (high + lift * u + curl * abs(v) * u) * r
                    side = s * v * width * r * 0.42
                    points.append(c + dd * (out - 0.06 * abs(v) * u) * r + side + n * rise)
                    normals.append(unit(up * 0.75 + n * 0.45 + d * 0.25 + s * v * 0.25))
                    uvs.append((x0 + 0.25 + 0.235 * v, u))
                    colors.append((tone[0] + (tone[1] - tone[0]) * u, chance, wind))
            uvs = np.array(uvs)
            uv = cell_uv(13, uvs[:, 0], uvs[:, 1])
            faces = grid_faces(2, len(profile) - 1)
            way = np.tile([front, 0, 0, -1.0], (len(points), 1))
            m.add(points, normals, uv, faces, np.array(colors), (CUT_OUT, rng.random()), way)

    ring(5, 0.0, ((0.10, -0.02), (0.66, 0.10), (1.10, 0.16)), 0.66, 0.0, (0.42, 1.0), -0.10)
    ring(5, 0.63, ((0.08, 0.02), (0.50, 0.30), (0.80, 0.56)), 0.56, 0.0, (0.40, 1.0), -0.05)
    ring(4, 0.20, ((0.05, 0.10), (0.34, 0.46), (0.46, 0.80)), 0.46, 0.5, (0.36, 0.96), 0.03)
    heart = c + n * r * 0.72
    flower_head(m, heart, n, r * 0.40, 10, 0.75, a0, chance, wind, 0.86, front=front)


def stem(m, a, b, width, wind=(0.0, 1.0)):
    """Two thin crossed strips from a to b."""
    a, b = np.array(a, float), np.array(b, float)
    middle = (a + b) / 2 + np.array([*rng.normal(0, 0.02, 2), 0])
    d = unit(b - a)
    s1 = unit(np.cross(d, (rng.normal(), rng.normal(), 0.1))) * width
    s2 = unit(np.cross(d, s1)) * width
    uv = cell_uv(15, np.array([0.6, 0.9] * 3), np.array([0, 0, 0.5, 0.5, 1, 1.0]))
    faces = [(0, 1, 3), (0, 3, 2), (2, 3, 5), (2, 5, 4)]
    light, sway = (0.45, 0.625, 0.8), (wind[0], (wind[0] + wind[1]) / 2, wind[1])
    color = np.array([(light[i // 2], 0.5, sway[i // 2]) for i in range(6)])
    for s in (s1, s2):
        p = [a - s, a + s, middle - s * 0.8, middle + s * 0.8, b - s * 0.6, b + s * 0.6]
        m.add(p, [UP] * 6, uv, faces, color, (SOLID, 0.5))


def blade(
    m, p, toward, length, width, cell, arch=0.55, parts=3, up=0.7, x1=1.0, dark=0.5, lift=1.15
):
    """A leaf or frond that grows out of the ground and bends over."""
    chance = rng.random()
    toward = unit(np.array([toward[0], toward[1], 0.0]))
    side = np.array([-toward[1], toward[0], 0])
    q = np.array(p, float)
    points, normals, uvs, colors = [], [], [], []
    for j in range(parts + 1):
        u = j / parts
        angle = lift - arch * u * 1.6
        if j:
            q = q + (toward * math.cos(angle) + UP * math.sin(angle)) * length / parts
        for x in (0, 1):
            points.append(q + side * (x - 0.5) * width)
            normals.append(unit(UP * up - toward * (1 - up) * 0.3 + side * (x - 0.5) * 0.5))
            uvs.append((x1 * x, u))
            colors.append((dark + (1 - dark) * u, chance, u))
    uvs = np.array(uvs)
    uv = cell_uv(cell, uvs[:, 0], uvs[:, 1])
    flag = (CUT_OUT, rng.random())
    m.add(points, normals, uv, grid_faces(1, parts), np.array(colors), flag)
