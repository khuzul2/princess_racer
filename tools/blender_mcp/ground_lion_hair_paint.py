"""Picture of the lion's hair. Every lock of the mane has a column of its own there and neighbours lie side by side. What is
painted on them is the mane of the approved sheet itself: each dot looks up where it lies on the finished lock and reads the
drawing there, seen from the side, on breast and forehead from the front, and on the crest from behind. So the strands run on
over all the locks as they were drawn. Only the shadow of the tier above and the ink of the free edges are added. Used by
`ground_lion_hair.py`.
"""
import functools
import math
import os

import numpy as np

import ground_drawing
from ground_hair import _save, curve, smoothstep

SHEET = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../docs/handover/w3_mount_fur_and_manes/gate_a_approved/w3_gate_a_sheet3_lion_turnaround_v2_edit2_1798107449159.jpg")
SIDE = (  # the mane on the sheet, in pixels, within its ink line but a little beyond the hairline
    (351.5, 312), (350, 309.4), (350, 302.3), (355, 290.5), (356.8, 295), (363.6, 286.6), (372.9, 281.6), (376.4, 275.5), (378.4, 282.3), (392, 278.7), (403.6, 277.3), (409, 275.5), (407.6, 281.6), (424, 283.4), (429.3, 287.3),
    (442, 296.6), (454.5, 299.5), (451, 304), (460.7, 315), (467, 327.3), (473.5, 329.5), (471.4, 333), (478.7, 342.8), (478, 346), (486.6, 354), (486.4, 357.3), (492, 368), (480.7, 374.6), (479, 381), (467.9, 382.3), (469, 392.5),
    (461.4, 386.6), (460.7, 396.6), (453.6, 409.4), (457.5, 420), (449.3, 412.3), (443.6, 429.4), (439.3, 443), (435, 438), (427.9, 452.3), (420.7, 468), (422, 486.6), (433.6, 505), (433, 517), (425, 512), (422, 518.5), (415, 510.9),
    (411, 517.5), (409.3, 508), (401.2, 507), (397.9, 500.9), (392.5, 496), (385, 480.9), (378, 487), (380.7, 479.4), (376.4, 465), (368, 463.5), (369.3, 455), (360.7, 439.4), (355, 420.9), (351.5, 419), (356.4, 408), (356.5, 398),
    (358, 390), (367, 380), (370.5, 369.5), (373.5, 358), (377, 347), (373, 337.5), (366, 322.5), (359, 318.5), (352, 320),
)
EAR_FUR = ((372, 304), (383, 303), (391, 306), (393.5, 312), (394, 318), (395, 324), (390, 327.5), (380, 327), (373, 320), (371, 312))  # the light strands in front of its cup
EAR = ((379, 311), (387.9, 302), (396.4, 300.4), (404.6, 304), (407.6, 313.7), (406.2, 324), (402.5, 335), (396, 333.5), (388, 329), (380, 325.5), (376, 320))
FRONT = (
    (201.5, 280), (197, 279), (192, 277.5), (180.5, 275), (184, 279.5), (163, 286), (167.5, 289), (150, 294.5), (155, 298), (163, 303), (160, 313), (150, 322), (143.2, 325.4), (132, 336.8), (138.5, 338), (130.4, 356), (124, 372.4),
    (131.8, 371.4), (127.8, 389.3), (124.5, 410.8), (129, 410), (130.6, 428), (135.8, 443), (139.8, 436.3), (142, 447), (152.9, 463.9), (155.5, 471.5), (160.5, 467.4), (166.7, 485), (170.6, 497.5), (174, 494), (191.5, 521), (197.3, 529),
    (206, 523), (206, 414), (200, 413.6), (195, 411.6), (189.6, 408), (184.4, 402.4), (182, 396.4), (180.6, 390), (173.5, 371), (168, 347), (171.5, 333), (183, 318), (206, 310), (206, 282),
)
BACK = (
    (842, 285), (837.6, 283.5), (820.5, 275.5), (822, 279.8), (798, 286.5), (803, 291.6), (800, 302), (795.3, 316), (787, 327.5), (769.5, 336.4), (776, 338.4), (769, 356), (761, 372.6), (769, 371.4), (763.9, 389.3), (760.5, 410),
    (766.5, 410), (765.2, 425), (769.8, 439), (772.5, 430), (783, 397), (795.5, 379), (801, 371), (818.5, 360), (829.4, 355.5), (830, 346), (837.6, 341.5), (842, 341.5),
)
ELBOW = (  # the dark fur behind the elbow within its ink line, from the side, without the pale gaps between its first strands
    (479.6, 488.0), (481.0, 493.0), (484.6, 499.4), (488.4, 503.4), (488.2, 507.4), (488.8, 511.6), (489.4, 516.8), (489.8, 520.8), (486.8, 521.2), (484.4, 522.4), (482.4, 526.0), (479.4, 527.2),
    (477.0, 529.6), (476.4, 525.6), (476.4, 516.0), (477.4, 510.0), (479.0, 505.0), (480.0, 500.0), (479.4, 494.0),
)
TUFT_SIDE = (  # the tuft of the tail within its ink line, from the side and from behind
    (708, 543), (712, 543.8), (716, 540.5), (719, 535.8), (722, 533.4), (727, 531.4), (733, 530.8), (740, 531.3), (745, 534), (752, 533.5), (757, 531), (761, 526.5), (763, 524.5), (762.3, 531),
    (759.6, 537), (756.6, 541.5), (753, 546), (748.6, 550.5), (742.6, 555.3), (737.6, 558.8), (732, 560.6), (726, 559.6), (720.5, 556.6), (716, 552), (712, 549), (708, 548),
)
TUFT_BACK = (
    (892.4, 540), (891.4, 536), (892.2, 530), (894.2, 525), (896.8, 520.6), (900.4, 516.8), (905, 513.6), (909, 514), (913, 512), (917, 508), (918.8, 503), (919.6, 499.6), (920.8, 502), (922, 508),
    (921.6, 514), (920, 520), (919, 526), (916.6, 531.6), (913, 536.6), (908.6, 540.6), (903, 543.4), (897, 544), (893.5, 542.6),
)
TUFT_BEHIND = (  # from behind: its light middle and its edge, from the root to the tip
    (892.8, 541.2, 891.6, 538.0), (896.6, 535.4, 892.2, 530.0), (902.0, 528.0, 896.8, 520.6), (907.6, 521.4, 905.0, 513.6), (913.4, 516.0, 913.0, 512.0), (918.0, 509.0, 917.6, 507.0), (919.8, 501.0, 919.4, 500.6),
)
SMALL = dict(margin=8, rim=1, broad=5.0, hue=2.5, paper=215.0)  # how the small tufts are read
GAME = np.array((  # colours that flat samples of the strand picture have in the game: tone 0 to 1, light above it 0, 0.3 and 0.7, shade below it 0 to 1
    (((32, 16, 10), (57, 25, 17), (82, 36, 26), (108, 48, 36), (133, 60, 47)), ((41, 24, 17), (75, 44, 35), (110, 65, 55), (141, 88, 75), (165, 109, 95)), ((54, 37, 30), (101, 71, 60), (142, 105, 92), (171, 135, 121), (192, 158, 145))),
    (((45, 23, 10), (84, 41, 17), (121, 61, 27), (154, 83, 41), (179, 105, 58)), ((53, 32, 18), (99, 60, 36), (141, 89, 58), (171, 118, 82), (193, 142, 106)), ((64, 44, 30), (118, 85, 62), (161, 124, 96), (188, 154, 127), (206, 176, 151))),
    (((59, 31, 10), (110, 58, 17), (155, 89, 32), (185, 118, 55), (206, 142, 80)), ((65, 39, 18), (121, 76, 38), (164, 112, 64), (192, 143, 94), (211, 165, 120)), ((73, 51, 31), (133, 98, 65), (174, 139, 102), (200, 168, 134), (216, 188, 158))),
    (((73, 39, 9), (135, 77, 18), (179, 115, 43), (206, 145, 76), (223, 169, 106)), ((77, 47, 18), (140, 91, 41), (182, 131, 73), (207, 161, 107), (223, 184, 135)), ((81, 57, 32), (146, 109, 68), (185, 150, 108), (209, 178, 140), (222, 197, 164))),
    (((88, 48, 7), (156, 95, 23), (197, 137, 60), (220, 167, 99), (232, 190, 130)), ((89, 54, 18), (156, 105, 45), (196, 147, 84), (218, 176, 121), (230, 196, 148)), ((90, 63, 32), (156, 119, 71), (194, 160, 114), (216, 187, 147), (226, 204, 169))),
), float)
LIGHTS = (0.0, 0.3, 0.7)
INK = 38.0


def _between(table, *at):
    """Linear interpolation in a table of values at the places `at`, one number of steps for each of its first axes."""
    n, out = len(at), 0.0
    low = [np.clip(np.floor(x).astype(int), 0, size - 2) for x, size in zip(at, table.shape)]
    part = [np.clip(x - i, 0.0, 1.0) for x, i in zip(at, low)]
    for corner in np.ndindex(*(2,) * n):
        share = 1.0
        for c, p in zip(corner, part):
            share = share * (p if c else 1.0 - p)
        out = out + share[..., None] * table[tuple(i + c for i, c in zip(low, corner))]
    return out


class Shader:
    """Finds what the strand picture has to hold so that the game shows a colour of the sheet: the tone between the two hair
    colours, the light above it and the shade below it."""

    SHINE, WARM, GOLD = np.linspace(18.0, 234.0, 37), np.linspace(0.10, 1.10, 11), np.linspace(0.05, 0.55, 11)  # brightness, red over green and green over blue as shares of it

    def __init__(self):
        tone, light, shade = (q.ravel() for q in np.meshgrid(np.linspace(0, 1, 41), np.linspace(0, 0.7, 15), np.linspace(0, 1, 41), indexing="ij"))
        gives = _between(GAME, tone * 4.0, np.interp(light, LIGHTS, (0.0, 1.0, 2.0)), shade * 4.0) * (1.0, 1.4, 0.8)
        shine, warm, gold = np.meshgrid(self.SHINE, self.WARM, self.GOLD, indexing="ij")
        green = shine * (1.0 - 0.299 * warm + 0.114 * gold)
        want = np.stack([green + warm * shine, green, green - gold * shine], axis=-1).reshape(-1, 3) * (1.0, 1.4, 0.8)
        plain = 22.0 * light**2  # no more light than it needs, and a tone that grows with the brightness
        self.table = np.empty((len(want), 3))
        for i, (q, y) in enumerate(zip(want, shine.ravel())):
            best = np.argmin(((gives - q) ** 2).sum(axis=1) + plain + 30.0 * (tone - (y - 38.0) / 162.0) ** 2)
            self.table[i] = tone[best], light[best], shade[best]
        self.table = self.table.reshape(*shine.shape, 3)

    def encode(self, colour):
        """Red, green and blue of the strand picture for colours of the sheet."""
        shine = np.maximum(colour @ ground_drawing.LUM, 1.0)
        where = ((shine, self.SHINE), ((colour[..., 0] - colour[..., 1]) / shine, self.WARM), ((colour[..., 1] - colour[..., 2]) / shine, self.GOLD))
        tone, light, shade = np.moveaxis(_between(self.table, *((x - axis[0]) / (axis[1] - axis[0]) for x, axis in where)), -1, 0)
        reds = np.linspace(0.18, 0.62, 89)
        red = np.interp(tone, smoothstep(0.18, 0.62, reds), reds)
        return np.stack([red, red + (1.0 - red) * light, red * shade], axis=-1)


@functools.lru_cache(maxsize=1)
def views():
    """The drawn mane from the side, the light strands in front of the ear, the mane from the front and from behind."""
    sheet = ground_drawing.colours(SHEET)
    return (ground_drawing.View(sheet, SIDE, [EAR], [((396.4, 355.4), (444.3, 268.0), 2.8)], [((394.7, 358.6), 4.4), ((389.6, 368.0), 6.9)]),
            ground_drawing.View(sheet, EAR_FUR),
            ground_drawing.View(sheet, FRONT, (), [((201.5, 262.0), (201.5, 292.0), 1.6)]),
            ground_drawing.View(sheet, BACK, (), [((837.6, 262.0), (837.6, 345.0), 1.6)]))


class Mane:
    """Where things lie on the right half of the hood, what the sheet shows there, and the shadow of the tiers already painted."""

    def __init__(self, template, hood, step=(1 / 60, 1 / 480)):
        self.template, self.hood, self.step = template, hood, step
        a, s = np.linspace(0.0, hood.count - 1.0, 181), np.linspace(0.0, 1.1, 133)
        self.key = np.array([(x, y) for x in a for y in s])
        self.at = np.array([hood.point(x, y) for x, y in self.key])
        self.cover = np.zeros((int(round((hood.count - 1) / step[0])) + 1, int(round(1.15 / step[1])) + 1))
        self.side, self.ear, self.front, self.back = views()
        self.shader = Shader()
        dots = np.concatenate([view.dots for view in (self.side, self.front, self.back)])
        shine, self.shines = dots @ ground_drawing.LUM, np.arange(38.0, 207.0, 12.0)
        near = np.exp(-0.5 * ((shine[:, None] - self.shines) / 6.0) ** 2)
        usual = (near.T @ dots) / near.sum(axis=0)[:, None]
        self.usual = usual / (usual @ ground_drawing.LUM)[:, None]  # the hue that the drawing mostly has at each brightness

    def place(self, points):
        """Place around the hood and share of the way to its rim for points near it."""
        p = np.abs(np.asarray(points, float) * (1, 0, 0)) + np.asarray(points, float) * (0, 1, 1)
        key = self.key[np.argmin(((p[:, None] - self.at[None]) ** 2).sum(axis=2), axis=1)]
        a, s = (np.clip(key[:, None, i] + d.ravel(), 0.0, top) for i, d, top in zip((0, 1), np.meshgrid(np.linspace(-0.05, 0.05, 11), np.linspace(-0.008, 0.008, 9)), (self.hood.count - 1.0, 1.1)))
        best = np.argmin(((p[:, None] - self.on(a, s)) ** 2).sum(axis=2), axis=1)  # between the points of that grid
        return np.stack([np.take_along_axis(q, best[:, None], 1)[:, 0] for q in (a, s)], axis=1)

    def on(self, a, s, high=None):
        """Points of the hood at many places at once, or `high` metres above it."""
        g = self.hood.grid if high is None else np.concatenate([self.hood.grid, self.hood.normals.reshape(self.hood.grid.shape)], axis=2)
        x, y = np.clip(a / (self.hood.count - 1.0), 0, 1) * (g.shape[0] - 1), np.clip(s, 0, 1.15) * (g.shape[1] - 1)
        i, j = np.minimum(x.astype(int), g.shape[0] - 2), np.minimum(y.astype(int), g.shape[1] - 2)
        u, v = (x - i)[..., None], (y - j)[..., None]
        out = (g[i, j] * (1 - u) + g[i + 1, j] * u) * (1 - v) + (g[i, j + 1] * (1 - u) + g[i + 1, j + 1] * u) * v
        return out if high is None else out[..., :3] + out[..., 3:] * np.asarray(high)[..., None]

    def height(self, points, places):
        """How far points near these places stand off the hood."""
        foot = self.on(*places.T)
        p = np.abs(np.asarray(points, float) * (1, 0, 0)) + np.asarray(points, float) * (0, 1, 1)
        return ((p - foot) * (self.on(*places.T, 1.0) - foot)).sum(axis=1)

    def colour(self, shine, broad=None):
        """A colour of the sheet for a brightness. Around a place with the `broad` brightness and hue it has that hue, and what
        is lighter or darker there differs from it as it mostly does in the drawing."""
        usual = lambda q: np.stack([np.interp(q, self.shines, self.usual[:, c]) for c in range(3)], axis=-1)
        hue = usual(shine)
        return shine[..., None] * (hue if broad is None else hue + broad[..., 1:] - usual(broad[..., 0]))

    def drawn(self, a, s, high):
        """What the sheet shows `high` above place `a` and share `s`, from the view that the hood faces there: broad brightness
        with its hue, and the strokes. The first changes slowly from view to view, the strokes quickly, along a line that the
        hair follows."""
        x, y, w = np.moveaxis(self.template.pixel(self.on(a, s, high).reshape(-1, 3)).reshape(*a.shape, 3), -1, 0)
        broad, fine = zip(self.side.read(x, y), self.front.read(201.5 - np.abs(w), y), self.back.read(837.6 - np.abs(w), y))
        top = np.interp(s, (0.0, 0.1, 0.2, 0.3, 0.45, 0.55, 0.65, 0.8, 1.0), (1.8, 1.5, 0.8, 0.7, 0.8, 1.0, 1.2, 1.3, 1.4))
        out = []
        for views, da, ds in ((broad, 0.7, 0.12), (fine, 0.15, 0.04)):
            crest, brow = 1.0 - smoothstep(top - da, top + da, a), 1.0 - smoothstep(0.24 - ds, 0.24 + ds, s)
            front, back = smoothstep(7.7 - da, 7.7 + da, a) + crest * brow, crest * (1.0 - brow)
            front, back = (q.reshape(q.shape + (1,) * (views[0].ndim - q.ndim)) for q in (front, back))
            out.append(views[0] * (1.0 - front - back) + views[1] * front + views[2] * back)
        return out

    def lay(self, rows):
        """Marks the ground that a lock covers, by the place and share of its edges and its middle."""
        for left, right in ((rows[0], rows[1]), (rows[1], rows[2])):
            for i in range(len(left) - 1):
                for tri in ((left[i], right[i], right[i + 1]), (left[i], right[i + 1], left[i + 1])):
                    q = np.array(tri) / self.step
                    lo, hi = np.maximum(np.floor(q.min(0)).astype(int), 0), np.minimum(np.ceil(q.max(0)).astype(int) + 1, self.cover.shape)
                    area = (q[1, 0] - q[0, 0]) * (q[2, 1] - q[0, 1]) - (q[1, 1] - q[0, 1]) * (q[2, 0] - q[0, 0])
                    if abs(area) < 1e-9 or (hi <= lo).any():
                        continue
                    x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]), indexing="ij")
                    b = ((x - q[0, 0]) * (q[2, 1] - q[0, 1]) - (y - q[0, 1]) * (q[2, 0] - q[0, 0])) / area
                    c = ((q[1, 0] - q[0, 0]) * (y - q[0, 1]) - (q[1, 1] - q[0, 1]) * (x - q[0, 0])) / area
                    self.cover[lo[0] : hi[0], lo[1] : hi[1]] = np.maximum(self.cover[lo[0] : hi[0], lo[1] : hi[1]], (b >= -0.02) & (c >= -0.02) & (b + c <= 1.02))

    def shadow(self, soft=9.0, fall=7):
        """Soft shadow below everything laid so far, as a picture over place and share."""
        k = np.exp(-0.5 * (np.arange(-int(3 * soft), int(3 * soft) + 1) / soft) ** 2)
        out = np.roll(self.cover, fall, axis=1)
        out[:, :fall] = 1.0 if self.cover.any() else 0.0
        for axis in (0, 1):
            out = np.apply_along_axis(lambda row: np.convolve(np.pad(row, len(k) // 2, mode="edge"), k / k.sum(), "valid"), axis, out)
        return out

    def read(self, picture, a, s):
        i, j = (np.clip(np.round(x / d).astype(int), 0, n - 1) for x, d, n in zip((a, s), self.step, picture.shape))
        return picture[i, j]


class Column:
    """One lock as its column in the picture shows it: how far across and along every dot lies, in shares and in metres."""

    def __init__(self, mane, lock, w, h):
        hi, mid, lo = (np.array(line) for line in lock["rows"])
        v = ((np.arange(h) + 0.5) / h - 0.004) / 0.992
        r = np.interp(v, lock["v"], np.arange(len(mid)))
        along = lambda line: np.stack([np.interp(r, np.arange(len(line)), line[:, c]) for c in range(line.shape[1])], axis=1)
        u = np.clip(((np.arange(w) + 0.5) / w - 0.02) / 0.96, -0.02, 1.02)
        inset = np.interp(r, np.arange(len(mid)), lock["u"])
        self.e = (0.5 - u[None, :]) / np.maximum(0.5 - inset, 0.02)[:, None]  # 1 on the edge toward the next lock, -1 on the other one
        out = np.clip(self.e, -1.25, 1.25)
        far = [np.interp(r, np.arange(len(mid)), np.linalg.norm(line - mid, axis=1)) for line in (hi, lo)]
        self.half = np.where(self.e > 0, far[0][:, None], far[1][:, None]) + 1e-6  # half width in metres on that side
        self.m = self.e * self.half
        length = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(mid, axis=0), axis=1))])
        self.z = np.repeat(np.interp(r, np.arange(len(mid)), length)[:, None], w, axis=1)
        self.long, self.part = length[-1], length[min(lock["split"], len(length) - 1)]
        self.places = [mane.place(line) for line in (hi, mid, lo)]
        high = sum(share * mane.height(line, place) for share, line, place in zip((0.25, 0.5, 0.25), (hi, mid, lo), self.places))
        self.high = np.repeat(np.interp(r, np.arange(len(mid)), high)[:, None], w, axis=1)  # one height across the lock, or its slopes would bend the strokes
        a, b, c = (along(q) for q in self.places)
        self.a, self.s = (b[:, None, i] + np.maximum(out, 0) * (a - b)[:, None, i] - np.minimum(out, 0) * (c - b)[:, None, i] for i in (0, 1))


def line(dist, half, soft=0.35):
    return 1.0 - smoothstep(half * (1.0 - soft), half * (1.0 + soft), dist)


def paint_tier(img, mane, tier, size):
    """All locks of a tier. `under` is the strength of the shadow that the tier above throws on it, `ink` that of the line along
    the free edges."""
    w, h = size // tier["grid"][0], size // tier["grid"][1]
    shadow = mane.shadow()
    for lock in tier["locks"]:
        c = Column(mane, lock, w, h)
        broad, fine = mane.drawn(c.a, c.s, c.high)
        shine = broad[..., 0] + fine + tier.get("lift", 0.0) - tier["under"] * mane.read(shadow, c.a, c.s)
        grow = smoothstep(c.part - 0.01, c.part + 0.05, c.z)
        half = (0.0004 + 0.0018 * grow) * (1.0 - 0.35 * smoothstep(0.85, 1.0, c.z / c.long))
        dark = tier["ink"] * grow * line((1.0 - np.abs(c.e)) * c.half, half)
        shine = shine + (INK + 0.15 * np.maximum(shine - INK, 0.0) - shine) * np.clip(dark, 0.0, 1.0)
        row, col = divmod(lock["cell"], tier["grid"][0])
        img[row * h : (row + 1) * h, col * w : (col + 1) * w] = mane.shader.encode(mane.colour(shine, broad))
        lock["places"] = c.places
    for lock in tier["locks"]:
        mane.lay(lock["places"])


def tuft(shape):
    """Painter for the tuft of the tail from its upper edge (u = 0) to its lower one: its side as drawn from the side, and what
    one sees of it from behind as drawn from behind. `shape` has its upper and lower edge on the sheet from the root to the tip."""
    def draw(w, h, _rng, mane):
        share = np.clip(((np.arange(h) + 0.5) / h - 0.02) / 0.96, 0.0, 1.0)[:, None]
        turn = math.pi * np.clip(((np.arange(w)[None, :] + 0.5) / w - 0.02) / 0.96, 0.0, 1.0)
        sheet = ground_drawing.colours(SHEET)
        seen = []
        for outline, rows, across in ((TUFT_SIDE, [(0.5 * (ox + ix), 0.5 * (oy + iy), ox, oy) for ox, oy, ix, iy, _ in shape], np.cos(turn)), (TUFT_BACK, TUFT_BEHIND, np.sin(turn))):
            fine = curve(np.array(rows, float), np.linspace(0.0, 1.0, 101))
            x, y, far_x, far_y = (np.interp(share, np.linspace(0.0, 1.0, 101), fine[:, i]) for i in range(4))
            seen.append(ground_drawing.View(sheet, outline, **SMALL).read(x + 0.9 * across * (far_x - x), y + 0.9 * across * (far_y - y)))
        slow, quick = (np.maximum(smoothstep(50.0 + d, 50.0 - d, np.degrees(turn)), smoothstep(125.0 - d, 125.0 + d, np.degrees(turn))) for d in (28.0, 9.0))
        broad = seen[0][0] + (seen[1][0] - seen[0][0]) * slow[..., None]
        shine = broad[..., 0] + seen[0][1] + (seen[1][1] - seen[0][1]) * quick
        return mane.shader.encode(mane.colour(shine * (0.92 - 0.16 * slow), broad))  # its round back catches more light than the flat mane
    return draw


def seen(view, window, like=None, top=196.0):
    """Painter for a cell that shows a part of one of the views as it is: from `x0`, `y0` to `x1`, `y1` in pixels of the sheet.
    `view` names one of those of the mane or is the outline of another part of the sheet. Nothing gets lighter than `top`.
    With `like` it takes on the broad colours that the hood has below at this place around it."""
    def draw(w, h, _rng, mane):
        x0, y0, x1, y1 = window
        x, y = np.meshgrid(((np.arange(w) + 0.5) / w - 0.02) / 0.96, ((np.arange(h) + 0.5) / h - 0.004) / 0.992)
        x, y = x0 + (x1 - x0) * x, y0 + (y1 - y0) * y
        broad, fine = (getattr(mane, view) if isinstance(view, str) else ground_drawing.View(ground_drawing.colours(SHEET), view, **SMALL)).read(x, y)
        if like is not None:
            s = np.linspace(0.0, 1.0, 121)
            a = np.full_like(s, like)
            way = mane.template.pixel(mane.on(a, s))[:, :2]
            near = np.argmin(np.hypot(x[..., None] - way[:, 0], y[..., None] - way[:, 1]), axis=-1)
            broad = 0.25 * broad + 0.75 * mane.drawn(a, s, np.zeros_like(s))[0][near]
        return mane.shader.encode(mane.colour(np.minimum(broad[..., 0] + fine, top), broad))
    return draw


def under(w, h, rng, mane):
    """Dark fur for undersides, for the hollow behind the rim and for the elbows, lighter and darker by strands."""
    v, u = np.meshgrid((np.arange(h) + 0.5) / h, (np.arange(w) + 0.5) / w, indexing="ij")
    flow, shine = u + 0.03 * np.sin(2 * math.pi * (0.8 * v + rng.uniform())), np.full((h, w), 66.0)
    for i in range(12):
        at, top, half = (i + 0.5) / 12 + rng.uniform(-0.03, 0.03), rng.uniform(-0.2, 0.4), rng.uniform(0.018, 0.045)
        x = np.clip((v - top) / rng.uniform(0.4, 0.7), 0.0, 1.0)
        shine += (7.0 if i % 2 else -9.0) * np.exp(-0.5 * ((flow - at) / half) ** 2) * np.sin(math.pi * x)
    return mane.shader.encode(mane.colour(shine - 14.0 * smoothstep(0.7, 1.0, v)))


def paint(path, comb, cells, size=2048):
    """Writes the picture. The upper tiers come first, since they throw their shadow on the lower ones. `cells` names the
    cells of the tail tuft and of the undersides."""
    w, h = size // comb.tiers[0]["grid"][0], size // comb.tiers[0]["grid"][1]
    mane = Mane(comb.t, comb.hoods[1])
    img = np.repeat(mane.shader.encode(mane.colour(np.array([60.0]))), size * size, axis=0).reshape(size, size, 3)
    for tier in sorted(comb.tiers, key=lambda tier: tier["order"]):
        paint_tier(img, mane, tier, size)
    for cell, draw in cells:
        row, col = divmod(cell, comb.tiers[0]["grid"][0])
        img[row * h : (row + 1) * h, col * w : (col + 1) * w] = draw(w, h, np.random.default_rng(100 + cell), mane)
    _save(img, path)
