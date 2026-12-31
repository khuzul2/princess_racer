"""The pony's chest ruff: two sheets of long fur around the front of the neck, one over the other, that end below in pointed
tufts (module C of its approved sheet). Shape and picture come from the same points, so every drawn line starts at a notch.

A place on a sheet is (angle around the neck in degrees, row of the approved sheet in pixels); 0 degrees is the middle of
the chest. The lists hold one half, the other is its mirror image. Used by `ground_styles.py` and `build_ground_mounts.py`.
"""
import math

import numpy as np

from ground_hair import HairMesh, _save, chain_weight, curve, smoothstep, unit

# Ends of the tufts from the middle to the side, after each of them the notch beyond it. The last end closes the sheet
LOWER = ((0, 427), (14.5, 415.5), (19, 421.5), (33, 406.5), (37, 415), (49.5, 397), (52.5, 406), (62, 386), (68, 394.5))
UPPER = ((0, 405.5), (16, 392.5), (21, 398.5), (36, 382.5), (40.5, 390), (52.5, 372), (56, 379.5), (64, 361), (73, 368.5))
LOWER_TOP, UPPER_TOP = ((0, 391), (35, 385), (62, 373)), ((0, 370), (35, 364), (63, 351))  # where the fur grows out of the skin
RINGS = ((0.0, -1.4, -1.4), (0.50, 4.4, 2.9), (1.0, 2.8, 1.7))  # share of the way down, lift of ends and notches
OVER = 2.6  # how far the upper sheet lies over the lower one
WIDE = 76.0  # half width of the picture in degrees
SPAN = ((342.0, 412.0), (360.0, 434.0))  # rows of the sheet that the two halves of the picture show, upper sheet first
DEGREE = 0.56  # pixels of the sheet in one degree at the middle of the neck


def _edge(ends):
    """The lower edge with a round belly on the three inner tufts: (angle, row, 0 for an end, 1 for a notch, 0.5 between)."""
    out = []
    for i, (a, s) in enumerate(ends):
        out.append((a, s, i % 2))
        if i in (0, 2, 4) and i + 1 < len(ends):
            b, r = ends[i + 1]
            out.append((0.45 * a + 0.55 * b + 1.2, 0.45 * s + 0.55 * r + 1.0, 0.5))
    return out


def _bow(a, t):
    """The hair falls in a bow: it leaves its place at the edge outward on the way up and comes back toward the root."""
    return a + 7.0 * math.exp(-(((a - 14.0) / 22.0) ** 2)) * (a > 0) * math.sin(math.pi * min(1.0, (1.0 - t) * 1.15)) + 2.0 * (a / 70.0) * (1.0 - t)


def _way(end, top, ts):
    """The way of the hair from the root (0) to a point of the edge (1), as (angle, row)."""
    a, s = end
    first, slant = float(np.interp(_bow(a, 0.0), *zip(*top))), max(0.0, _bow(a, 0.0) - top[-1][0])
    return np.array([(_bow(a, t) - slant * (1.0 - t), first + (s - first) * t) for t in ts])


def build(c, chains):
    """The ruff as one mesh; adds its spring chain in front of the chest to `chains`."""
    k, mesh, chest = c.k, HairMesh(), []
    for row in (384, 404, 424):
        z = c.t.at(0, row)[2]
        chest.append((0.0, c.surf.front(0.0, z) + 5 * k, z))
    chains.append(("ManeDynBrisket", "Chest", chest))
    weight = chain_weight(c.skin, "ManeDynBrisket", 2, start=0.25, gain=0.28)
    axis = c.t.at(414, 400)[1]

    def outward(p):
        return unit((p[0], p[1] - axis, 0.0))

    def place(a, s, lift):
        way = np.array([math.sin(math.radians(a)), math.cos(math.radians(a)), 0.0])
        skin = c.surf._ray(np.array([0.0, axis, c.t.at(0, s)[2]]) + way * 62 * k, -way)  # from behind the chin
        return skin + way * lift * k

    for half, (ends, top, over) in enumerate(((UPPER, UPPER_TOP, OVER), (LOWER, LOWER_TOP, 0.0))):
        first, last = SPAN[half]
        edge = _edge(ends)
        columns = [(-1, *e) for e in reversed(edge[1:])] + [(1, *e) for e in edge]
        base, m, uv = len(mesh.verts), len(RINGS) + 1, []
        for side, a, s, kind in columns:
            way = _way((a, s), top, [t for t, _, _ in RINGS] + [0.80])
            thin = 0.45 if a == ends[-1][0] else 1.0  # the outer end lies closer to the skin
            for r, (t, end, notch) in enumerate(RINGS):
                b, row = way[r]
                lift = end + (notch - end) * kind
                p = place(side * b, row, lift * thin + over * smoothstep(0.1, 0.5, t) * thin if lift > 0 else lift)
                mesh.verts.append(p)
                mesh._attr(p, t, outward, weight, 1, r)
                uv.append((0.5 + side * b / (2 * WIDE), (half + (row - first) / (last - first)) / 2))
            p = place(side * way[-1][0], way[-1][1], 0.3 + 0.4 * over * thin)  # the hem, turned in under the edge
            mesh.verts.append(p)
            mesh._attr(p, 0.8, outward, weight, 1, 2)
            uv.append((0.5 + side * a / (2 * WIDE), (half + (s + 5.0 - first) / (last - first)) / 2))
        for j in range(len(columns) - 1):
            for r in range(m - 1):
                f = [base + j * m + r, base + j * m + r + 1, base + (j + 1) * m + r + 1, base + (j + 1) * m + r]
                q = [mesh.verts[v] for v in f]
                under = r == m - 2
                if (float(np.cross(q[2] - q[0], q[3] - q[1]) @ outward(sum(q) / 4)) < 0) != under:
                    f.reverse()
                mesh.faces.append(tuple(f))
                mesh.uvs.append(([uv[v - base] for v in f], 0.75, under))
        mesh.locks += 1
    return mesh


def paint(path, *, seed=29, size=1024, light=0.40, shade=0.36, line=0.86):
    """Draw both sheets, the upper one in the upper half, in the way of `ground_hair.paint_strands`: red is the tone from the
    colour of the root (0.18) to that of the tip (0.62), green above red is light, blue below red is shade and ink."""
    rng = np.random.default_rng(seed)
    w, h = size, size // 2
    img = np.zeros((size, size, 3))
    a = np.repeat(((np.arange(w) + 0.5) / w * 2 - 1)[None, :] * WIDE, h, axis=0)
    for half, (ends, top) in enumerate(((UPPER, UPPER_TOP), (LOWER, LOWER_TOP))):
        first, last = SPAN[half]
        s = np.repeat((first + (np.arange(h) + 0.5) / h * (last - first))[:, None], w, axis=1)
        dark, warm, lit, near = np.zeros((h, w)), np.zeros((h, w)), np.zeros((h, w)), np.full((h, w), 99.0)

        def stroke(points, wide, much, side=0, reach=5.0, into=None):
            """A drawn line along `points`, wide at its first one, and with `side` the shade beside it."""
            points = curve([(x, y, 0.0) for x, y in points], np.linspace(0, 1, 18))[:, :2]
            lo, hi = points.min(axis=0) - (14, 8), points.max(axis=0) + (14, 8)
            x0, x1 = (int(np.clip((v / WIDE + 1) / 2 * w, 0, w)) for v in (lo[0], hi[0]))
            y0, y1 = (int(np.clip((v - first) / (last - first) * h, 0, h)) for v in (lo[1], hi[1]))
            if x1 <= x0 or y1 <= y0:
                return
            box = np.s_[y0:y1, x0:x1]
            d, x, at = np.full((y1 - y0, x1 - x0), 99.0), np.zeros((y1 - y0, x1 - x0)), np.zeros((y1 - y0, x1 - x0))
            for i in range(len(points) - 1):
                p, q = points[i] * (DEGREE, 1), points[i + 1] * (DEGREE, 1)
                px, py = a[box] * DEGREE - p[0], s[box] - p[1]
                u = np.clip((px * (q - p)[0] + py * (q - p)[1]) / max(1e-9, float((q - p) @ (q - p))), 0, 1)
                dx, dy = px - u * (q - p)[0], py - u * (q - p)[1]
                e = np.hypot(dx, dy)
                closer = e < d
                d, x, at = np.where(closer, e, d), np.where(closer, dx, x), np.where(closer, (i + u) / (len(points) - 1), at)
            thick = wide * (0.22 + 0.78 * (1.0 - at) ** 1.3)
            mark = much * smoothstep(0.0, 0.5, 1.0 - at) * (1.0 - smoothstep(0.45 * thick, 1.2 * thick, d))
            goal = dark if into is None else into
            goal[box] = np.maximum(goal[box], mark)
            if side:
                beyond = smoothstep(-0.5, 0.5, side * x)  # the tuft beyond the line lies under the one before it
                soft = (1.0 - np.clip(d / reach, 0, 1)) ** 1.5 * smoothstep(0.0, 0.7, 1.0 - at)
                warm[box] = np.maximum(warm[box], soft * (0.30 + 0.70 * beyond))
                near[box] = np.minimum(near[box], d + 5.0 * at)

        ways = [_way(e, top, np.linspace(1.0, 0.0, 12)) for e in ends]
        for sgn in (-1, 1):
            for i in range(1, len(ends), 2):  # from each notch up between the tufts
                stroke(ways[i][: rng.integers(8, 10)] * (sgn, 1), 0.85, line, side=sgn)
            for i in range(0, len(ends) - 2, 2):  # hairs: dark ones that open the end of a tuft, light ones on its bulge
                inner, outer = ways[max(0, i - 1)] * ((-1, 1) if i == 0 else (1, 1)), ways[i + 1]
                for share, begin, steps, wide, much, goal in ((0.34, 1, 5, 0.42, 0.62 * line, None), (0.62, 1, 6, 0.36, 0.55 * line, None), (0.80, 3, 4, 0.26, 0.40 * line, None),
                                                              (0.30, 4, 4, 0.9, 1.0, lit), (0.52, 3, 6, 1.1, 1.0, lit), (0.72, 5, 4, 0.8, 0.8, lit)):
                    if i == 0 and sgn < 0:
                        share += 0.09
                    share += rng.uniform(-0.05, 0.05)
                    lane = ways[i] + (inner + (outer - inner) * share - ways[i]) * np.linspace(0.45, 1.0, 12)[:, None] ** 0.8
                    stroke(lane[begin : begin + steps] * (sgn, 1), wide, much, into=goal)
        x, y, _ = zip(*_edge(ends))
        inside = np.interp(np.abs(a), x, y) - s  # rows above the edge
        dark = np.maximum(dark, 0.50 * line * (1.0 - smoothstep(0.0, 0.9, inside)))
        warm = np.maximum(warm, 0.50 * (1.0 - smoothstep(0.0, 8.0, inside)))
        if half:  # in the shade of the sheet above it
            x, y, _ = zip(*_edge(UPPER))
            below = s - np.interp(np.abs(a), x, y)
            warm = np.maximum(warm, 1.0 - smoothstep(0.5, 8.0, below))
            dark = np.maximum(dark, 0.34 * (1.0 - smoothstep(-1.0, 4.0, below)))
            lit = lit * smoothstep(3.0, 8.0, below)
        root = np.interp(np.abs(a), *zip(*top))
        body = smoothstep(1.5, 6.0, np.minimum(near, inside * 0.8 + 1.0)) * smoothstep(3.0, 12.0, s - root)
        tone = 0.45 + 0.13 * body - 0.25 * warm - (0.05 if half else 0.0)
        dim = 1.0 - (1.0 - shade * warm) * (1.0 - dark)
        glow = light * (0.8 if half else 1.0) * (0.45 * body + 0.55 * lit * (0.3 + 0.7 * body))
        img[half * h : (half + 1) * h] = np.stack([tone, tone + (1.0 - tone) * glow, tone * (1.0 - np.clip(dim, 0, 0.96))], axis=2)
    _save(img, path)
