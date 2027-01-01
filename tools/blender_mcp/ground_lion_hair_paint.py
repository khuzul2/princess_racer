"""Picture of the lion's hair. The right half of the hood that the mane forms is spread out in it, and what is painted there is
the mane of the approved sheet itself: each dot looks up where it lies on the hood and reads the drawing there, seen from the
side, on breast and forehead from the front, and on the crest from behind. So the strands run on over all the locks as they were
drawn. Only the shadow below the free edges of a layer and a line along them are added. Used by `ground_lion_hair.py`.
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
    (461.4, 386.6), (460.7, 396.6), (453.6, 409.4), (457.5, 420), (449.3, 412.3), (437.4, 416.5), (433.8, 436), (427.9, 452.3), (420.7, 468), (422, 486.6), (433.6, 505), (433, 517), (425, 512), (422, 518.5), (415, 510.9),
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
HIDDEN = (  # strands between ear and cheek that a leader line covers on the sheet: half width, lighter or darker, points
    (0.75, -34.0, (383.8, 348.0), (386.4, 356.0), (387.8, 364.0), (388.6, 372.0), (390.2, 380.0)), (0.85, -38.0, (388.2, 343.0), (392.2, 350.5), (395.2, 358.0), (397.0, 366.0), (397.8, 376.0)),
    (0.65, -30.0, (394.0, 344.0), (398.3, 351.0), (401.6, 358.5), (403.7, 366.0), (405.0, 375.0)), (0.80, -36.0, (383.4, 358.5), (386.3, 367.0), (389.1, 375.0), (392.2, 382.5), (395.4, 390.0)),
    (0.70, -32.0, (397.2, 339.0), (401.0, 345.0), (404.0, 350.5), (406.6, 357.0), (408.4, 365.0)), (0.95, 17.0, (386.2, 345.5), (389.7, 353.5), (392.2, 361.0), (393.7, 369.0), (394.9, 379.0)),
    (0.75, 15.0, (396.2, 348.0), (399.9, 355.5), (402.1, 363.0), (403.2, 371.0), (403.6, 379.0)), (0.55, -22.0, (391.0, 356.0), (392.6, 363.0), (393.2, 370.0), (394.6, 377.0), (397.0, 384.0)),
    (0.60, 13.0, (384.2, 353.0), (385.0, 360.0), (385.4, 367.0), (386.6, 374.0)),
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
    return (ground_drawing.View(sheet, SIDE, [EAR], [((396.4, 355.4), (444.3, 268.0), 3.2)], [((394.7, 358.6), 5.6), ((389.6, 368.0), 7.8)], HIDDEN),
            ground_drawing.View(sheet, EAR_FUR),
            ground_drawing.View(sheet, FRONT, (), [((201.5, 262.0), (201.5, 292.0), 1.6)], rich=1.15),  # the game's light takes some colour out of it there
            ground_drawing.View(sheet, BACK, (), [((837.6, 262.0), (837.6, 345.0), 1.6)], rich=1.25))


class Mane:
    """What the sheet shows at each place of the right half of the hood, and the shadow of the layers that lie on it."""

    def __init__(self, template, hood, step=(1 / 60, 1 / 480)):
        self.template, self.hood, self.step = template, hood, step
        self.side, self.ear, self.front, self.back = views()
        self.shader = Shader()
        dots = np.concatenate([view.dots for view in (self.side, self.front, self.back)])
        shine, self.shines = dots @ ground_drawing.LUM, np.arange(38.0, 207.0, 12.0)
        near = np.exp(-0.5 * ((shine[:, None] - self.shines) / 6.0) ** 2)
        usual = (near.T @ dots) / near.sum(axis=0)[:, None]
        self.usual = usual / (usual @ ground_drawing.LUM)[:, None]  # the hue that the drawing mostly has at each brightness

    def colour(self, shine, broad=None, own=1.0):
        """A colour of the sheet for a brightness. Around a place with the `broad` brightness and hue it has that hue (by the share
        `own`), and what is lighter or darker there differs from it as it mostly does in the drawing."""
        usual = lambda q: np.stack([np.interp(q, self.shines, self.usual[:, c]) for c in range(3)], axis=-1)
        hue = usual(shine)
        return shine[..., None] * (hue if broad is None else hue + (broad[..., 1:] - usual(broad[..., 0])) * own)

    def drawn(self, a, s):
        """What the sheet shows at place `a` and share `s`, from the view that the hood faces there: broad brightness with its
        hue, and the strokes. The first changes slowly from view to view, the strokes quickly, along a line that the hair follows.
        Last, how much of it is drawn there at all."""
        x, y, w = np.moveaxis(self.template.pixel(self.hood.on(a, s).reshape(-1, 3)).reshape(*a.shape, 3), -1, 0)
        places = (self.side, x), (self.front, 201.5 - np.abs(w)), (self.back, 837.6 - np.abs(w))
        broad, fine = zip(*(view.read(across, y) for view, across in places))
        shown = tuple(view.shows(across, y) for view, across in places)
        top = np.interp(s, (0.0, 0.1, 0.2, 0.3, 0.45, 0.55, 0.65, 0.8, 1.0), (1.9, 1.8, 1.6, 1.4, 1.3, 1.4, 1.6, 1.8, 1.9))
        out = []
        for views, da, ds, more in ((broad, 0.8, 0.12, 0.4), (fine, 0.35, 0.04, 0.0), (shown, 0.35, 0.04, 0.0)):
            crest, brow = 1.0 - smoothstep(top + more - da, top + more + da, a), 1.0 - smoothstep(0.29 - ds, 0.29 + ds, s)
            front, back = smoothstep(7.7 - da, 7.7 + da, a) + crest * brow, crest * (1.0 - brow)
            front, back = (q.reshape(q.shape + (1,) * (views[0].ndim - q.ndim)) for q in (front, back))
            out.append(views[0] * (1.0 - front - back) + views[1] * front + views[2] * back)
        return out

    def cover(self, locks):
        """Picture over place and share of the ground that the locks of a layer cover, from the points of their edges and middles."""
        out = np.zeros((int(round((self.hood.count - 1) / self.step[0])) + 1, int(round(1.15 / self.step[1])) + 1))
        for rows in locks:
            rows = [self.hood.place(np.abs(np.array(line) * (1, 0, 0)) + np.array(line) * (0, 1, 1)) for line in rows]
            for left, right in ((rows[0], rows[1]), (rows[1], rows[2])):
                for i in range(len(left) - 1):
                    for tri in ((left[i], right[i], right[i + 1]), (left[i], right[i + 1], left[i + 1])):
                        q = np.array(tri) / self.step
                        lo, hi = np.maximum(np.floor(q.min(0)).astype(int), 0), np.minimum(np.ceil(q.max(0)).astype(int) + 1, out.shape)
                        area = (q[1, 0] - q[0, 0]) * (q[2, 1] - q[0, 1]) - (q[1, 1] - q[0, 1]) * (q[2, 0] - q[0, 0])
                        if abs(area) < 1e-9 or (hi <= lo).any():
                            continue
                        x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]), indexing="ij")
                        b = ((x - q[0, 0]) * (q[2, 1] - q[0, 1]) - (y - q[0, 1]) * (q[2, 0] - q[0, 0])) / area
                        c = ((q[1, 0] - q[0, 0]) * (y - q[0, 1]) - (q[1, 1] - q[0, 1]) * (x - q[0, 0])) / area
                        out[lo[0] : hi[0], lo[1] : hi[1]] = np.maximum(out[lo[0] : hi[0], lo[1] : hi[1]], (b >= -0.02) & (c >= -0.02) & (b + c <= 1.02))
        return out

    def below(self, locks, soft=8.0, fall=6):
        """Soft shadow that a layer throws on the ones below it, and the line along its free edges."""
        over = np.maximum.accumulate(self.cover(locks)[:, ::-1], axis=1)[:, ::-1]  # its roots lie below the next layer
        wide, near = (_soft(np.pad(over, ((0, 0), (drop, 0)), mode="edge")[:, : over.shape[1]], s) for s, drop in ((soft, fall), (1.3, 0)))
        return wide * (1.0 - near), np.clip(1.0 - np.abs(near - 0.62) / 0.36, 0.0, 1.0)

    def strands(self, seed=5):
        """Strokes for the places over the shoulder that the sheet doesn't show, below the strap and beyond the drawn hem: the
        dark lines that end there run out into a tip, and new ones begin. Each with place, share, length along the hair, half
        width, drift, bend, how much darker or lighter it is and whether it runs on from a drawn one."""
        rng, out = np.random.default_rng(seed), []
        at, shares = np.linspace(3.9, 9.9, 241), np.linspace(0.5, 1.0, 126)
        _, fine, shown = self.drawn(*np.meshgrid(at, shares, indexing="ij"))
        shown[:, shares > 0.95] *= (at < 6.2)[:, None]
        edge = shares[[np.flatnonzero(row > 0.9)[-1] if (row > 0.9).any() else 0 for row in shown]]
        line = self.template.pixel(self.hood.on(at, np.full(at.shape, 0.9)))
        scale = np.linalg.norm(np.gradient(line, axis=0), axis=1) / (at[1] - at[0])  # pixels of the sheet for each place
        far = np.concatenate([[0.0], np.cumsum(0.5 * (scale[1:] + scale[:-1]) * np.diff(at))])
        dark = np.array([row[max(0, int(np.searchsorted(shares, e)) - 3)] for row, e in zip(fine, edge)]) < -12.0
        starts = np.flatnonzero(np.diff(np.concatenate([[0], dark.astype(int), [0]])))
        for a, b in starts.reshape(-1, 2):
            m = (a + b - 1) // 2
            out.append((at[m], edge[m] - 0.015, 0.20, 0.5 * (b - a) * (at[1] - at[0]), 0.9, 0.0, -34.0, True))
        for step, rows, wide, much in ((9.0, 2, (1.4, 2.6), (9.0, 17.0)), (5.5, 3, (0.6, 1.3), (-42.0, -24.0))):
            for row in range(rows):
                for x in np.arange(0.5 * step * (row % 2), far[-1], step) + rng.uniform(-0.35, 0.35, int(np.ceil((far[-1] - 0.5 * step * (row % 2)) / step))) * step:
                    a0 = np.interp(x, far, at)
                    first = np.interp(a0, at, edge) - 0.05 + 0.12 * row + rng.uniform(0.0, 0.10)
                    out.append((a0, first, rng.uniform(0.16, 0.32), rng.uniform(*wide) / np.interp(a0, at, scale), 0.9, rng.uniform(-0.08, 0.08), rng.uniform(*much), False))
        return out

    @staticmethod
    def stroked(a, s, strokes):
        """How much these strokes change the brightness at place `a` and share `s`."""
        out = np.zeros(a.shape)
        for a0, first, long, wide, drift, bend, much, runs_on in strokes:
            t = (s - first) / long
            on = (t > 0.0) & (t < 1.0)
            if on.any():
                u = np.clip(t, 0.0, 1.0)
                half = wide * ((1.0 - u) ** 0.8 if runs_on else np.sin(np.pi * u**0.7) ** 0.8)
                d = np.abs(a - a0 - drift * long * u - bend * np.sin(np.pi * u))
                cover = np.clip((half - d) / 0.016 + 0.5, 0.0, 1.0) * on * np.clip(half / 0.012, 0.0, 1.0)
                out += (much - out) * cover
        return out

    def tips(self, ways, seed=6):
        """Strokes for the tips of the rim before the saddle, which reach farther than the drawn mane: they run beside the middle
        line of each lock from where the drawing ends and meet in its tip. Each with points, half width in pixels of the sheet,
        how much darker or lighter it is, and the pixels for one place and for the whole way down."""
        rng, out, share = np.random.default_rng(seed), [], np.linspace(0.0, 1.0, 41)
        for way in ways:
            a, s = way[-3]
            p = self.template.pixel(self.hood.on(np.array((a - 0.1, a + 0.1, a, a)), np.array((s, s, s - 0.05, s + 0.05))))
            size = np.array((np.linalg.norm(p[1] - p[0]) / 0.2, np.linalg.norm(p[3] - p[2]) / 0.1))
            line = curve(np.array(way[-4:]) * size, share)
            flow = np.gradient(line, axis=0)
            side = np.stack([-flow[:, 1], flow[:, 0]], axis=1) / np.linalg.norm(flow, axis=1, keepdims=True)
            for off, half, much in ((-0.84, 1.0, -30.0), (-0.58, 1.8, 14.0), (-0.34, 0.8, -26.0), (-0.06, 2.0, 16.0), (0.22, 0.9, -30.0), (0.50, 1.6, 13.0), (0.76, 1.1, -32.0)):
                t = np.linspace(rng.uniform(0.18, 0.40), rng.uniform(0.84, 1.0), 90)
                at, across = (np.stack([np.interp(t, share, q[:, j]) for j in (0, 1)], axis=1) for q in (line, side))
                fan = (off + rng.uniform(-0.08, 0.08)) * 0.36 * size[0] * (1.0 - t**3)
                out.append(((at + fan[:, None] * across) / size, half * rng.uniform(0.85, 1.15), much, size))
        return out

    @staticmethod
    def traced(a, s, lines):
        """How much the strokes of `tips` change the brightness at place `a` and share `s`."""
        out, at = np.zeros(a.shape), np.stack([a, s], axis=-1)
        for points, half, much, size in lines:
            on = ((at > points.min(axis=0) - 2.0 * half / size) & (at < points.max(axis=0) + 2.0 * half / size)).all(axis=-1)
            if on.any():
                gap = np.linalg.norm((at[on][:, None] - points) * size, axis=2)
                u = np.linspace(0.0, 1.0, len(points))[gap.argmin(axis=1)]
                cover = np.clip((half * np.sin(np.pi * u**0.6) ** 0.7 - gap.min(axis=1)) / 0.35 + 0.5, 0.0, 1.0)
                out[on] += (much - out[on]) * cover
        return out

    def spread(self, width, height, low, hems, ways):
        """The hood from the parting to the throat and from the root to the share `low` of the way to its rim. `hems` are the
        free edges of its layers, `ways` the middle lines of the locks at the rim that get strokes of their own."""
        out, marks = np.empty((height, width, 3)), [(shadow, line, self.hood.place(locks[0][1][:1])[0, 0], *self.below(locks)) for shadow, line, locks in hems]
        strokes, lines = self.strands(), self.tips(ways)
        a = ((np.arange(width) + 0.5) / width - 0.003) / 0.994 * (self.hood.count - 1.0)
        s = ((np.arange(height) + 0.5) / height * 0.75 - 0.002) / 0.745 * low
        for i in range(0, height, 128):
            x, y = np.meshgrid(np.clip(a, 0.0, self.hood.count - 1.0), np.maximum(s[i : i + 128], 0.0))
            broad, fine, shown = self.drawn(x, y)
            past = smoothstep(0.93, 0.985, y) * smoothstep(5.8, 6.6, x)  # the tips of the dark hem reach farther than drawn
            new = np.maximum(past, (1.0 - smoothstep(0.80, 0.97, shown)) * smoothstep(3.6, 4.2, x))  # without the ink line around the mane
            shine = broad[..., 0] + fine * (1.0 - new)
            for shadow, line, first, wide, near in marks:
                wide, near = (_between(q[..., None], x / self.step[0], y / self.step[1])[..., 0] * smoothstep(first, first + 1.2, x) for q in (wide, near))  # its side sinks into the hair below
                shine = shine - shadow * wide - line * near * np.maximum(shine - INK, 0.0)
            shine = shine + (np.minimum(shine, 74.0) - shine) * past
            shine = np.maximum(shine + self.stroked(x, y, strokes) + self.traced(x, y, lines) * (1.0 - smoothstep(0.5, 1.0, shown)), np.minimum(shine, 44.0))
            out[i : i + 128] = self.shader.encode(self.colour(shine, broad, 1.0 - past[..., None]))
        return out


def _soft(a, s):
    k = np.exp(-0.5 * (np.arange(-int(3 * s) - 1, int(3 * s) + 2) / s) ** 2)
    for axis in (0, 1):
        a = np.apply_along_axis(lambda row: np.convolve(np.pad(row, len(k) // 2, mode="edge"), k / k.sum(), "valid"), axis, a)
    return a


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


def seen(view, window, top=196.0):
    """Painter for a cell that shows a part of one of the views as it is: from `x0`, `y0` to `x1`, `y1` in pixels of the sheet.
    `view` names one of those of the mane or is the outline of another part of the sheet. Nothing gets lighter than `top`."""
    def draw(w, h, _rng, mane):
        x0, y0, x1, y1 = window
        x, y = np.meshgrid(((np.arange(w) + 0.5) / w - 0.02) / 0.96, ((np.arange(h) + 0.5) / h - 0.004) / 0.992)
        x, y = x0 + (x1 - x0) * x, y0 + (y1 - y0) * y
        broad, fine = (getattr(mane, view) if isinstance(view, str) else ground_drawing.View(ground_drawing.colours(SHEET), view, **SMALL)).read(x, y)
        return mane.shader.encode(mane.colour(np.minimum(broad[..., 0] + fine, top), broad))
    return draw


def under(w, h, rng, mane):
    """Dark fur for undersides, lighter and darker by strands."""
    v, u = np.meshgrid((np.arange(h) + 0.5) / h, (np.arange(w) + 0.5) / w, indexing="ij")
    flow, shine = u + 0.03 * np.sin(2 * math.pi * (0.8 * v + rng.uniform())), np.full((h, w), 66.0)
    for i in range(12):
        at, top, half = (i + 0.5) / 12 + rng.uniform(-0.03, 0.03), rng.uniform(-0.2, 0.4), rng.uniform(0.018, 0.045)
        x = np.clip((v - top) / rng.uniform(0.4, 0.7), 0.0, 1.0)
        shine += (7.0 if i % 2 else -9.0) * np.exp(-0.5 * ((flow - at) / half) ** 2) * np.sin(math.pi * x)
    return mane.shader.encode(mane.colour(shine - 14.0 * smoothstep(0.7, 1.0, v)))


def wisp(w, h, rng, mane):
    """One lock of the dark fur at the elbow: light strands at its root, a dark line along its edges and a dark tip."""
    v, u = np.meshgrid((np.arange(h) + 0.5) / h, (np.arange(w) + 0.5) / w, indexing="ij")
    flow, shine = u + 0.06 * np.sin(2 * math.pi * (0.7 * v + rng.uniform())), 74.0 - 22.0 * smoothstep(0.35, 0.95, v)
    for i in range(9):
        at, half, top, long = (i + 0.5) / 9 + rng.uniform(-0.03, 0.03), rng.uniform(0.022, 0.05), rng.uniform(-0.25, 0.35), rng.uniform(0.45, 0.8)
        x = np.clip((v - top) / long, 0.0, 1.0)
        light = 15.0 + 26.0 * smoothstep(0.45, 0.0, v) if i % 2 else -17.0
        shine = shine + light * smoothstep(1.0, 0.45, np.abs(flow - at) / (half * np.sin(math.pi * x) ** 0.7 + 1e-4)) * (x > 0.0) * (x < 1.0)
    edge = smoothstep(0.11, 0.05, np.minimum(u, 1.0 - u)) * smoothstep(0.25, 0.55, v)
    return mane.shader.encode(mane.colour(shine + (INK - shine) * 0.8 * edge))


def hollow(w, h, rng, mane):
    """Fur in the hollow behind the rim, seen from behind: strands in the shade that hang down and end in points."""
    v, u = np.meshgrid((np.arange(h) + 0.5) / h, (np.arange(w) + 0.5) / w, indexing="ij")
    flow, shine = u + 0.05 * np.sin(2 * math.pi * (1.3 * v + rng.uniform())) + 0.02 * np.sin(2 * math.pi * (3.1 * v + rng.uniform())), np.full((h, w), 64.0)
    for i in range(64):
        at, top, long, half = rng.uniform(0.0, 1.0), rng.uniform(0.30, 0.86), rng.uniform(0.10, 0.24), rng.uniform(0.016, 0.045)
        x = (v - top) / long + 0.5
        wide = half * np.clip(1.0 - x, 0.0, 1.0) ** 0.6 * np.clip(6.0 * x, 0.0, 1.0)
        lock = smoothstep(1.15, 0.75, np.abs(flow - at) / np.maximum(wide, 1e-4)) * (x > 0.0) * (x < 1.0)
        shine += (rng.uniform(44.0, 104.0) - shine) * 0.8 * lock
    return mane.shader.encode(mane.colour(shine))


def paint(path, comb, cells, grid, low, size=2048):
    """Writes the picture: the hood in the rows of cells above the last one, and below it the `cells` with their painters."""
    w, h = size // grid[0], size // grid[1]
    mane = Mane(comb.t, comb.hoods[1])
    img = np.repeat(mane.shader.encode(mane.colour(np.array([60.0]))), size * size, axis=0).reshape(size, size, 3)
    img[: size - h] = mane.spread(size, size - h, low, comb.hems, comb.rim)
    for cell, draw in cells:
        row, col = divmod(cell, grid[0])
        img[row * h : (row + 1) * h, col * w : (col + 1) * w] = draw(w, h, np.random.default_rng(100 + cell), mane)
    _save(img, path)
