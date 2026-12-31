"""Chest ruffs of pony and kirin: two sheets of long fur around the front of the neck, one over the other, that end below in
pointed tufts (module C of their approved sheets). Shape and picture come from the same points, so every drawn line starts at
a notch.

A place on a sheet is (angle around the neck in degrees, row of the approved sheet in pixels); 0 degrees is the middle of
the chest. The lists hold one half, the other is its mirror image. Used by `ground_styles.py` and `build_ground_mounts.py`.
"""
import math

import numpy as np

from ground_hair import HairMesh, _save, chain_weight, curve, smoothstep, unit


def _pony_bow(a, t):
    return a + 7.0 * math.exp(-(((a - 14.0) / 22.0) ** 2)) * (a > 0) * math.sin(math.pi * min(1.0, (1.0 - t) * 1.15)) + 2.0 * (a / 70.0) * (1.0 - t)


def _kirin_bow(a, t):
    front = min(1.0, a / 12.0) * float(1.0 - smoothstep(35.0, 75.0, a))
    return a + 17.0 * front * (1.0 - t) ** 0.8 - 7.0 * float(smoothstep(62.0, 90.0, a)) * (1.0 - t)


# ends      ends of the tufts from the middle to the side, after each of them the notch beyond it; the last end closes the sheet
# top       where the fur grows out of the skin
# span      rows of the approved sheet that this half of the picture shows
# bellies   number of tufts, from the middle, whose edge is round; `belly` says by how many pixels
# flat      share of the lift at an angle
# rings     share of the way down, lift of ends and notches      over  how far the upper sheet lies over the lower one
# wide      half width of the picture in degrees                 degree  pixels of the sheet in one degree at the middle of the neck
# bow       the hair falls in a bow: it leaves its place at the edge outward on the way up and comes back toward the root
# tufts     single tufts: angle and row of root and tip, half width in degrees, lift in the middle and at the tip
# light, shade, line  strength of the painted light, the soft shade and the lines     long  steps of 12 that a line runs up from a notch
# reach     width of the shade beside such a line in pixels of the sheet      hairs  strength of the short dark lines as a share
# strokes   more lines on the tufts, from their lower end up    ochre  how far lines take the colour of the root    soft  shade below the upper sheet
# rim       shade along the lower edge      notch  thickness of the lines that run up from the notches
RUFFS = {
    "mount_pony": dict(
        upper=dict(ends=((0, 405.5), (16, 392.5), (21, 398.5), (36, 382.5), (40.5, 390), (52.5, 372), (56, 379.5), (64, 361), (73, 368.5)), top=((0, 370), (35, 364), (63, 351)), span=(342.0, 412.0)),
        lower=dict(ends=((0, 427), (14.5, 415.5), (19, 421.5), (33, 406.5), (37, 415), (49.5, 397), (52.5, 406), (62, 386), (68, 394.5)), top=((0, 391), (35, 385), (62, 373)), span=(360.0, 434.0)),
        rings=((0.0, -1.4, -1.4), (0.50, 4.4, 2.9), (1.0, 2.8, 1.7)), over=2.6, wide=76.0, degree=0.56, bellies=3, belly=1.0, bow=_pony_bow, flat=lambda a: 1.0, chest=(384, 404, 424), seed=29, tufts=(),
        light=0.40, shade=0.36, line=0.86, hairs=1.0, long=(8, 10), reach=5.0),
    "mount_kirin": dict(
        upper=dict(ends=((0, 427.5), (12, 414), (16, 418.5), (26, 405.5), (30, 410.5), (39.5, 398.5), (43.5, 403.5), (53, 391.5), (57, 397), (66.5, 386), (70.5, 391.5), (79, 381), (85, 387)), top=((0, 384), (40, 379), (66, 370), (87, 373)), span=(362.0, 434.0),
                   strokes=(((3, 420), (6, 411), (5, 401)), ((14, 409), (17, 400), (14, 391)), ((29, 402), (32, 393), (30, 385)), ((21, 404), (23, 396), (20, 387)), ((44, 396), (47, 388), (46, 380)),
                            ((1, 412), (3, 404), (2, 397)), ((9, 406), (11, 399), (9, 392)), ((36, 397), (38, 390), (36, 383)))),
        lower=dict(ends=((0, 446.5), (17.5, 432.5), (22, 437.5), (32, 425), (36, 430.5), (46, 417), (50, 422.5), (59.5, 408.5), (63.5, 414), (73, 400.5), (77, 406), (84.5, 394.5), (89, 400)), top=((0, 404), (40, 390), (68, 374), (87, 372)), span=(370.0, 452.0),
                   strokes=(((4, 440), (8, 431), (7, 423)), ((11, 435), (14, 428), (12, 421)), ((22, 431), (26, 423), (26, 416)), ((36, 424), (40, 416), (41, 408)), ((50, 416), (54, 408), (55, 400))), rings=((0.0, -1.6, -1.6), (0.52, 9.4, 8.2), (1.0, 5.6, 3.0))),
        rings=((0.0, -1.6, -1.6), (0.52, 8.4, 7.4), (1.0, 8.2, 4.6)), over=3.2, wide=100.0, degree=0.68, bellies=4, belly=2.0, bow=_kirin_bow, flat=lambda a: 1.25 - 0.72 * float(smoothstep(18.0, 85.0, a)), chest=(392, 415, 440), seed=31,
        tufts=((74, 387, 70, 366.5, 9.5, 6.0, 5.0), (8, 387, 13, 411.0, 7.0, 15.0, 18.0)), light=0.46, shade=0.06, line=0.54, hairs=0.55, long=(7, 10), reach=3.0, ochre=0.55, soft=0.45, rim=0.12, notch=0.62),
}


def _edge(d, ends):
    """The lower edge with a round belly on the inner tufts: (angle, row, 0 for an end, 1 for a notch, 0.5 between)."""
    out = []
    for i, (a, s) in enumerate(ends):
        out.append((a, s, i % 2))
        if i % 2 == 0 and i < 2 * d["bellies"] and i + 1 < len(ends):
            b, r = ends[i + 1]
            out.append((0.45 * a + 0.55 * b + 1.2, 0.45 * s + 0.55 * r + (d["belly"] if i else 1.0), 0.5))
    return out


def _way(end, top, ts, bow):
    """The way of the hair from the root (0) to a point of the edge (1), as (angle, row)."""
    a, s = end
    first, slant = float(np.interp(bow(a, 0.0), *zip(*top))), max(0.0, bow(a, 0.0) - top[-1][0])
    return np.array([(bow(a, t) - slant * (1.0 - t), first + (s - first) * t) for t in ts])


def build(c, chains, mount_id):
    """The ruff as one mesh; adds its spring chain in front of the chest to `chains`."""
    d, k, mesh, chest = RUFFS[mount_id], c.k, HairMesh(), []
    wide = d["wide"]
    for row in d["chest"]:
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

    for half, (sheet, over) in enumerate(((d["upper"], d["over"]), (d["lower"], 0.0))):
        ends, top, (first, last), rings = sheet["ends"], sheet["top"], sheet["span"], sheet.get("rings", d["rings"])
        edge = _edge(d, ends)
        columns = [(-1, *e) for e in reversed(edge[1:])] + [(1, *e) for e in edge]
        base, m, uv = len(mesh.verts), len(rings) + 1, []
        for side, a, s, kind in columns:
            way = _way((a, s), top, [t for t, _, _ in rings] + [0.80], d["bow"])
            thin = (0.45 if a == ends[-1][0] else 1.0) * d["flat"](a)  # the outer end lies closer to the skin
            for r, (t, end, notch) in enumerate(rings):
                b, row = way[r]
                lift = end + (notch - end) * kind
                p = place(side * b, row, lift * thin + over * smoothstep(0.1, 0.5, t) * thin if lift > 0 else lift)
                mesh.verts.append(p)
                mesh._attr(p, t, outward, weight, 1, r)
                uv.append((0.5 + side * b / (2 * wide), (half + (row - first) / (last - first)) / 2))
            p = place(side * way[-1][0], way[-1][1], 0.3 + 0.4 * over * thin)  # the hem, turned in under the edge
            mesh.verts.append(p)
            mesh._attr(p, 0.8, outward, weight, 1, 2)
            uv.append((0.5 + side * a / (2 * wide), (half + (s + 5.0 - first) / (last - first)) / 2))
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

    first, last = d["upper"]["span"]
    low = d["upper"]["ends"][0][1]
    for a0, s0, a1, s1, half, middle, end in d["tufts"]:  # with the picture of the middle tuft of the upper sheet
        a2, s2 = 0.45 * a0 + 0.55 * a1, 0.45 * s0 + 0.55 * s1
        points = [(a0 - half, s0, -1.0, -1, -26.0, 0), (a0, s0, 0.6 * middle, 0, -26.0, 0), (a0 + half, s0, -1.0, 1, -26.0, 0),
                  (a2 - 0.8 * half, s2, 0.55 * middle, -1, -12.0, 1), (a2, s2, middle, 0, -12.0, 1), (a2 + 0.8 * half, s2, 0.55 * middle, 1, -12.0, 1), (a1, s1, end, 0, -0.5, 2)]
        for side in (-1, 1):
            base = len(mesh.verts)
            for a, s, lift, _, _, ring in points:
                p = place(side * a, s, lift + (0.6 * d["over"] if lift > 0 else 0.0))
                mesh.verts.append(p)
                mesh._attr(p, ring / 2, outward, weight, 1, ring)
            for f, under in (((0, 1, 4, 3), False), ((1, 2, 5, 4), False), ((3, 4, 6), False), ((4, 5, 6), False), ((0, 3, 5, 2), True), ((3, 6, 5), True)):
                q = [mesh.verts[base + i] for i in f]
                if (float(np.cross(q[1] - q[0], q[2] - q[0]) @ outward(sum(q) / len(q))) < 0) != under:
                    f = f[::-1]
                mesh.faces.append(tuple(base + i for i in f))
                mesh.uvs.append(([(0.5 + side * points[i][3] * 11.0 / (2 * wide), (low + points[i][4] - first) / (last - first) / 2) for i in f], 0.75, under))
            mesh.locks += 1
    return mesh


def paint(path, mount_id, *, size=1024):
    """Draw both sheets, the upper one in the upper half, in the way of `ground_hair.paint_strands`: red is the tone from the
    colour of the root (0.18) to that of the tip (0.62), green above red is light, blue below red is shade and ink."""
    d = RUFFS[mount_id]
    wide, degree, rng = d["wide"], d["degree"], np.random.default_rng(d["seed"])
    light, shade, line = d["light"], d["shade"], d["line"]
    hair = d["hairs"] * line
    w, h = size, size // 2
    img = np.zeros((size, size, 3))
    a = np.repeat(((np.arange(w) + 0.5) / w * 2 - 1)[None, :] * wide, h, axis=0)
    for half, sheet in enumerate((d["upper"], d["lower"])):
        ends, top, (first, last) = sheet["ends"], sheet["top"], sheet["span"]
        s = np.repeat((first + (np.arange(h) + 0.5) / h * (last - first))[:, None], w, axis=1)
        dark, warm, lit, near = np.zeros((h, w)), np.zeros((h, w)), np.zeros((h, w)), np.full((h, w), 99.0)

        def stroke(points, thick, much, side=0, reach=5.0, into=None):
            """A drawn line along `points`, `thick` at its first one, and with `side` the shade beside it."""
            points = curve([(x, y, 0.0) for x, y in points], np.linspace(0, 1, 18))[:, :2]
            lo, hi = points.min(axis=0) - (14, 8), points.max(axis=0) + (14, 8)
            x0, x1 = (int(np.clip((v / wide + 1) / 2 * w, 0, w)) for v in (lo[0], hi[0]))
            y0, y1 = (int(np.clip((v - first) / (last - first) * h, 0, h)) for v in (lo[1], hi[1]))
            if x1 <= x0 or y1 <= y0:
                return
            box = np.s_[y0:y1, x0:x1]
            d, x, at = np.full((y1 - y0, x1 - x0), 99.0), np.zeros((y1 - y0, x1 - x0)), np.zeros((y1 - y0, x1 - x0))
            for i in range(len(points) - 1):
                p, q = points[i] * (degree, 1), points[i + 1] * (degree, 1)
                px, py = a[box] * degree - p[0], s[box] - p[1]
                u = np.clip((px * (q - p)[0] + py * (q - p)[1]) / max(1e-9, float((q - p) @ (q - p))), 0, 1)
                dx, dy = px - u * (q - p)[0], py - u * (q - p)[1]
                e = np.hypot(dx, dy)
                closer = e < d
                d, x, at = np.where(closer, e, d), np.where(closer, dx, x), np.where(closer, (i + u) / (len(points) - 1), at)
            swell = thick * (0.22 + 0.78 * (1.0 - at) ** 1.3)
            mark = much * smoothstep(0.0, 0.5, 1.0 - at) * (1.0 - smoothstep(0.45 * swell, 1.2 * swell, d))
            goal = dark if into is None else into
            goal[box] = np.maximum(goal[box], mark)
            if side:
                beyond = smoothstep(-0.5, 0.5, side * x)  # the tuft beyond the line lies under the one before it
                soft = (1.0 - np.clip(d / reach, 0, 1)) ** 1.5 * smoothstep(0.0, 0.7, 1.0 - at)
                warm[box] = np.maximum(warm[box], soft * (0.30 + 0.70 * beyond))
                near[box] = np.minimum(near[box], d + 5.0 * at)

        ways = [_way(e, top, np.linspace(1.0, 0.0, 12), d["bow"]) for e in ends]
        for sgn in (-1, 1):
            for i in range(1, len(ends), 2):  # from each notch up between the tufts
                stroke(ways[i][: rng.integers(*d["long"])] * (sgn, 1), d.get("notch", 0.85), line, side=sgn, reach=d["reach"])
            for points in sheet.get("strokes", ()):
                stroke(np.array(points, float) * (sgn, 1), 0.55, 0.85 * line)
            for i in range(0, len(ends) - 2, 2):  # hairs: dark ones that open the end of a tuft, light ones on its bulge
                inner, outer = ways[max(0, i - 1)] * ((-1, 1) if i == 0 else (1, 1)), ways[i + 1]
                for share, begin, steps, thick, much, goal in ((0.34, 1, 5, 0.42, 0.62 * hair, None), (0.62, 1, 6, 0.36, 0.55 * hair, None), (0.80, 3, 4, 0.26, 0.40 * hair, None),
                                                              (0.30, 4, 4, 0.9, 1.0, lit), (0.52, 3, 6, 1.1, 1.0, lit), (0.72, 5, 4, 0.8, 0.8, lit)):
                    if i == 0 and sgn < 0:
                        share += 0.09
                    share += rng.uniform(-0.05, 0.05)
                    lane = ways[i] + (inner + (outer - inner) * share - ways[i]) * np.linspace(0.45, 1.0, 12)[:, None] ** 0.8
                    stroke(lane[begin : begin + steps] * (sgn, 1), thick, much, into=goal)
        x, y, _ = zip(*_edge(d, ends))
        inside = np.interp(np.abs(a), x, y) - s  # rows above the edge
        dark = np.maximum(dark, 0.50 * line * (1.0 - smoothstep(0.0, 0.9, inside)))
        warm = np.maximum(warm, d.get("rim", 0.50) * (1.0 - smoothstep(0.0, 8.0, inside)))
        if half:  # in the shade of the sheet above it
            x, y, _ = zip(*_edge(d, d["upper"]["ends"]))
            below = s - np.interp(np.abs(a), x, y)
            warm = np.maximum(warm, d.get("soft", 1.0) * (1.0 - smoothstep(0.5, 8.0, below)))
            dark = np.maximum(dark, d.get("soft", 1.0) * 0.34 * (1.0 - smoothstep(-1.0, 4.0, below)))
            lit = lit * smoothstep(3.0, 8.0, below)
        root = np.interp(np.abs(a), *zip(*top))
        warm = np.maximum(warm, d.get("ochre", 0.0) * np.clip(dark / max(line, 1e-6), 0.0, 1.0))
        body = smoothstep(1.5, 6.0, np.minimum(near, inside * 0.8 + 1.0)) * smoothstep(3.0, 12.0, s - root)
        tone = 0.45 + 0.13 * body - 0.25 * warm - (0.05 if half else 0.0)
        dim = 1.0 - (1.0 - shade * warm) * (1.0 - dark)
        glow = light * (0.8 if half else 1.0) * (0.45 * body + 0.55 * lit * (0.3 + 0.7 * body))
        img[half * h : (half + 1) * h] = np.stack([tone, tone + (1.0 - tone) * glow, tone * (1.0 - np.clip(dim, 0, 0.96))], axis=2)
    _save(img, path)
