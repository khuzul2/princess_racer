"""The small wing at the fetlock of pony, unicorn and kirin: one closed tuft of three feathers that wraps the rear outer half
of the leg and ends in pointed tips behind it (module D of their approved sheets, which draw it alike). Used by `ground_styles.py`.

Places are pixels of the sheet around the drawn left fore fetlock: (sx, sy, w), w = distance from the middle of the leg,
outward. The other legs carry the same tuft at their own fetlock. It has an outer side, drawn in the side view, and a rear
one, drawn in the view from behind. Both end in the same tips.
"""
import numpy as np
from mathutils import Vector

from ground_hair import TAIL, HairMesh, curve, unit

# Tips of the feathers from the upper one down, and the bulge in the edge between each tip and the next notch
TIPS = ((467.2, 585.4, 12.6), (470.0, 604.2, 15.5), (465.6, 618.2, 13.8))
BULGES = ((468.2, 595.6, 13.6), (468.2, 611.4, 15.0), (463.4, 622.6, 12.4))
# Lines from the leg to the edge of the tuft: its upper edge, those between two feathers, its lower edge
OUTER = (
    ((443.4, 631.0, 5.0), (442.4, 618.6, 10.4), (445.2, 608.6, 11.0), (452.4, 601.2, 11.2), (460.0, 597.2, 11.6), (464.7, 591.4, 12.1)),
    ((443.4, 631.0, 5.0), (445.4, 621.2, 9.6), (449.4, 614.4, 11.2), (454.4, 610.6, 12.3), (458.6, 608.9, 13.4), (461.6, 608.0, 14.2)),
    ((443.4, 631.0, 5.0), (447.2, 625.6, 8.4), (450.8, 622.2, 10.4), (454.0, 620.4, 11.6), (456.6, 619.6, 12.6), (458.8, 619.2, 13.2)),
    ((443.4, 631.0, 5.0), (449.0, 630.2, 4.0), (452.4, 628.9, 5.4), (455.2, 627.8, 7.4), (457.6, 626.8, 9.0), (459.8, 625.6, 10.4)),
)
REAR = (
    ((444.6, 632.6, -1.4), (449.4, 625.6, -8.4), (452.6, 615.6, -8.2), (455.4, 606.4, -3.4), (459.4, 598.4, 4.4), (464.6, 591.2, 10.4)),
    ((444.6, 632.6, -1.4), (452.4, 625.2, -4.6), (456.0, 618.0, -2.0), (458.4, 612.6, 3.6), (460.0, 609.6, 9.2), (461.6, 608.0, 14.2)),
    ((444.6, 632.6, -1.4), (452.0, 627.4, -1.4), (455.0, 623.4, 2.4), (456.8, 621.2, 6.4), (458.0, 620.0, 10.0), (458.8, 619.2, 13.2)),
    ((444.6, 632.6, -1.4), (449.0, 630.2, 4.0), (452.4, 628.9, 5.4), (455.2, 627.8, 7.4), (457.6, 626.8, 9.0), (459.8, 625.6, 10.4)),
)
SIDES = ((OUTER, (1.0, -0.35, 0.10)), (REAR, (-0.35, -1.0, 0.10)))  # with the direction each looks to: outward, forward, up
ROWS, RIDGE = (0.0, 0.26, 0.47, 0.68, 0.85, 1.0), (0.0, 0.60, 1.0)  # places of the points on a line and on the ridge of a feather
RISE = 2.0  # height of a ridge over the lines beside it
FREE = 0.8  # least distance in pixels between the tuft and the leg it lies on


def _columns(lines, look):
    """One side as columns of (points, their places along the lock, place across the picture, lock below)."""
    lines, columns = [np.array(line) for line in lines], []
    across = np.array([-look[1], -look[2], look[0]]) * RISE  # the direction in pixels of the sheet
    for i, line in enumerate(lines):
        columns.append((line, ROWS, -0.02, i))
        if i == len(TIPS):
            return columns
        for share, end, u in ((0.40, TIPS[i], 0.36), (0.76, BULGES[i], 0.20)):
            a, b = (curve(q, RIDGE)[1] for q in (line, lines[i + 1]))
            columns.append((np.array([line[0], a + (b - a) * share + across * min(1.0, 1.7 - share), end]), RIDGE, u, i))


def _zip(a, b):
    """Triangles between two columns with the places `a` and `b`, whose first point is the same: pairs (column, row)."""
    out, i, j = [], 0, 0
    while i < len(a) - 1 or j < len(b) - 1:
        if j == len(b) - 1 or (i < len(a) - 1 and a[i + 1] < b[j + 1]):
            out.append(((0, i), (0, i + 1), (1, j)))
            i += 1
        else:
            out.append(((0, i), (1, j + 1), (1, j)))
            j += 1
    return [t for t in out if sum(row == 0 for _, row in t) < 2]


def _lift(surf, points, fixed, faces, free):
    """Moves the points of a tuft out of the leg until its faces lie at least `free` over the skin. The roots stay."""
    for _ in range(12):
        push = {v: np.zeros(4) for v in points}
        for f in faces:
            for share in ((1, 0, 0), (0, 1, 0), (0, 0, 1), (0.5, 0.5, 0), (0, 0.5, 0.5), (0.5, 0, 0.5), (0.34, 0.33, 0.33)):
                loose = sum(n for n, v in zip(share, f) if v not in fixed)
                if loose < 0.4:
                    continue
                p = np.dot(share, [points[v] for v in f])
                deep = free * min(1.0, loose) - surf.depth(p)
                if deep > 1e-5:
                    out = np.array(surf.skin.find_nearest(Vector(p))[1][:])
                    for n, v in zip(share, f):
                        if n and v not in fixed:
                            push[v] += (*(out * deep * n), n)
        push = {v: q for v, q in push.items() if q[3]}
        if not push:
            return
        for v, q in push.items():
            points[v] = points[v] + q[:3] / q[3]


def build(c):
    """The tufts of all four legs as one mesh."""
    t, k, mesh = c.t, c.k, HairMesh()
    home = t.pixel(np.array([c.rig.legs["front", 1]["fetlock"]]))[0]
    for leg in ("front", "rear"):
        fetlock = c.rig.legs[leg, 1]["fetlock"]
        move = t.pixel(np.array([fetlock]))[0] - home
        for sgn in (1, -1):

            def weight(_, p):
                w = c.rig.along(leg, np.array([[abs(p[0]), p[1], p[2]]]))
                return {n + ("_R" if sgn > 0 else "_L"): float(v[0]) for n, v in w.items()}

            def add(corners, look, lock):
                """One triangle from (vertex, place across the picture, place along it)."""
                p = [mesh.verts[v] for v, _, _ in corners]
                if float(np.cross(p[1] - p[0], p[2] - p[0]) @ look) < 0:
                    corners = corners[::-1]
                mesh.faces.append(tuple(v for v, _, _ in corners))
                mesh.uvs.append(([mesh.uv(TAIL[lock % 3], u, 0.04 + 0.94 * s) for _, u, s in corners], 0.6, False))

            upper, roots, start = [], set(), len(mesh.verts)
            for lines, direction in SIDES:
                look, first, columns = unit(np.array(direction) * (sgn, 1.0, 1.0)), [], _columns(lines, unit(direction))
                for points, places, _, _ in columns:
                    first.append(len(mesh.verts))
                    roots.add(len(mesh.verts))
                    for q, s in zip(points, places):
                        mesh.verts.append(t.at(q[0] + move[0], q[1] + move[1]) + np.array([sgn * (fetlock[0] + q[2] * k), 0.0, 0.0]))
                        mesh._attr(mesh.verts[-1], s, lambda _: look, weight, 1, 0 if s == 0.0 else 2)
                for j in range(len(columns) - 1):
                    pair = [(first[j + n], *columns[j + n][1:]) for n in (0, 1)]
                    for tri in _zip(pair[0][1], pair[1][1]):
                        add([(pair[n][0] + r, pair[n][2], pair[n][1][r]) for n, r in tri], look, pair[0][3])
                upper.append((first[0], first[1] + 2))
                mesh.locks += len(TIPS)
            (a, tip), (b, _) = upper  # the narrow side between the two upper edges
            up = np.array([0.0, 0.0, 1.0])
            for r in range(3, len(ROWS) - 1):  # before that the leg fills it
                add([(a + r, 0.1, ROWS[r]), (a + r + 1, 0.1, ROWS[r + 1]), (b + r, 0.1, ROWS[r])], up, 0)
                add([(a + r + 1, 0.1, ROWS[r + 1]), (b + r + 1, 0.1, ROWS[r + 1]), (b + r, 0.1, ROWS[r])], up, 0)
            end = len(ROWS) - 1
            add([(a + end, 0.1, 1.0), (tip, 0.1, 1.0), (b + end, 0.1, 1.0)], up, 0)
            own = range(start, len(mesh.verts))
            points = {v: mesh.verts[v] for v in own}
            _lift(c.surf, points, roots, [f for f in mesh.faces if f[0] in points], FREE * k)
            for v in own:
                mesh.verts[v] = points[v]
    return mesh
