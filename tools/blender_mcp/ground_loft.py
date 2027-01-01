"""Rows, tubes and the head template of the ground mounts pony, horse, unicorn and kirin.

`Loft` joins rows of points into a skin. `Head` is lofted from cross-sections traced from the approved Gate A sheets:
closed muzzle with a real mouth fold, nostrils, cheeks and separate ears. Needs only numpy.
Coordinates are Blender's: +Y forward, +Z up, right side +X.
"""
import math

import numpy as np

PX = 0.00473  # metres per pixel of the sheets at head scale 1; their side view of the head has the eye at (350, 292)

# --------------------------------------------------------------------------------------------------
# Head template in sheet pixels. Every ring runs from D (forehead side) to V (throat side) with half
# widths at shares h of the way; `bow` moves the middle of a ring back.
# --------------------------------------------------------------------------------------------------

H9 = (0.0, 0.065, 0.19, 0.34, 0.52, 0.69, 0.83, 0.945, 1.0)
MAIN = [  # D, V, half widths at H9, bow
    ((377, 249.5), (385, 334), (0, 9.5, 16.5, 20.0, 21.0, 20.0, 16.5, 9.0, 0), 13.0),
    ((366, 249), (379.5, 334), (0, 12.0, 19.5, 23.5, 26.5, 26.5, 22.5, 12.0, 0), 9.0),
    ((355, 257), (367, 337), (0, 12.5, 22.0, 26.5, 27.0, 25.5, 21.5, 11.5, 0), 4.0),
    ((345, 268.5), (355, 341.5), (0, 12.5, 24.5, 26.5, 25.0, 22.5, 18.5, 10.5, 0), 1.0),
    ((335.5, 284), (346, 346.5), (0, 11.0, 19.8, 23.0, 22.8, 18.6, 15.2, 9.5, 0), 0.0),
    ((327.5, 298), (338.6, 350.5), (0, 8.8, 15.4, 19.0, 19.0, 15.8, 13.6, 9.6, 0), 0.0),
]
HU = (0.0, 0.085, 0.24, 0.42, 0.62, 0.83, 1.0)
UPPER = [  # D, point M on the mouth line, half widths at HU
    ((319, 312), (331.6, 350.3), (0, 7.8, 13.2, 15.8, 15.6, 14.6, 12.6)),
    ((310.5, 327.5), (327.4, 356.2), (0, 7.6, 12.4, 14.8, 15.0, 14.2, 12.0)),
    ((303.8, 339.5), (323.2, 360.8), (0, 7.6, 11.6, 14.0, 14.8, 13.8, 11.2)),
    ((302.2, 348.0), (318.8, 364.0), (0, 6.4, 9.6, 11.8, 13.0, 12.2, 9.6)),
    ((304.6, 356.0), (313.0, 365.3), (0, 4.6, 7.6, 9.2, 9.6, 8.8, 6.6)),
]
LOWER = [  # M, V, half width at M, half width and share of the side point
    ((331.7, 350.5), (336.4, 355.6), 12.4, 11.6, 0.58),
    ((327.5, 356.4), (335.0, 361.4), 11.8, 11.6, 0.58),
    ((323.3, 361.0), (330.4, 365.4), 10.7, 10.2, 0.58),
    ((319.0, 364.2), (323.8, 367.3), 8.4, 7.6, 0.58),
]
NOSTRIL = (2, 3)  # ring of UPPER and place on it
SOCKET = (  # skin around the eye, from the front over the top: ring of MAIN, place on it, pixel and half width
    (4, 3, 337.6, 305.6, 17.6), (4, 2, 336.6, 294.6, 14.6), (3, 2, 345.6, 279.6, 22.4), (2, 2, 357.4, 271.8, 22.6),
    (2, 3, 364.2, 284.0, 27.4), (2, 4, 365.4, 299.0, 27.2), (3, 4, 351.6, 308.2, 23.8), (4, 4, 340.8, 317.0, 21.0),
)
EYES = {  # offsets from the pupil in pixels of the side view (tail +, down +), from the tear duct over the upper lid:
    # `rim` is the edge of the skin, `lid` the inner edge of the dark lid line; iris: half its width and height; lashes (foot, tip)
    "horse": dict(
        at=(349.7, 292.4), iris=(3.9, 4.1),
        rim=((-8.2, 5.6), (-6.9, 1.0), (-4.6, -2.9), (-1.2, -4.6), (2.6, -4.4), (5.6, -2.9), (8.4, -1.4), (5.9, 1.2), (3.2, 3.6), (-0.4, 4.7), (-3.6, 4.7), (-6.0, 4.6)),
        lid=((-6.3, 3.9), (-5.5, 0.9), (-3.6, -1.4), (-1.0, -2.7), (2.0, -2.6), (4.4, -1.4), (5.6, -0.4), (5.0, 1.1), (2.9, 3.1), (-0.3, 4.2), (-3.4, 4.3), (-5.4, 4.2)),
        lashes=(((6.4, -2.2), (10.8, -3.2)),)),
    "unicorn": dict(
        at=(350.0, 292.2), iris=(5.2, 5.6),
        rim=((-7.4, 7.2), (-6.9, 1.6), (-5.6, -3.4), (-1.6, -6.0), (3.2, -6.2), (7.0, -5.4), (10.8, -4.2), (8.0, 0.0), (5.6, 4.0), (1.6, 6.4), (-2.6, 6.8), (-5.4, 6.4)),
        lid=((-5.7, 5.4), (-5.4, 1.3), (-4.2, -2.0), (-1.3, -3.8), (2.6, -4.0), (5.6, -3.2), (7.4, -2.0), (7.1, 0.3), (5.1, 3.6), (1.5, 5.9), (-2.4, 6.3), (-5.0, 6.0)),
        lashes=(((6.6, -5.0), (11.4, -7.6)), ((9.0, -4.4), (14.4, -5.6)))),
    "pony": dict(
        at=(350.0, 292.2), iris=(4.4, 6.2),
        rim=((-7.8, 7.4), (-7.3, 0.8), (-5.4, -4.4), (-1.4, -6.6), (3.4, -6.4), (7.4, -4.8), (11.4, -3.6), (8.6, 0.8), (6.0, 4.6), (1.8, 7.0), (-2.6, 7.4), (-5.6, 7.0)),
        lid=((-5.9, 5.6), (-5.7, 0.8), (-4.1, -2.8), (-1.2, -4.4), (2.8, -4.2), (5.8, -2.8), (7.6, -1.6), (7.0, 1.0), (5.2, 3.9), (1.6, 6.0), (-2.2, 6.4), (-4.7, 6.0)),
        lashes=(((7.4, -4.6), (13.2, -6.4)), ((9.4, -4.0), (14.8, -3.8)))),
    "kirin": dict(
        at=(350.0, 292.2), iris=(4.0, 4.3),
        rim=((-7.8, 6.7), (-7.0, 1.8), (-5.6, -2.4), (-1.8, -4.8), (3.0, -5.0), (6.7, -5.1), (9.9, -5.9), (7.7, -0.9), (5.1, 2.8), (1.2, 5.0), (-2.8, 5.6), (-5.9, 6.1)),
        lid=((-6.6, 5.2), (-5.9, 1.4), (-4.6, -1.6), (-1.4, -3.6), (2.6, -3.8), (5.7, -3.8), (8.0, -4.4), (6.8, -0.6), (4.6, 2.4), (1.1, 4.5), (-2.5, 5.1), (-5.5, 5.6)),
        lashes=(((7.4, -5.6), (13.4, -8.2)),)),
}


class Loft:
    """Points and triangles built from rings. Rings turn the same way; `bridge` and `zipper` join them into a skin."""

    def __init__(self):
        self.co, self.faces, self.tag = [], [], []

    def put(self, points, tag=""):
        i = len(self.co)
        self.co += [np.asarray(q, float) for q in points]
        self.tag += [tag] * len(points)
        return list(range(i, i + len(points)))

    def bridge(self, a, b):
        """Triangles between two closed rings of equal length."""
        n = len(a)
        for k in range(n):
            self.quad(a[k], a[(k + 1) % n], b[(k + 1) % n], b[k])

    def quad(self, a, b, c, d):
        p = self.co
        if np.linalg.norm(p[a] - p[c]) <= np.linalg.norm(p[b] - p[d]):
            self.faces += [(a, b, c), (a, c, d)]
        else:
            self.faces += [(a, b, d), (b, c, d)]

    def zipper(self, a, b):
        """Triangles between two closed rings of different length; both start at the same place."""
        p, n, m = self.co, len(a), len(b)
        i = j = 0
        while i < n or j < m:
            a0, a1, b0, b1 = a[i % n], a[(i + 1) % n], b[j % m], b[(j + 1) % m]
            da = np.linalg.norm(p[a1] - p[b0]) if i < n else 9e9
            db = np.linalg.norm(p[a0] - p[b1]) if j < m else 9e9
            if (da + 0.35 * abs((i + 1) / n - j / m) <= db + 0.35 * abs(i / n - (j + 1) / m)) and i < n:
                self.faces.append((a0, a1, b0))
                i += 1
            else:
                self.faces.append((a0, b1, b0))
                j += 1

    def zip_open(self, a, b):
        """Triangles between two rows of different length that begin and end on the middle plane."""
        p, i, j, n, m = self.co, 0, 0, len(a) - 1, len(b) - 1
        while i < n or j < m:
            da = np.linalg.norm(p[a[i + 1]] - p[b[j]]) + 0.35 * abs((i + 1) / n - j / m) if i < n else 9e9
            db = np.linalg.norm(p[a[i]] - p[b[j + 1]]) + 0.35 * abs(i / n - (j + 1) / m) if j < m else 9e9
            if da <= db:
                self.faces.append((a[i], a[i + 1], b[j]))
                i += 1
            else:
                self.faces.append((a[i], b[j + 1], b[j]))
                j += 1

    def cap(self, ring, turn=False):
        """Flat fan over a ring; it faces the way the rings run, or back with `turn`."""
        for k in range(1, len(ring) - 1):
            f = (ring[0], ring[k], ring[k + 1])
            self.faces.append(f[::-1] if turn else f)

    def tube(self, points, radii, sides, tag=""):
        """Round, tapered tube along a curve; it ends in a point, its start stays open."""
        points = [np.asarray(q, float) for q in points]
        side, prev = None, None
        for i, (q, r) in enumerate(zip(points, radii)):
            t = points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]
            t = t / np.linalg.norm(t)
            side = np.cross(t, (1.0, 0.0, 0.0)) if side is None else side - t * float(side @ t)
            side = side / np.linalg.norm(side)
            up = np.cross(t, side)
            if i == len(points) - 1:
                end = self.put([q], tag)[0]
                for k in range(sides):
                    self.faces.append((prev[k], prev[(k + 1) % sides], end))
                break
            ring = self.put([q + r * (math.cos(2 * math.pi * k / sides) * side + math.sin(2 * math.pi * k / sides) * up) for k in range(sides)], tag)
            if prev:
                self.bridge(prev, ring)
            prev = ring


class Head(Loft):
    """Head template placed on one mount: `eye` (y, z), `scale`, nose-up `tilt` in degrees, `slim` width factor. `muzzle` changes
    the mouth and nose of one mount: `rise` and `wide` for the rows of UPPER, `chin_rise` and `chin_wide` for those of LOWER
    (pixels that the edge of the lip moves up, width factors), `bridge` rounds the bridge of the nose (width factors of the
    points 1 and 2), `slant` turns the upper end of the nostrils outward (degrees)."""

    JAW, JOINT = (366.0, 318.0), (371.0, 294.0)  # hinge of the jaw and joint of the skull

    def __init__(self, eye, scale, tilt=0.0, slim=1.0, muzzle=None):
        super().__init__()
        self.eye, self.s, self.a, self.slim = np.array(eye, float), scale, math.radians(tilt), slim
        self.muzzle = dict(dict(rise=(0.0,) * 5, wide=(1.0,) * 5, chin_rise=(0.0,) * 4, chin_wide=(1.0,) * 4, bridge=(1.0, 1.0), slant=0.0), **(muzzle or {}))

    def lip(self, sx, sy):
        """Pixel of the drawn mouth line, moved with the edge of the upper lip."""
        return sx, sy - float(np.interp(sx, [m[0] for _, m, _ in UPPER[::-1]], self.muzzle["rise"][::-1]))

    def p(self, sx, sy, w=0.0):
        """Sheet pixel and half width to a point of the mount."""
        y, z = (350.0 - sx) * PX * self.s, (292.0 - sy) * PX * self.s
        c, s = math.cos(self.a), math.sin(self.a)
        return np.array([w * PX * self.s * self.slim, self.eye[0] + y * c - z * s, self.eye[1] + z * c + y * s])

    def pixel(self, q):
        """Inverse of `p`: sheet pixel of points (n, 3)."""
        q = np.atleast_2d(q)
        dy, dz = q[:, 1] - self.eye[0], q[:, 2] - self.eye[1]
        c, s = math.cos(self.a), math.sin(self.a)
        y, z = dy * c + dz * s, dz * c - dy * s
        k = PX * self.s
        return 350.0 - y / k, 292.0 - z / k, q[:, 0] / (k * self.slim)

    def ring(self, half, tag):
        """Closed ring from its right half (both ends on the middle plane), running over the right side first."""
        ids = self.put(half, tag)
        left = self.put([q * (-1, 1, 1) for q in half[-2:0:-1]], tag)
        return ids + left

    def build(self, ear, eye):
        """Builds everything in front of the neck and returns the first ring; `ear` is a dict of ear settings, `eye` a name of EYES."""
        rings, self.look = [], EYES[eye]
        flat = (1.0, *self.muzzle["bridge"], *(1.0,) * 6)
        for i, (d, v, ws, bow) in enumerate(MAIN):
            half = []
            if i == len(MAIN) - 1:
                ws = [w * x for w, x in zip(ws, flat)]
            for h, w in zip(H9, ws):
                back = bow * math.exp(-((h - 0.58) / 0.26) ** 2)
                half.append(self.p(d[0] + (v[0] - d[0]) * h + back, d[1] + (v[1] - d[1]) * h, w))
            rings.append(self.ring(half, "head"))
        for a, b in zip(rings[:-1], rings[1:]):
            self.bridge(a, b)
        last, n = rings[-1], 16
        # split behind the mouth corner: 0..6 upper lip and nose, 6..8 chin
        up_r, up_l = last[0:7], [last[0]] + last[:9:-1]
        lo_r, lo_l = last[6:9], [last[10], last[9], last[8]]
        roof = self.put([0.5 * (self.co[last[6]] + self.co[last[10]]) + self.up(6.0)], "mouth")[0]
        # upper jaw
        prev_r, prev_l, prev_m, grid = up_r, up_l, roof, []
        for (d, m, ws), rise, wide in zip(UPPER, self.muzzle["rise"], self.muzzle["wide"]):
            pts = [self.p(d[0] + (m[0] - d[0]) * h, d[1] + (m[1] - rise - d[1]) * h, w * wide * x) for h, w, x in zip(HU, ws, flat)]
            r = self.put(pts, "head")
            l = [r[0]] + self.put([q * (-1, 1, 1) for q in pts[1:]], "head")
            mid = self.put([pts[-1] * (0, 1, 1) + self.up(5.0)], "mouth")[0]
            for k in range(6):
                self.quad(prev_r[k], prev_r[k + 1], r[k + 1], r[k])
                self.quad(prev_l[k + 1], prev_l[k], l[k], l[k + 1])
            self.quad(prev_r[6], prev_m, mid, r[6])
            self.quad(prev_m, prev_l[6], l[6], mid)
            prev_r, prev_l, prev_m = r, l, mid
            grid.append((r, l))
        c = self.put([self.p(*self.lip(307.6, 365.6))], "head")[0]  # the upper lip closes the gap in the middle
        rim = prev_r + [prev_m] + prev_l[:0:-1]
        for k in range(len(rim)):
            self.faces.append((rim[k], rim[(k + 1) % len(rim)], c))
        # lower lip and chin
        prev_r, prev_l, prev_m = lo_r, lo_l, roof
        for (m, v, wm, wv, hs), rise, wide in zip(LOWER, self.muzzle["chin_rise"], self.muzzle["chin_wide"]):
            pts = [self.p(m[0], m[1] - rise, wm * wide), self.p(m[0] + (v[0] - m[0]) * hs, m[1] + (v[1] - m[1]) * hs, wv * wide), self.p(*v)]
            r = self.put(pts, "chin")
            l = self.put([q * (-1, 1, 1) for q in pts[:2]], "chin") + [r[2]]
            mid = self.put([pts[0] * (0, 1, 1) - self.up(1.0)], "mouth")[0]
            for k in range(2):
                self.quad(prev_r[k], prev_r[k + 1], r[k + 1], r[k])
                self.quad(prev_l[k + 1], prev_l[k], l[k], l[k + 1])
            self.quad(prev_m, prev_r[0], r[0], mid)
            self.quad(prev_l[0], prev_m, mid, l[0])
            prev_r, prev_l, prev_m = r, l, mid
        c = self.put([self.p(318.4, 366.0 - 0.6 * self.muzzle["chin_rise"][-1])], "chin")[0]
        rim = [prev_m] + prev_r + prev_l[1::-1]
        for k in range(len(rim)):
            self.faces.append((rim[k], rim[(k + 1) % len(rim)], c))
        for side in range(2):
            self.nostril(grid, side)
            self.socket(rings, side)
        for sgn in (1, -1):
            self.ear(sgn, **ear)
        return rings[0]

    def corner(self):
        """Right corner of the mouth."""
        (d, v, ws, _), h = MAIN[-1], H9[6]
        return self.p(d[0] + (v[0] - d[0]) * h, d[1] + (v[1] - d[1]) * h, ws[6])

    def up(self, px):
        """Vector of `px` pixels from the mouth line toward the bridge of the nose."""
        return self.p(350 - 0.62 * px, 292 - 0.78 * px) - self.p(350, 292)

    def eye_at(self, dx, dy, lift=0.0):
        """Point on the curved front of the right eye, `dx`, `dy` pixels from the pupil and raised by `lift` pixels."""
        x, y = self.look["at"]
        q = self.p(x + dx, y + dy, 22.4 + 0.70 * dx - 0.014 * dx * dx - 0.10 * dy - 0.010 * dy * dy)
        return q + self.gaze()[0] * lift * PX * self.s

    def lid_fold(self):
        """Lower edge of the skin that closes the right eye, below the points 1 to 5 of the rim."""
        return [self.eye_at(x, y + 0.25, 0.2) for x, y in self.look["rim"][1:6]]

    def gaze(self):
        """Axes of the right eye: outward, up in its plane, toward the tail in its plane."""
        a, b, c = self.p(0, 0, 0), self.p(1, 0, 0.70), self.p(0, 1, -0.10)
        n = np.cross(b - a, c - a)
        n *= np.sign(n[0]) / np.linalg.norm(n)
        back = (b - a) / np.linalg.norm(b - a)
        up = np.cross(back, n)
        return n, up * np.sign(up[2]), back

    def socket(self, rings, side):
        """Open the skin around the eye: a rim in the shape of the lids and a closed pit behind the eyeball."""
        sgn = 1.0 if side == 0 else -1.0
        for i, k, x, y, w in SOCKET:
            self.co[rings[i][k if side == 0 else 16 - k]] = self.p(x, y, w) * (sgn, 1, 1)
        around = [rings[i][k if side == 0 else 16 - k] for i, k, *_ in SOCKET]
        patch = set(around) | {rings[3][3 if side == 0 else 13]}
        self.faces = [f for f in self.faces if not patch.issuperset(f)]
        rim = self.put([self.eye_at(x, y, 0.5) * (sgn, 1, 1) for x, y in self.look["rim"]], "lid")
        fold = self.put([q * (sgn, 1, 1) for q in self.lid_fold()], "fold")  # skin of the upper lid, tucked under the rim until the eye closes
        end = self.put([self.eye_at(0.0, 0.0, -13.0) * (sgn, 1, 1)], "pit")[0]
        at = len(self.faces)
        self.zipper(around, rim)
        inner = rim[:1] + fold + rim[len(fold) + 1:]
        for k in range(len(rim)):
            j = (k + 1) % len(rim)
            self.faces += [f for f in ((rim[k], rim[j], inner[j]), (rim[k], inner[j], inner[k])) if len(set(f)) == 3]
            self.faces.append((inner[k], inner[j], end))
        a, b, c = (self.co[v] for v in self.faces[at])
        if float(np.cross(b - a, c - a) @ (self.gaze()[0] * (sgn, 1, 1))) < 0:
            self.faces[at:] = [f[::-1] for f in self.faces[at:]]

    def nostril(self, grid, side):
        """Replace the four quads around one grid point by a raised rim and a deep, comma-shaped hole that looks forward and out."""
        i, k = NOSTRIL
        around = ((-1, -1), (0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0))
        c, rim = grid[i][side][k], [grid[i + a][side][k + b] for a, b in around]
        patch = set(rim) | {c}
        self.faces = [f for f in self.faces if not patch.issuperset(f)]
        sgn = 1.0 if side == 0 else -1.0
        mirror = np.array([sgn, 1.0, 1.0])
        out = np.array([0.66, 0.74, 0.10])
        out /= np.linalg.norm(out)
        centre = self.p(309.6, 348.0 - 0.4 * self.muzzle["rise"][i], 12.1 * self.muzzle["wide"][i])
        up = self.p(350.0 + 0.24, 292.0 - 0.97) - self.p(350.0, 292.0)  # the upper end leans back
        up -= out * float(up @ out)
        up /= np.linalg.norm(up)
        back = np.cross(up, out)
        back *= -np.sign(back[1]) / np.linalg.norm(back)
        turn = math.radians(self.muzzle["slant"])
        up, back = up * math.cos(turn) + back * math.sin(turn), back * math.cos(turn) - up * math.sin(turn)
        u = PX * self.s
        self.nose = (centre, up, back, out, u)
        place = lambda q: (float((q * mirror - centre) @ up) / (5.7 * u), -float((q * mirror - centre) @ back) / (3.4 * u))
        edge, eighth = [], math.pi / 4
        for j, (v, (di, dk)) in enumerate(zip(rim, around)):
            q, way = self.co[v], self.co[grid[i + 2 * di][side][k + 2 * dk]] - self.co[v]
            self.co[v] = q + way * next((x for x in np.linspace(0.0, 0.8, 41) if math.hypot(*place(q + way * x)) >= 1.45), 0.8)  # clear of the hole
            y, x = place(self.co[v])[::-1]
            a = math.atan2(y, x)
            a = 0.5 * (a + 2 * math.pi * round((j * eighth - a) / (2 * math.pi)) + j * eighth)  # between an even oval and the points of the skin, or its faces turn over
            r = float(np.interp(a / eighth, range(-1, 10), (0.92, 1.0, 0.92, 1.0, 1.04, 1.0, 1.06, 1.0, 0.92, 1.0, 0.92)))  # round below, narrow at the upper end
            edge.append((centre + (up * 5.7 * r * math.cos(a) - back * 3.4 * r * math.sin(a)) * u + out * 0.0038 * self.s) * mirror)
        edge = self.put(edge, "nostril")
        inward = (out + back * 0.25) * mirror
        pit = self.put([centre * mirror + (self.co[j] - centre * mirror) * 0.72 - inward * 0.012 * self.s for j in edge], "pit")
        end = self.put([centre * mirror - inward * 0.019 * self.s], "pit")[0]
        n = len(rim)
        for j in range(n):
            a, b = j, (j + 1) % n
            for q in ((rim[a], rim[b], edge[b], edge[a]), (edge[a], edge[b], pit[b], pit[a])):
                self.quad(*(q if side == 1 else q[::-1]))
            t = (pit[a], pit[b], end)
            self.faces.append(t if side == 1 else t[::-1])
        self.dead = getattr(self, "dead", []) + [c]

    def ear(self, sgn, base, tip, width, depth, bend=0.0, face=(0.55, 0.80, 0.10), fold=0.62, sink=0.0):
        """Closed cupped ear from `base` to `tip` (sheet pixels with half width as third value). `face` is where it opens to,
        `sink` moves its hidden root toward the middle of the head."""
        a, b = self.p(*base), self.p(*tip)
        axis = (b - a) / np.linalg.norm(b - a)
        f = np.array(face, float)
        c, s = math.cos(self.a), math.sin(self.a)
        f = np.array([f[0], f[1] * c - f[2] * s, f[2] * c + f[1] * s])
        f = f - axis * float(f @ axis)
        f /= np.linalg.norm(f)
        side = np.cross(axis, f)
        side /= np.linalg.norm(side)
        k = PX * self.s
        ln = np.linalg.norm(b - a)
        rows = []
        for t, wd in ((-0.22, 0.60), (0.12, 0.88), (0.38, 1.0), (0.62, 0.84), (0.83, 0.47)):
            o = a + axis * ln * t + side * bend * k * math.sin(math.pi * max(0.0, t)) - f * 0.10 * ln * math.sin(math.pi * max(0.0, min(1.0, t)))
            o = o - np.array([sink * k, 0.0, 0.0]) * (t < 0)
            w, d = width * wd * k, depth * k * (0.45 + 0.55 * wd)
            row = []
            for u, v in ((1.0, 0.30), (0.72, -0.62), (0.0, -1.0), (-0.72, -0.62), (-1.0, 0.30), (-0.52, 0.10 - fold * 0.35), (0.0, -fold), (0.52, 0.10 - fold * 0.35)):
                row.append(o + side * u * w + f * v * d)
            rows.append([q * (sgn, 1, 1) for q in row])
        tags = "ear_R" if sgn > 0 else "ear_L"
        ids = [self.put(r, tags) for r in rows]
        end = self.put([(b - f * 0.02 * ln) * (sgn, 1, 1)], tags)[0]
        start = len(self.faces)
        for r0, r1 in zip(ids[:-1], ids[1:]):
            self.bridge(r0, r1)
        for j in range(8):
            self.faces.append((ids[-1][j], ids[-1][(j + 1) % 8], end))
        for j in range(1, 7):
            self.faces.append((ids[0][0], ids[0][j + 1], ids[0][j]))
        vol = sum(float(np.dot(self.co[x], np.cross(self.co[y], self.co[z]))) for x, y, z in self.faces[start:])
        if vol < 0:
            self.faces[start:] = [f_[::-1] for f_ in self.faces[start:]]
        self.inner = getattr(self, "inner", []) + [r[j] for r in ids for j in (5, 6, 7)]
