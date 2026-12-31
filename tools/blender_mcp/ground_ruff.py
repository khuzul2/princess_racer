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
    front = min(1.0, a / 14.0) * float(1.0 - smoothstep(60.0, 95.0, a))
    return a + 6.0 * front * math.sin(math.pi * min(1.0, 1.1 * (1.0 - t)))


# Two ways to give a sheet. `ends` is for plain tufts with a straight side: the end of each tuft from the middle to the side,
# after each of them the notch beyond it; the last end closes the sheet. `teeth` is traced from the approved sheet: for each
# tuft (notch before it), tip with how many pixels it stands out, and its round side down to the next notch.
# top       where the fur grows out of the skin
# span      rows of the approved sheet that this half of the picture shows
# lines     with `teeth`: drawn lines as (points from the notch up, thickness, strength, 1 with shade beside it)
# bellies   with `ends`: number of tufts, from the middle, whose edge is round; `belly` says by how many pixels
# flat      share of the lift at an angle
# rings     share of the way down, lift of ends and notches      over  how far the upper sheet lies over the lower one
# wide      half width of the picture in degrees                 degree  pixels of the sheet in one degree at the middle of the neck
# bow       the hair falls in a bow: it leaves its place at the edge outward on the way up and comes back toward the root
# tufts     single tufts: angle and row of root and tip, half width in degrees, lift at the root, in the middle and at the tip
# light, shade, line  strength of the painted light, the soft shade and the lines
# reach     width of the shade beside a line in pixels of the sheet      ochre  how far lines take the colour of the root
# hairs, long  with `ends`: strength of the short dark lines as a share, and steps of 12 that a line runs up from a notch
# soft      shade below the upper sheet      fade  rows at the root that are pale like the skin
RUFFS = {
    "mount_pony": dict(
        upper=dict(teeth=(((0, 406.5, 2), (6.5, 403.0), (12.0, 398.8)),
                          ((17.0, 393.5), (20.5, 400.4, 4), (28.0, 395.6), (33.5, 388.8)),
                          ((36.5, 383.0), (40.0, 391.4, 3), (47.0, 385.8), (51.5, 378.8)),
                          ((54.0, 372.5), (57.5, 380.8, 2), (63.5, 374.8), (68.0, 367.6)),
                          ((71.0, 360.0),)),
                   top=((0, 370), (35, 364), (63, 351)), span=(342.0, 412.0),
                   lines=((((17.0, 393.5), (20.2, 388), (21.2, 381.5), (20.0, 375.5)), 0.70, 0.9, 1), (((1.6, 405.0), (7.4, 399.6), (10.6, 393), (10.8, 386)), 0.50, 0.7, 0),
                          (((36.5, 383), (38.8, 377), (38.6, 370.5)), 0.65, 0.9, 1), (((23.5, 398.6), (30.2, 393.0), (33.4, 386), (33.0, 379)), 0.50, 0.7, 0),
                          (((54, 372.5), (55.2, 367), (54.0, 361)), 0.55, 0.9, 1), (((43, 389.2), (49.0, 383.0), (51.2, 376), (50.4, 369.5)), 0.45, 0.65, 0))),
        lower=dict(teeth=(((0, 427.5, 2), (5.5, 424.4), (10.5, 420.4)),
                          ((14.5, 415.5), (18.0, 423.2, 4), (25.5, 418.6), (30.5, 412.2)),
                          ((33.5, 406.5), (37.0, 416.4, 3), (44.0, 410.6), (48.0, 403.6)),
                          ((50.0, 397.0), (53.5, 407.2, 2), (59.5, 400.8), (63.5, 393.4)),
                          ((66.0, 385.0),)),
                   top=((0, 391), (35, 385), (62, 373)), span=(360.0, 434.0),
                   lines=((((14.5, 415.5), (17.2, 410), (18.0, 404), (16.8, 398)), 0.70, 0.9, 1), (((1.4, 426.0), (6.6, 420.6), (9.4, 414), (9.6, 407)), 0.50, 0.7, 0),
                          (((33.5, 406.5), (35.6, 401), (35.4, 395)), 0.65, 0.9, 1), (((21.0, 421.4), (27.8, 415.8), (31.0, 409), (30.8, 402)), 0.50, 0.7, 0),
                          (((50, 397), (51.2, 391.5), (50.2, 385.5)), 0.55, 0.9, 1), (((40, 414.2), (46.0, 408.0), (48.4, 401), (47.8, 394)), 0.45, 0.65, 0),
                          (((56, 405.2), (61.2, 398.6), (63.0, 391.5)), 0.40, 0.65, 0))),
        rings=((0.0, -1.4, -1.4), (0.50, 4.6, 3.6), (1.0, 3.2, 1.3)), over=2.6, wide=76.0, degree=0.56, bow=_pony_bow, flat=lambda a: 1.08 - 0.55 * float(smoothstep(20.0, 72.0, a)), chest=(384, 404, 424), seed=29,
        tufts=(), light=0.42, shade=0.14, line=0.62, reach=3.6, ochre=0.6, soft=0.6, fade=11.0),
    "mount_kirin": dict(
        upper=dict(teeth=(((0, 427.5, 2), (5.0, 424.4), (10.0, 421.4)),
                          ((14.5, 415.0), (15.6, 422.8, 6), (24.0, 419.4), (31.5, 413.4)),
                          ((36.5, 404.0), (37.6, 412.8, 4), (46.5, 408.8), (54.0, 402.2)),
                          ((58.5, 392.5), (59.8, 401.8, 3), (68.0, 397.2), (74.5, 390.2)),
                          ((79.0, 381.0),)),
                   top=((0, 384), (40, 379), (62, 372.5), (87, 380)), span=(362.0, 434.0),
                   lines=((((14.5, 415), (18.0, 409), (20.0, 402.5), (19.6, 395.5), (17.5, 389)), 0.85, 0.9, 1), (((1.2, 426.4), (6.0, 421.0), (10.6, 414), (12.0, 407), (11.2, 400)), 0.6, 0.7, 0),
                          (((36.5, 404), (39.6, 397.5), (40.8, 391), (39.5, 384.5)), 0.8, 0.9, 1), (((17.5, 421.8), (25.5, 416), (30, 409), (31.4, 401.5), (29.6, 394), (26, 387.5)), 0.8, 0.85, 1),
                          (((58.5, 392.5), (60.6, 386.5), (60.4, 380)), 0.65, 0.9, 1), (((39.6, 412), (48.0, 405.5), (52.0, 398.5), (52.6, 391.5), (50.5, 385)), 0.7, 0.8, 1), (((62, 400.6), (69.5, 394.4), (73, 387.5), (72.5, 381)), 0.6, 0.7, 0))),
        lower=dict(teeth=(((0, 447.0), (6.5, 443.0), (13.5, 438.8)),
                          ((21.5, 430.0), (22.8, 439.0), (31.0, 435.4), (37.0, 429.6)),
                          ((41.0, 420.0), (42.3, 431.4), (50.5, 427.0), (56.0, 420.4)),
                          ((59.0, 411.0), (60.3, 422.6), (68.5, 417.6), (74.0, 410.6)),
                          ((77.0, 401.0), (78.3, 412.6), (86.0, 407.0), (91.0, 399.0)),
                          ((93.0, 388.0),)),
                   top=((0, 404), (40, 390), (68, 377), (87, 378)), span=(370.0, 452.0),
                   lines=((((21.5, 430), (23.8, 424), (24.4, 417.5)), 0.75, 0.9, 1), (((2.0, 445.8), (8.5, 440), (12.8, 433), (13.6, 426)), 0.65, 0.7, 0),
                          (((41, 420), (42.6, 414), (42.4, 407)), 0.7, 0.9, 1), (((25.0, 438.2), (31.6, 433.0), (35.2, 426), (35.6, 419)), 0.55, 0.65, 0),
                          (((59, 411), (60.2, 405), (59.4, 398)), 0.65, 0.9, 1), (((45.0, 430.0), (51.8, 424.2), (55.0, 417), (55.0, 410)), 0.55, 0.65, 0),
                          (((77, 401), (77.8, 395), (76.8, 388)), 0.6, 0.9, 1), (((63, 421.0), (70.0, 414.8), (73.0, 407), (72.6, 400)), 0.55, 0.65, 0), (((81, 411.0), (87.4, 404.4), (89.4, 397), (88.8, 390)), 0.5, 0.65, 0)),
                   rings=((0.0, -1.6, -1.6), (0.52, 9.4, 7.4), (1.0, 5.6, 2.6))),
        rings=((0.0, -1.6, -1.6), (0.52, 9.2, 7.2), (1.0, 8.4, 4.0)), over=3.2, wide=100.0, degree=0.68, bow=_kirin_bow, flat=lambda a: 1.25 - 0.72 * float(smoothstep(18.0, 85.0, a)), chest=(392, 415, 440), seed=31,
        tufts=((72, 390, 74, 367, 12.0, 1.0, 6.2, 5.0), (83.5, 392, 88, 374, 8.0, 0.6, 4.8, 4.0)), light=0.46, shade=0.10, line=0.62, reach=4.5, ochre=0.7, soft=0.6, fade=14.0),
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


def _columns(d, sheet):
    """The lower edge of one half from the middle outward: (angle, row, 0 for a tip and 1 for a notch, with rows of its own above?, how far it stands out)."""
    if "teeth" not in sheet:
        return [(*e, True, 0.0) for e in _edge(d, sheet["ends"])]
    out, teeth = [], sheet["teeth"]
    for tooth, after in zip(teeth, teeth[1:]):
        if out:
            out.append((*tooth[0], 1.0, True, 0.0))
        tip, *side = tooth[-3:]
        round_side = curve([(*p, 0.0) for p in (tip[:2], *side, after[0])], np.array((0.30, 0.55, 0.80)))
        out.append((*tip[:2], 0.0, not out, tip[2] if len(tip) > 2 else 0.0))
        out += [(float(x), float(y), kind, kind == 0.3, 0.0) for (x, y, _), kind in zip(round_side, (0.3, 0.45, 0.8))]
    return out + [(*teeth[-1][0], 1.0, True, 0.0)]


def _way(end, top, ts, bow):
    """The way of the hair from the root (0) to a point of the edge (1), as (angle, row)."""
    a, s = end
    first, slant = float(np.interp(bow(a, 0.0), *zip(*top))), max(0.0, bow(a, 0.0) - top[-1][0])
    return np.array([(bow(a, t) - slant * (1.0 - t), first + (s - first) * t) for t in ts])


def _strip(above, below):
    """Faces between two rows of corners (column, number): quads where the rows have the same columns, triangles elsewhere."""
    faces, i, j = [], 0, 0
    while i < len(above) - 1 or j < len(below) - 1:
        a = above[i][0] + above[i + 1][0] if i < len(above) - 1 else math.inf
        b = below[j][0] + below[j + 1][0] if j < len(below) - 1 else math.inf
        if a == b and above[i][0] == below[j][0]:
            faces.append((above[i][1], below[j][1], below[j + 1][1], above[i + 1][1]))
            i, j = i + 1, j + 1
        elif a < b:
            faces.append((above[i][1], below[j][1], above[i + 1][1]))
            i += 1
        else:
            faces.append((above[i][1], below[j][1], below[j + 1][1]))
            j += 1
    return faces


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

    def put(a, s, lift, t, ring):
        """Adds a corner that moves with the skin below it: the chin hangs so close that the fur would follow the head."""
        way = np.array([math.sin(math.radians(a)), math.cos(math.radians(a)), 0.0])
        skin = c.surf._ray(np.array([0.0, axis, c.t.at(0, s)[2]]) + way * 62 * k, -way)  # from behind the chin
        mesh.verts.append(skin + way * lift * k)
        mesh._attr(mesh.verts[-1], t, outward, lambda share, _: weight(share, skin), 1, ring)

    def face(corners, uv, under):
        """Adds a face that looks away from the neck, or toward it if it is an underside."""
        q = [mesh.verts[v] for v in corners]
        way = np.cross(q[2] - q[0], q[3] - q[1]) if len(q) > 3 else np.cross(q[1] - q[0], q[2] - q[0])
        if (float(way @ outward(sum(q) / len(q))) < 0) != under:
            corners = corners[::-1]
        mesh.faces.append(tuple(corners))
        mesh.uvs.append(([uv[v] for v in corners], 0.75, under))

    for half, (sheet, over) in enumerate(((d["upper"], d["over"]), (d["lower"], 0.0))):
        top, (first, last), rings, edge = sheet["top"], sheet["span"], sheet.get("rings", d["rings"]), _columns(d, sheet)
        columns = [(-1, *e) for e in reversed(edge[1:])] + [(1, *e) for e in edge]
        rows, uv = [[] for _ in range(len(rings) + 1)], {}

        def corner(row, column, *place, at):
            put(*place)
            rows[row].append((column, len(mesh.verts) - 1))
            uv[len(mesh.verts) - 1] = (0.5 + at[0] / (2 * wide), (half + (at[1] - first) / (last - first)) / 2)

        for j, (side, a, s, kind, whole, out) in enumerate(columns):
            way = _way((a, s), top, [t for t, _, _ in rings] + [0.80], d["bow"])
            thin = (0.45 if a == edge[-1][0] else 1.0) * d["flat"](a)  # the outer end lies closer to the skin
            for r, (t, end, notch) in enumerate(rings):
                if whole or r == len(rings) - 1:
                    b, row = way[r]
                    lift = end + (notch - end) * kind
                    corner(r, j, side * b, row, lift * thin + over * smoothstep(0.1, 0.5, t) * thin + out * (r == len(rings) - 1) if lift > 0 else lift, t, r, at=(side * b, row))
            corner(-1, j, side * way[-1][0], way[-1][1], 0.3 + 0.4 * over * thin, 0.8, 2, at=(side * a, s + 5.0))  # the hem, turned in under the edge
        for r in range(len(rings)):
            for f in _strip(rows[r], rows[r + 1]):
                face(f, uv, r == len(rings) - 1)
        mesh.locks += 1

    first, last = d["upper"]["span"]
    low = _columns(d, d["upper"])[0][1]
    for a0, s0, a1, s1, half, start, middle, end in d["tufts"]:  # with the picture of the middle tuft of the upper sheet
        a2, s2 = 0.45 * a0 + 0.55 * a1, 0.45 * s0 + 0.55 * s1
        points = [(a0 - half, s0, -1.0, -1, -26.0, 0), (a0, s0, start, 0, -26.0, 0), (a0 + half, s0, -1.0, 1, -26.0, 0),
                  (a2 - 0.8 * half, s2, 0.55 * middle, -1, -12.0, 1), (a2, s2, middle, 0, -12.0, 1), (a2 + 0.8 * half, s2, 0.55 * middle, 1, -12.0, 1), (a1, s1, end, 0, -0.5, 2)]
        for side in (-1, 1):
            base, uv = len(mesh.verts), {}
            for i, (a, s, lift, across, up, ring) in enumerate(points):
                put(side * a, s, lift + (0.6 * d["over"] if lift > 0 else 0.0), ring / 2, ring)
                uv[base + i] = (0.5 + side * across * 11.0 / (2 * wide), (low + up - first) / (last - first) / 2)
            for f, under in (((0, 1, 4, 3), False), ((1, 2, 5, 4), False), ((3, 4, 6), False), ((4, 5, 6), False), ((0, 3, 5, 2), True), ((3, 6, 5), True)):
                face(tuple(base + i for i in f), uv, under)
            mesh.locks += 1
    return mesh


def paint(path, mount_id, *, size=1024):
    """Draw both sheets, the upper one in the upper half, in the way of `ground_hair.paint_strands`: red is the tone from the
    colour of the root (0.18) to that of the tip (0.62), green above red is light, blue below red is shade and ink."""
    d = RUFFS[mount_id]
    wide, degree, rng = d["wide"], d["degree"], np.random.default_rng(d["seed"])
    light, shade, line = d["light"], d["shade"], d["line"]
    w, h = size, size // 2
    img = np.zeros((size, size, 3))
    a = np.repeat(((np.arange(w) + 0.5) / w * 2 - 1)[None, :] * wide, h, axis=0)
    for half, sheet in enumerate((d["upper"], d["lower"])):
        top, (first, last) = sheet["top"], sheet["span"]
        s = np.repeat((first + (np.arange(h) + 0.5) / h * (last - first))[:, None], w, axis=1)
        dark, warm, lit, near = np.zeros((h, w)), np.zeros((h, w)), np.zeros((h, w)), np.full((h, w), 99.0)

        def stroke(points, thick, much, side=0, reach=5.0, into=None, swell=lambda at: 0.22 + 0.78 * (1.0 - at) ** 1.3):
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
            half_width = thick * swell(at)
            mark = much * smoothstep(0.0, 0.5, 1.0 - at) * (1.0 - smoothstep(0.45 * half_width, 1.2 * half_width, d))
            goal = dark if into is None else into
            goal[box] = np.maximum(goal[box], mark)
            if side:
                beyond = smoothstep(-0.5, 0.5, side * x)  # the tuft beyond the line lies under the one before it
                soft = (1.0 - np.clip(d / reach, 0, 1)) ** 1.5 * smoothstep(0.0, 0.7, 1.0 - at)
                warm[box] = np.maximum(warm[box], soft * (0.30 + 0.70 * beyond))
                near[box] = np.minimum(near[box], d + 5.0 * at)

        if "teeth" in sheet:
            for sgn in (-1, 1):
                for points, thick, much, beside in sheet["lines"]:
                    stroke(np.array(points, float) * (sgn, 1), thick, much * line, side=sgn * beside, reach=d["reach"], swell=lambda at: 0.2 + 0.8 * np.sin(math.pi * (0.25 + 0.75 * at)))
                for tooth in sheet["teeth"][:-1]:  # light on the round of every tuft
                    tip, bend = (np.array(p[:2], float) for p in (tooth[-3], tooth[-2]))
                    for share, lead, thick in ((0.35, 3.0, 1.1), (0.85, 6.0, 0.8)):
                        end = tip + (bend - tip) * share - (0.0, lead)
                        stroke(_way(end, top, np.linspace(1.0, 0.35, 8), d["bow"]) * (sgn, 1), thick, 1.0, into=lit, swell=lambda at: 0.2 + 0.8 * np.sin(math.pi * at))
        else:
            ends, hair = sheet["ends"], d["hairs"] * line
            ways = [_way(e, top, np.linspace(1.0, 0.0, 12), d["bow"]) for e in ends]
            for sgn in (-1, 1):
                for i in range(1, len(ends), 2):  # from each notch up between the tufts
                    stroke(ways[i][: rng.integers(*d["long"])] * (sgn, 1), 0.85, line, side=sgn, reach=d["reach"])
                for i in range(0, len(ends) - 2, 2):  # hairs: dark ones that open the end of a tuft, light ones on its bulge
                    inner, outer = ways[max(0, i - 1)] * ((-1, 1) if i == 0 else (1, 1)), ways[i + 1]
                    for share, begin, steps, thick, much, goal in ((0.34, 1, 5, 0.42, 0.62 * hair, None), (0.62, 1, 6, 0.36, 0.55 * hair, None), (0.80, 3, 4, 0.26, 0.40 * hair, None),
                                                                  (0.30, 4, 4, 0.9, 1.0, lit), (0.52, 3, 6, 1.1, 1.0, lit), (0.72, 5, 4, 0.8, 0.8, lit)):
                        if i == 0 and sgn < 0:
                            share += 0.09
                        share += rng.uniform(-0.05, 0.05)
                        lane = ways[i] + (inner + (outer - inner) * share - ways[i]) * np.linspace(0.45, 1.0, 12)[:, None] ** 0.8
                        stroke(lane[begin : begin + steps] * (sgn, 1), thick, much, into=goal)
        x, y = zip(*(e[:2] for e in _columns(d, sheet)))
        inside = np.interp(np.abs(a), x, y) - s  # rows above the edge
        dark = np.maximum(dark, 0.50 * line * (1.0 - smoothstep(0.0, 0.9, inside)))
        warm = np.maximum(warm, 0.50 * (1.0 - smoothstep(0.0, 8.0, inside)))
        if half:  # in the shade of the sheet above it
            x, y = zip(*(e[:2] for e in _columns(d, d["upper"])))
            below = s - np.interp(np.abs(a), x, y) + 4.0 * np.clip(np.abs(a) - x[-1], 0.0, None)
            warm = np.maximum(warm, d.get("soft", 1.0) * (1.0 - smoothstep(0.5, 8.0, below)))
            dark = np.maximum(dark, d.get("soft", 1.0) * 0.34 * (1.0 - smoothstep(-1.0, 4.0, below)))
            lit = lit * smoothstep(3.0, 8.0, below)
        root = np.interp(np.abs(a), *zip(*top))
        warm = np.maximum(warm, d.get("ochre", 0.0) * np.clip(dark / max(line, 1e-6), 0.0, 1.0))
        body = smoothstep(1.5, 6.0, np.minimum(near, inside * 0.8 + 1.0)) * smoothstep(3.0, 12.0, s - root)
        tone = 0.45 + 0.13 * body - 0.25 * warm - (0.05 if half else 0.0)
        dim = 1.0 - (1.0 - shade * warm) * (1.0 - dark)
        glow = light * (0.8 if half else 1.0) * (0.45 * body + 0.55 * lit * (0.3 + 0.7 * body))
        if "fade" in d and not half:  # pale like the skin where it grows out of it
            fresh = 1.0 - smoothstep(2.0, d["fade"], s - root + 2.5 * np.abs(np.sin(0.42 * a)) + 1.5 * np.sin(1.1 * a + 0.6))
            tone, glow, dim = tone + (0.60 - tone) * fresh, np.maximum(glow, 0.55 * fresh), dim * (1.0 - fresh)
        img[half * h : (half + 1) * h] = np.stack([tone, tone + (1.0 - tone) * glow, tone * (1.0 - np.clip(dim, 0, 0.96))], axis=2)
    _save(img, path)
