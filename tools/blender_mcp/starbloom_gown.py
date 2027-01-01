#!/usr/bin/env python3
"""
The Starbloom gown (platinum, set Aurora): a night-blue dress of star petals in three tiers, short in front and long behind, open
at the back for riding, with a star-point collar, sheer hip drapes and a small shimmering bow with two long ribbons.

build_dresses.py takes it in with `DRESSES.update(starbloom_gown.dresses(module))`. The skirt is a function of its own, because
the separate Starbloom skirt has the same petals.
"""
import contextlib
import math

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import dress_coat_tucks
import starbloom_kit as sk
import starbloom_shapes as shapes
import starbloom_sliders
from starbloom_kit import NIGHT, TRIM, gauss, lerp, light, smoothstep

TRI_BUDGET = 12000
BROOCH = Vector((0.0, 0.1270, 1.2440))
BOW_Z = 1.064                    # height of the knot
FROM_OUTSIDE = {"drapes": 0, "upper_tier": 1, "middle_tier": 2, "long_tier": 3, "short_back": 4, "petticoat": 5}
BUILT = []                       # the points of the last skirt that was built, and the layer of each of them
LINING = []                      # the points of the lining of the last collar, and the point of the cloth over each of them

# Cloth angle -> angle in the skirt cage. The long back is open in the middle, and each half hangs on its own side alone.
OPEN_SHARE = ((0.0, 0.0), (20.0, 20.0), (44.0, 60.0), (100.0, 60.0), (130.0, 120.0), (157.0, 160.0), (180.0, 160.0))


def rad(x: float) -> float:
    return math.radians(x)


def waist_line(phi: float, point: float = 0.966, side: float = 1.032, back: float = 1.024) -> float:
    """Height of the waist: a long point in front, a small one behind."""
    front = max(0.0, math.cos(phi))
    x = abs(math.sin(phi))
    behind = lerp(side - 0.002, back, max(0.0, -math.cos(phi)))
    return lerp(behind, lerp(point, side, min(1.0, x / 0.97) ** 0.92), smoothstep(0.0, 0.10, front))


class Skirt:
    """The petal skirt. `cut` = the dressmaking module, `top(phi)` = height of its upper edge."""

    # Where the skirt layers lie, as distance to the shell: at the waist and below the hips
    LAYERS = {"upper": (0.0062, 0.0060), "middle": (0.0030, -0.0120), "long": (0.0030, -0.0230), "short": (0.0002, -0.0320),
              "petticoat": (-0.0020, -0.0620), "drape": (0.0110, 0.0250)}

    DROP = 0.0085                 # how far below the waistline the petals start, so that the piping of the waist stays free
    FLARE = ((0.02, 0.318), (0.20, 0.314), (0.30, 0.304), (0.40, 0.291), (0.50, 0.268), (0.60, 0.233), (0.65, 0.211), (0.70, 0.187),
             (0.78, 0.144), (0.85, 0.102))                                          # extra radius over the height
    WAIST = ((0.90, 0.070), (0.94, 0.042), (0.97, 0.022), (1.00, 0.0095), (1.03, 0.0045))

    def __init__(self, cut, gb, form, top):
        self.cut, self.gb, self.form, self.top = cut, gb, form, top
        self.shell = cut.SkirtShell(form, gb.base_offset, cut.Curve(list(self.FLARE + self.WAIST)), bustle=0.016, hands=0.40)

    def sew(self, makers: dict) -> list:
        """Makes the layers, {name: arguments}. Returns the layer of each point, counted from the outside, -1 for anything else."""
        verts, layers, sizes = self.gb.bm.verts, [], []
        count = lambda: sum(len(f.verts) - 2 for f in self.gb.bm.faces)
        for name, more in makers.items():
            before = count()
            getattr(self, name)(**more)
            sizes.append(f"{name} {count() - before}")
            layers += [FROM_OUTSIDE.get(name, -1)] * (len(verts) - len(layers))
        print("[Starbloom] skirt triangles:", ", ".join(sizes))
        return layers

    def note(self, layers: list):
        """Keeps the layers of the finished piece for `one_movement`. All that was made after the skirt belongs to none of them."""
        verts = self.gb.bm.verts
        BUILT[:] = [np.array([v.co[:] for v in verts]), np.array(layers + [-1] * (len(verts) - len(layers)))]

    def layer(self, name: str):
        """A surface function for one of the layers."""
        at_waist, full = self.LAYERS[name]

        def surface(z: float, phi: float, extra: float = 0.0):
            return self.shell.point(z, phi, lerp(at_waist, full, smoothstep(0.985, 0.82, z)) + extra)
        return surface

    @staticmethod
    def glow(start: float, strength: float):
        """Colours of a petal: night blue above, and the light rises from its hem. The masks give it rays and other colours."""
        def colour(x: float, s: float):
            return light(strength * smoothstep(start, 1.0, s + 0.05 * math.cos(5.0 * x)) ** 0.85 * (1.0 - 0.16 * x * x))
        return colour

    @staticmethod
    def inside(turn: float = 0.0):
        """Colours of the lining: a pale sky with light in it."""
        def colour(x: float, s: float):
            return light(1.38 + 0.13 * math.sin(3.0 * x + 2.2 * s + turn), 0.50 - 0.16 * s)
        return colour

    def under_bodice(self, z: float, phi: float):
        """The hidden strip of the skirt under the lower edge of the bodice."""
        return self.form.point(z, phi, 0.0042)

    def upper_tier(self, last: float = 152.0, front_rows=None):
        """Seven petals. Each one lies over the petal in front of it. `front_rows` = own rows for the three in front."""
        surface, tag = self.layer("upper"), self.cut.TAG_OPEN
        half, rows = last / 7.0, (0.0, 0.07, 0.15, 0.24, 0.34, 0.52, 0.68, 0.82)        # closer together below the sheer drapes
        for k in range(-3, 4):
            side = -1.0 if k < 0 else 1.0
            mid = 2.0 * half * k
            tuck = 1.6
            # x = 1 is the back edge on her left side and the front edge on her right side
            lo, hi = mid - half, mid + half
            if k > 0:
                lo -= 0.0
            lo -= tuck if k < 0 else 0.0
            hi += tuck if k > 0 else 0.0
            if k == 0:
                lo, hi = lo - tuck, hi + tuck
            if abs(k) == 3:
                lo, hi = (mid - half, last) if k > 0 else (-last, mid + half)

            def relief(x, z, k=k, side=side):
                low = smoothstep(0.96, 0.72, z)
                order = 0.0 if k == 0 else -x * side
                over = lerp(0.0012, 0.0050, low) * (order if k else -abs(x) ** 3)
                pleat = 0.0055 * low * math.cos(2.5 * math.pi * x)
                return over + pleat + 0.010 * low * (1.0 - x * x) + 0.010 * smoothstep(0.78, 0.66, z)

            borders = (False, False) if k == 0 else ((True, abs(k) == 3) if k > 0 else (abs(k) == 3, True))
            sk.petal(self.gb, surface, lambda z, a=rad(lo), b=rad(hi): (a, b), lambda phi: self.top(phi) - self.DROP,
                     0.664 - 0.006 * abs(k), shapes.PETAL_STAR, self.glow(0.26, 0.66), tag, relief,
                     borders=borders, n_col=8, rows=rows if abs(k) > 1 else front_rows or rows, lining=self.inside(float(k)), lining_from=0.6, tuck=self.under_bodice)
        # A small star on every notch between two petals
        for k in range(-3, 3):
            phi = (2.0 * k + 1.0) * half
            outer = lambda z, p, extra: surface(z, p, 0.0105 + extra)
            sk.small_star(self.gb, outer, 0.785 - 0.006 * abs(k + 0.5), rad(phi), 0.021, tag, lift=0.0060)

    def fall(self, name: str, side: float, back: float, parts, radius: float, tip_at: float, z_top: float, z_tip: float, depth: float,
             sweep, wave, colour, lining, n_main: int = 9, rows=(0.0, 0.25, 0.48, 0.68, 0.84)):
        """
        A long petal at the hip that ends in front in a deep fold, like a waterfall. `back` = angle of its back edge, `parts` = metres
        of cloth before, in and after the fold, `tip_at` = metres from the back edge to its lowest point, `sweep` = (rise, from, to)
        of the hem towards the front. `wave(c, low)` = height of its folds, c metres from the back edge.
        """
        main, middle, front = parts
        route, half = sk.waterfall(side, rad(back), main, middle, front, radius)
        places = [main * i / n_main for i in range(n_main)] + [main - 0.012, main + 0.003]
        places += [main + middle * f for f in (0.28, 0.52, 0.76)] + [main + middle - 0.003, main + middle + 0.014]
        places += [main + middle + front * f for f in (0.28, 0.52, 0.76, 1.0)]
        columns = sorted((1.0 - c / half) * side for c in places)
        tip = (1.0 - tip_at / half) * side
        columns = sorted(min(columns, key=lambda q: abs(q - x)) if x != tip else tip for x in columns)
        nearest = min(range(len(columns)), key=lambda i: abs(columns[i] - tip))
        columns[nearest] = tip

        def metres(x: float) -> float:
            return (1.0 - x * side) * half

        def relief(x, z):
            c = metres(x)
            return wave(c, smoothstep(0.72, 0.46, z)) * smoothstep(main - 0.010, main - 0.11, c)

        def rise(x: float) -> float:
            return sweep[0] * smoothstep(sweep[1], sweep[2], metres(x) - tip_at)
        sk.petal(self.gb, self.layer(name), None, lambda phi: z_top, z_tip, shapes.PETAL_SCROLL, colour, self.cut.TAG_OPEN, relief, tip=tip,
                 sweep=rise, borders=(side > 0.0, side < 0.0), rows=rows, edge=0.0100, depth=depth, lining=lining, lining_from=0.2,
                 route=route, half=half, columns=columns, thick=0.0026, room=lambda x: 0.0070 * smoothstep(main - 0.02, main - 0.10, metres(x)))

    def middle_tier(self):
        """Two wide petals on each side under the upper tier. The front one falls in a deep fold that shows its lining."""
        surface, tag = self.layer("middle"), self.cut.TAG_OPEN
        for side in (-1.0, 1.0):
            a, b = (rad(95.0), rad(149.0)) if side > 0.0 else (rad(-149.0), rad(-95.0))

            def relief(x, z, side=side):
                low = smoothstep(0.72, 0.48, z)
                return (lerp(0.0008, 0.0055, low) * -x * side + 0.0095 * low * (1.0 + math.cos(3.0 * math.pi * x * side + 1.6))
                        + 0.014 * smoothstep(0.60, 0.46, z))
            sk.petal(self.gb, surface, lambda z, a=a, b=b: (a, b), lambda phi: 0.800, 0.440, shapes.PETAL_SCROLL, self.glow(0.10, 0.66), tag,
                     relief, tip=0.05 * side, borders=(True, True), n_col=14, rows=(0.0, 0.25, 0.48, 0.68, 0.84), edge=0.0100, depth=0.075,
                     lining=self.inside(2.0), lining_from=0.2)
            self.fall("middle", side, 101.0, (0.420, 0.088, 0.195), 0.398, 0.150, 0.800, 0.474, 0.075, (0.160, 0.15, 0.56),
                      lambda c, low: 0.0095 * low * (1.0 + math.cos(26.0 * c - 3.4)) + 0.010 * low, self.glow(0.10, 0.66), self.inside(1.0))

    @staticmethod
    def split(z: float) -> float:
        """Half of the opening at the back, in degrees."""
        return lerp(4.0, 19.0, smoothstep(1.02, 0.26, z) ** 0.9)

    def long_tier(self):
        """The long back: on each side a petal at the hip, and a panel whose point hangs at the opening in the middle."""
        surface, tag = self.layer("long"), self.cut.TAG_OPEN
        for side in (-1.0, 1.0):
            self.fall("long", side, 118.0, (0.560, 0.082, 0.190), 0.424, 0.200, 0.760, 0.330, 0.070, (0.205, 0.23, 0.66),
                      lambda c, low: 0.0160 * low * (math.cos(21.0 * c - 0.6) - 1.0) + 0.030 * smoothstep(0.75, 1.0, low), self.glow(0.20, 0.68),
                      self.inside(2.0), n_main=11, rows=(0.0, 0.22, 0.44, 0.64, 0.82))

            def relief(x, z, side=side):
                low = smoothstep(0.66, 0.34, z)
                return (-0.0060 * low * x * side + 0.0170 * low * (math.cos(2.5 * math.pi * x - 0.9 * side + 2.0) - smoothstep(0.40, 0.52, z))
                        + 0.020 * smoothstep(0.42, 0.24, z))

            def back(z, side=side):
                inner, outer = rad(180.0 - self.split(z)), rad(112.0)
                return (outer, inner) if side > 0.0 else (-inner, -outer)
            sk.petal(self.gb, surface, back, lambda phi: self.top(phi) - self.DROP, 0.214, shapes.PETAL_SCROLL,
                     self.glow(0.46, 0.72), tag, relief, tip=side, depth=0.120, borders=(side < 0.0, side > 0.0), n_col=10,
                     rows=(0.0, 0.34, 0.60, 0.82), high=(0.785, 0.735, 0.685, 0.585, 0.485, 0.385), edge=0.0110,
                     lining=self.inside(3.0), lining_from=0.12, shift=0.020, tuck=self.under_bodice)

    def short_back(self):
        """The petal that shows through the opening at the back, above the lace frill."""
        half = 27.0
        sk.petal(self.gb, self.layer("short"), lambda z: (rad(180.0 - half), rad(180.0 + half)), lambda phi: self.top(phi) - self.DROP, 0.668,
                 shapes.PETAL_STAR, self.glow(0.34, 0.58), self.cut.TAG_DRESS,
                 lambda x, z: 0.005 * smoothstep(0.95, 0.70, z) * math.cos(2.5 * math.pi * x), borders=(False, False), n_col=8,
                 tuck=self.under_bodice)

    def petticoat(self, n: int = 22, top: float = 0.930):
        """A white underskirt with two rows of frills in `n` folds. It closes the skirt all around."""
        gb, tag = self.gb, self.cut.TAG_DRESS
        surface = self.layer("petticoat")
        outward = lambda p: Vector((p.x, p.y, 0.0))
        shade = light(1.45, 0.62)
        rows = [[surface(z, 2.0 * math.pi * c / n) for c in range(n)] for z in (top, 0.840, 0.745)]
        sk.grid(gb, rows, lambda r, c, cell: sk.plain_uv(0.5, 0.2 + 0.3 * r), lambda r, c, cell: shade, tag, closed=True, outward=outward)
        m = 6                                                     # columns in one fold
        for z0, z1, out, turn, depth in ((0.744, 0.604, 0.006, 0.0, 0.0150), (0.734, 0.640, 0.021, 0.5, 0.0120)):
            rows, pale = [], []
            for s in (0.0, 0.40, 0.72, 1.0):
                row, tones = [], []
                for c in range(m * n):
                    a = 2.0 * math.pi * (c / m + turn) / n
                    fold = math.cos(2.0 * math.pi * c / m)
                    # Flatter at the sides and behind, where the long petals lie over it
                    free = lerp(0.34, 1.0, smoothstep(-0.25, 0.72, math.cos(a)))
                    wide = (1.0 + 0.28 * math.sin(3.0 * a + 2.0 * turn) + 0.18 * math.sin(7.0 * a)) * free
                    # A fold swings out at the hem, and the hem dips where the cloth comes forward
                    row.append(surface(lerp(z0, z1, s) - 0.0050 * s * fold * wide, a + 0.020 * s * math.sin(4.0 * math.pi * c / m) / m * 3.0,
                                       (out + 0.010 * s * s) * free + depth * (0.12 + 0.88 * s) * fold * wide))
                    tones.append(light(1.45, lerp(0.58, 0.97, 0.5 + 0.5 * fold) - 0.10 * (1.0 - s)))
                rows.append(row)
                pale.append(tones)
            sk.grid(gb, rows, lambda r, c, cell: shapes.small_uv(shapes.PLAIN_V, (c % 2) * 0.5 + 0.25, 0.2 + 0.2 * r, False),
                    lambda r, c, cell, pale=pale: pale[r][c % (m * n)], tag, closed=True, outward=outward)

    def drapes(self, n: int = 14):
        """Two sheer drapes from the point of the waist around the hips to the bow."""
        cut = self.cut
        surface = self.layer("drape")
        low = cut.Curve([(4.0, 0.950), (13.0, 0.921), (24.0, 0.884), (38.0, 0.856), (60.0, 0.841), (90.0, 0.834), (125.0, 0.838), (160.0, 0.862)])
        for side in (-1.0, 1.0):
            rows = []
            shares = (0.0, 0.16, 0.30, 0.41, 0.56, 0.67, 0.80, 0.92, 1.0)
            folds = (0.0, 0.0080, 0.0010, 0.0065, 0.0005, 0.0085, 0.0020, 0.0050, 0.0)
            tones = (0.34, 0.36, 0.20, 0.40, 0.24, 0.44, 0.30, 0.42, 0.42)
            last = len(shares) - 1
            for r, s in enumerate(shares):
                row = []
                for c in range(n + 1):
                    deg = 4.0 + 156.0 * (c / n) ** 1.15
                    phi = side * rad(deg)
                    z = lerp(self.top(phi) - self.DROP, low(deg), s)
                    swell = smoothstep(4.0, 40.0, deg) * smoothstep(164.0, 130.0, deg)
                    free = 0.0075 * smoothstep(105.0, 145.0, deg) * smoothstep(0.02, 0.25, s)      # full hips press the petals up there
                    row.append(surface(z, phi, (folds[r] + 0.006 * s) * swell + free))
                rows.append(row)
            sk.grid(self.gb, rows, lambda r, c, cell: sk.ribbon_uv(0.1 + 0.8 * shares[r], 0.04 + 0.5 * c / n, True),
                    lambda r, c, cell: light(1.42 - 0.10 * shares[r], 0.74 if cell[0] >= last - 1 else tones[r]),
                    cut.TAG_OPEN, mat="mat_sheer", outward=lambda p: Vector((p.x, p.y, 0.0)))
            sk.small_star(self.gb, lambda z, phi, extra: surface(z, phi, 0.0115 + extra), 0.868, side * rad(47.0), 0.021, cut.TAG_OPEN)

    def bow(self, size: float = 0.116, z: float = BOW_Z, short: float = 0.0):
        """
        A bow that sits high enough to stay clear of the saddle, and on each side a ribbon with a fold.
        `short` = length of plain ribbons with a notch at their end, instead.
        """
        cut, gb = self.cut, self.gb
        start = z - 0.010                                              # behind the knot
        for side in (-1.0, 1.0):
            def path(z0, z1, spread, lift, width, steps):
                pts, facing, widths = [], [], []
                for i in range(steps + 1):
                    t = i / steps
                    phi = math.pi - side * rad(spread(t))
                    pts.append(self.shell.point(lerp(z0, z1, t), phi, lift(t)))
                    facing.append(self.form.direction(phi) + Vector((0.0, 0.0, 0.25)))
                    widths.append(width(t))
                return pts, facing, widths

            def shimmer(x, t, side=side):
                return light(1.0 + 0.42 * (1.0 - smoothstep(0.02, 0.34, t)) + 0.80 * smoothstep(0.60, 1.0, t + 0.16 * x * side), 0.40 - 0.14 * t)

            def tail(x, t, side=side):
                return light(1.0 + 0.85 * smoothstep(0.30, 0.95, t + 0.15 * x * side), 0.34 - 0.10 * t)
            if short:
                sk.ribbon(gb, *path(start, start - short, lambda t: 5.0 + 15.0 * smoothstep(0.0, 0.85, t), lambda t: lerp(0.016, 0.030, smoothstep(0.0, 0.3, t)),
                                    lambda t: lerp(0.015, 0.041, smoothstep(0.0, 0.9, t)), 7), shimmer, cut.TAG_OPEN, cup=0.007, point=-0.034,
                          slant=0.045 * side, back=lambda x, t: light(1.55 + 0.3 * math.sin(5.0 * t), 0.45), v=(0.02, 0.60))
                continue
            # x = 1 is the inner side on her left and the outer side on her right. The inner side is the longer one.
            sk.ribbon(gb, *path(start, 0.415, lambda t: 5.0 + 23.0 * smoothstep(0.0, 0.62, t) + 4.0 * t,
                                lambda t: lerp(0.016, 0.032, smoothstep(0.0, 0.25, t)) + 0.006 * math.sin(7.0 * t),
                                lambda t: lerp(0.015, 0.062, smoothstep(0.0, 0.85, t)), 9), shimmer, cut.TAG_OPEN, cup=0.010, point=0.0,
                      slant=0.125 * side, back=lambda x, t: light(1.55 + 0.3 * math.sin(5.0 * t), 0.45))
            sk.ribbon(gb, *path(0.500, 0.270, lambda t: 31.0 - 5.5 * t, lambda t: 0.0250 + 0.010 * t,     # its narrow start is hidden
                                lambda t: lerp(0.024, 0.044, smoothstep(0.0, 0.5, t)), 5), tail, cut.TAG_OPEN, cup=0.006, point=0.0, slant=0.155 * side,
                      back=lambda x, t: light(1.55, 0.45), v=(0.70, 0.98))

        def satin(x, y):
            return light(1.26 + 0.34 * math.sin(5.6 * x + 1.5 * y + 0.4), 0.46 + 0.12 * x * abs(y) - 0.20 * (1.0 - x) * (1.0 - abs(y)))
        centre = self.form.point(z, math.pi, gb.base_offset + 0.020)
        sk.bow(gb, centre, Vector((0.0, -1.0, 0.22)), size, satin, cut.TAG_TORSO, droop=0.10, angle=0.06, knot=light(1.45, 0.45))


def bodice(cut, gb, form, low):
    """Fitted bodice with a heart-shaped edge, piped seams and a fleur above the point of the waist."""
    base = gb.base_offset
    n = 48

    def z_top(phi: float) -> float:
        front = max(0.0, math.cos(phi))
        x = abs(math.sin(phi))
        z = 1.222 + 0.008 * gauss(x - 0.36, 0.20) * front - 0.028 * gauss(x, 0.13) * front - 0.010 * x ** 4
        return lerp(z + 0.012 * max(0.0, -math.cos(phi)), 1.184, smoothstep(0.84, 1.0, x))

    def angle(c: int) -> float:
        k = c if c <= n // 2 else c - n
        a = abs(k) / (n // 2)
        return math.copysign(math.pi * (0.84 * a + 0.16 * a * a), k)

    shares = (0.0, 0.10, 0.24, 0.40, 0.56, 0.72, 0.87, 1.0)
    rows = [[form.skin(z_top(angle(c)) - 0.012, angle(c), 0.0050) for c in range(n)],
            [form.point(z_top(angle(c)) + 0.0020, angle(c), base + 0.0026) for c in range(n)],
            [form.point(z_top(angle(c)) - 0.0060, angle(c), base + 0.0030) for c in range(n)]]
    rows += [[form.point(lerp(z_top(angle(c)) - 0.0060, low(angle(c)), s), angle(c), base) for c in range(n)] for s in shares[1:]]

    def uv(r, c, cell):
        if cell[0] < 2:
            return sk.plain_uv(0.5 + 0.4 * math.cos(angle(c % n)), 0.2 + 0.2 * r)
        phi = angle(c % n)
        s = shares[r - 2] if r > 2 else 0.0
        p = form.point(lerp(z_top(phi) - 0.006, low(phi), s), phi, base)
        if max(abs(angle(cell[1])), abs(angle((cell[1] + 1) % n))) > rad(75.0):
            return sk.plain_uv(0.5 + 0.45 * math.cos(phi), 0.1 + 0.8 * s)
        return shapes.bodice_uv(p.x, p.z - 0.966)

    def zone(r, c, cell):
        if cell[0] < 2:
            return TRIM
        phi = abs(angle(c % n))
        s = shares[r - 2] if r > 2 else 0.0
        return light(0.42 * smoothstep(0.45, 1.0, s) * smoothstep(rad(75.0), rad(20.0), phi))

    outward = lambda p: p - form.axis(p.z)
    sk.grid(gb, rows, uv, zone, cut.TAG_DRESS, closed=True, outward=outward)

    def raised(path, width: float, height: float, closed: bool = False):
        """A rounded piping on the cloth along (z, phi) points."""
        lines = [[], [], []]
        m = len(path)
        for i, (z, phi) in enumerate(path):
            (za, pa), (zb, pb) = (path[i - 1] if i or closed else path[i]), (path[(i + 1) % m] if i < m - 1 or closed else path[i])
            r = form.radius(z, phi)
            turn = math.remainder(pb - pa, 2.0 * math.pi) * r
            size = max(math.hypot(turn, zb - za), 1e-6)
            across = (-(zb - za) / size, turn / size)
            for j, line in enumerate(lines):
                d = (j - 1) * width * 0.5
                line.append(form.point(z + across[1] * d, phi + across[0] * d / r, base + (height if j == 1 else 0.0006)))
        sk.grid(gb, lines, lambda r, c, cell: sk.plain_uv(), lambda r, c, cell: TRIM, cut.TAG_DRESS, sk.PART_TRIM, closed=closed, outward=outward)

    for phi0, phi1 in ((48.0, 42.0), (-48.0, -42.0), (146.0, 152.0), (-146.0, -152.0)):
        path = []
        for i in range(9):
            s = i / 8.0
            phi = rad(lerp(phi0, phi1, s))
            path.append((lerp(z_top(phi) - 0.004, low(phi) + 0.003, s), phi))
        raised(path, 0.0052, 0.0034)
    raised([(low(angle(c)) - 0.0005, angle(c)) for c in range(n)], 0.0115, 0.0058, closed=True)
    return z_top


# The collar of star points, on her right side: (inner edge, outer edge, columns up to here). Points and notches by turns.
COLLAR_NODES = (
    ((0.000, 0.0960, 1.2640), (0.000, 0.1200, 1.2290), 0),
    ((0.086, 0.0510, 1.3090), (0.124, 0.0980, 1.1520), 5),
    ((0.121, 0.0160, 1.3310), (0.150, 0.0640, 1.2440), 3),
    ((0.131, -0.0060, 1.3360), (0.278, -0.0030, 1.2700), 4),
    ((0.124, -0.0290, 1.3300), (0.151, -0.0660, 1.2400), 4),
    ((0.090, -0.0520, 1.3180), (0.112, -0.0740, 1.1120), 3),
    ((0.045, -0.0630, 1.3060), (0.056, -0.0820, 1.1980), 3),
    ((0.000, -0.0650, 1.3010), (0.000, -0.0780, 1.0830), 3),
)


def collar(cut, gb, ref, colour, edge_zone=TRIM, lift: float = 0.0, form=None, under: float = 0.0, tag=None, width: float = 0.0068,
           rim=None, part: int = sk.PART_CLOTH, nodes=COLLAR_NODES, over=(), lining=contextlib.nullcontext, mate=None,
           shares=(0.0, 0.09, 0.30, 0.52, 0.75, 1.0), level=None):
    """
    The star-point collar: seven points around the shoulders, open at the neck. `colour(s)` = place in the band of light,
    s = 0 at the neck, 1 at the edge. `lift` = room for a sleeve or a blouse below it. With `form` it also stays outside of a
    bodice that stands `under` metres off the dressmaker's form. `rim` = (colour, width) of a second, narrow edge inside the first.
    `shares` = its rows from the neck to the edge. `over` = cloth that it has to cover: pairs of a BVH tree and the distance to it.
    The inside is made in the context `lining()`, and `mate(point of the lining, point of the cloth)` may tie the two together.
    Cloth far from the body is moved away from the middle at the height 1.20, or at the height `level(point)`.
    Returns the points of the cloth, row by row from the neck.
    """
    tag = cut.TAG_FRILL if tag is None else tag
    body = cut.NearBVH(ref.bvh)
    columns = []                                                  # (inner point, outer point, petal position -1..1)
    nodes = [(Vector(a), Vector(b), n) for a, b, n in nodes]
    place = {0: 0.0, 1: 0.0, 2: 1.0, 3: 0.0, 4: 1.0, 5: 0.0, 6: 1.0, 7: 0.0}
    for k in range(1, len(nodes)):
        (a0, b0, _n), (a1, b1, count) = nodes[k - 1], nodes[k]
        before, after = nodes[max(0, k - 2)][0], nodes[min(len(nodes) - 1, k + 1)][0]
        for i in range(0 if k == 1 else 1, count + 1):
            t = i / count
            inner = 0.5 * ((2.0 * a0) + (a1 - before) * t + (2.0 * before - 5.0 * a0 + 4.0 * a1 - after) * t * t
                           + (3.0 * a0 - before - 3.0 * a1 + after) * t ** 3)
            # The edges between the points swing in a little
            bend = math.sin(math.pi * t) * (0.010 if k > 1 else -0.008)
            outer = b0.lerp(b1, t) + Vector((0.0, 0.0, bend))
            columns.append((inner, outer, lerp(place[k - 1], place[k], t) if k > 1 else lerp(0.9, 0.0, t)))
    right = columns
    left = [(Vector((-a.x, a.y, a.z)), Vector((-b.x, b.y, b.z)), x) for a, b, x in columns]
    ring = right + left[-2:0:-1]
    n = len(ring)

    def clear(p, room):
        if form is not None and p.z < 1.262 and abs(p.x) < 0.132:
            # Over the bust and the back the cloth keeps its height and moves straight out
            centre = form.axis(p.z)
            phi = math.atan2(-(p - centre).x, (p - centre).y)
            least = form.point(p.z, phi, max(room, under + 0.0110 * smoothstep(1.255, 1.225, p.z))) - centre
            return centre + least if (p - centre).length < least.length else p
        loc, nrm, _i, _d = body.find_nearest(p)
        if loc is not None and (p - loc).dot(nrm) < room:
            return loc + nrm * room
        return p

    def outward(p):
        loc, nrm, _i, _d = ref.bvh.find_nearest(p)
        return nrm if (p - loc).length < 0.03 else (p - Vector((0.0, 0.0, level(p) if level else 1.20))).normalized()

    rows = []
    for s in shares:
        row = []
        for a, b, _x in ring:
            p = a.lerp(b, s)
            # The cloth arches over the shoulder
            arch = math.sin(math.pi * min(1.0, s * 0.92)) * 0.16 * (b - a).length
            radial = Vector((p.x, p.y, 0.0))
            p = p + (radial.normalized() * 0.55 + Vector((0.0, 0.0, 0.83))) * arch
            row.append(clear(p, 0.0045 + lift * smoothstep(0.0, 0.25, s) + 0.0050 * s))
        rows.append(row)
    for tree, room in over:
        sk.keep_outside(rows, tree, room, outward)
    # The edge: a band of even width inside the outline
    edge = rows[-1]

    def band(wide):
        line = []
        for c in range(n):
            p, before, after = edge[c], edge[c - 1], edge[(c + 1) % n]
            up = rows[-2][c] - p
            t0, t1 = (p - before).normalized(), (after - p).normalized()
            nrm = (after - before).cross(up).normalized()
            m0, m1 = nrm.cross(t0), nrm.cross(t1)
            m = m0 + m1
            if m.dot(up) < 0.0:
                m, m0 = -m, -m0
            m.normalize()
            line.append(p + m * (wide / max(0.42, m.dot(m0 if m0.dot(up) > 0.0 else -m0))))
        return line
    lifted = [p + outward(p) * 0.0014 for p in edge]
    points = rows[:-1] + ([band(width + rim[1])] if rim else []) + [band(width), lifted]
    depth = list(shares[:-1]) + ([0.86] if rim else []) + [0.90, 1.0]
    last = len(points) - 1

    plain = (0, last - 1, last - 2 if rim else last - 1)

    def uv(r, c, cell):
        if cell[0] in plain:
            return sk.plain_uv(0.5 + 0.4 * math.cos(2.0 * math.pi * c / n), 0.2 + 0.1 * r)
        return shapes.collar_uv(ring[c % n][2], depth[r])

    def zone(r, c, cell):
        if rim and cell[0] == last - 2:
            return rim[0]
        return edge_zone if cell[0] in plain else colour(depth[r])

    made = sk.grid(gb, points, uv, zone, tag, part, closed=True, outward=outward, bulge=1.0)

    def below(r, c, deep):
        """A point of the inside, straight below the cloth. The body under it may slope in quite another direction."""
        v, a, b = made[r][c], made[r - 1][c].co, made[min(r + 1, last)][c].co
        nrm = (made[r][(c + 1) % n].co - made[r][c - 1].co).cross(b - a).normalized()
        low = sk.new_vert(gb, v.co - nrm * (deep if nrm.dot(outward(v.co)) > 0.0 else -deep), tag, part)
        if mate is not None:
            mate(low, v)
        return low
    with lining():
        under = [below(last, c, 0.0046) for c in range(n)]
        deep = [[below(len(shares) - k, c, d) for c in range(n)] for k, d in ((2, 0.0064), (3, 0.0060))]
    spot = lambda r, c, cell: sk.plain_uv(0.3 + 0.1 * ((c + cell[1]) % 2) + 0.01 * r, 0.2 + 0.5 * (r - cell[0]))
    sk.grid(gb, [made[last], under], spot, lambda r, c, cell: edge_zone, tag, part, closed=True, outward=lambda p: p - Vector((p.x * 0.5, p.y * 0.5, 1.5)))
    sk.grid(gb, [under] + deep, spot, lambda r, c, cell: light(0.25), tag, part, closed=True, outward=outward, inside=True, bulge=-1.0)
    return points


def puff_sleeves(cut, gb, ref, colour, frill, band=TRIM, n: int = 16):
    """Short puff sleeves with a band and a small frill. `colour(s)` and `frill(s)` = places in the band of light."""
    arm = cut.ArmForm(ref)
    rows = ((0.010, 0.040, 0.0060, 0.000, 0.0), (0.090, 0.046, 0.0085, 0.002, 0.0008), (0.155, 0.036, 0.0095, 0.007, 0.0018),
            (0.212, 0.026, 0.0100, 0.014, 0.0028), (0.266, 0.018, 0.0110, 0.018, 0.0034), (0.312, 0.012, 0.0100, 0.012, 0.0028),
            (0.336, 0.009, 0.0070, 0.000, 0.0), (0.339, 0.009, 0.0092, 0.000, 0.0), (0.358, 0.007, 0.0092, 0.000, 0.0),
            (0.361, 0.007, 0.0070, 0.000, 0.0), (0.386, 0.005, 0.0120, 0.000, 0.0030), (0.420, 0.002, 0.0200, 0.000, 0.0065))
    for side in (-1, 1):
        made = []
        for t, slant, off, puff, gather in rows:
            row = []
            for i in range(n):
                ang = 2.0 * math.pi * i / n
                at = t - slant * math.cos(ang)
                c, _tang, up, fwd = arm.frame(at, side)
                outer = 0.22 + 0.78 * (0.5 + 0.5 * math.cos(ang)) ** 0.8
                r = arm.skin_radius(at, side, ang) + off + puff * outer + gather * (1.0 if i % 2 else -1.0)
                row.append(c + (up * math.cos(ang) + fwd * math.sin(ang)) * r)
            made.append(row)
        last = len(rows) - 1

        def outward(p, side=side):
            c, _t, _u, _f = arm.frame(max(0.0, min(1.0, ref.arm_t(p, side))), side)
            return p - c

        def zone(r, c, cell):
            if 6 <= cell[0] <= 8:
                return band
            return frill((r - 9) / (last - 9)) if cell[0] > 8 else colour(r / 6.0)

        def uv(r, c, cell):
            if 6 <= cell[0] <= 8:
                return sk.plain_uv()
            if cell[0] > 8:
                return sk.plain_uv(0.5, 0.3 + 0.2 * (r - 9))
            return shapes.small_uv(shapes.DUST_V, c / n, 0.1 + 0.8 * r / 6.0)
        sk.grid(gb, made, uv, zone, cut.TAG_SLEEVE, closed=True, outward=outward)


def build_gown(cut, ref, form):
    gb = cut.kit.GarmentBuilder("dress_05a", ref, 0.0065)
    skirt = Skirt(cut, gb, form, waist_line)
    layers = skirt.sew({name: {} for name in ("petticoat", "short_back", "long_tier", "middle_tier", "upper_tier", "drapes")})
    bodice(cut, gb, form, waist_line)
    before = len(gb.bm.faces)
    puff_sleeves(cut, gb, ref, lambda s: light(0.20 * s), lambda s: light(0.12 + 0.22 * s))
    gb.bm.verts.index_update()
    gb.bm.faces.ensure_lookup_table()
    sleeves = BVHTree.FromPolygons([v.co.copy() for v in gb.bm.verts], [[v.index for v in f.verts] for f in gb.bm.faces[before:]])
    LINING.clear()
    collar(cut, gb, ref, lambda s: light(0.52 * smoothstep(0.30, 1.0, s)), lift=0.011, form=form, under=gb.base_offset, over=((sleeves, 0.0060),),
           mate=lambda low, v: LINING.append((low.co.copy(), v.co.copy())))
    skirt.bow()
    sk.star_crystal(gb, BROOCH, Vector((0.0, 1.0, 0.36)), 0.039, cut.TAG_TORSO, wide=0.74, waist=0.34, hue=1.20, pale=0.32)
    skirt.note(layers)
    return gb


def tuck_brooch(cut, obj, wtags):
    """`Tuck_Brooch`: the star of the gown disappears in her chest, where the clasp of the aurora cape takes its place."""
    inside = BROOCH - Vector((0.0, 0.07, 0.0))
    mine = [tag == cut.TAG_TORSO and (v.co - BROOCH).length < 0.06 for v, tag in zip(obj.data.vertices, wtags)]
    dress_coat_tucks.add_key(obj, "Tuck_Brooch", np.array([inside - v.co if star else (0.0, 0.0, 0.0) for v, star in zip(obj.data.vertices, mine)]))


def figures(cut) -> list:
    """The mixtures of sliders on which all pieces of this game are tried on."""
    kit = cut.kit
    return [dict.fromkeys(kit.FAT_BUST_MORPHS, 1.0), dict.fromkeys(kit.TALL_SLENDER_MORPHS, 1.0), dict(kit.ATHLETIC_CURVY_MORPHS),
            dict.fromkeys(kit.EXTREME_STACK_MORPHS, 1.0)] + starbloom_sliders.STRONGEST


def one_movement(cut, obj, ref, form, wtags, bow_at: float):
    """All layers of the skirt move together when her figure changes."""
    tags = np.array(wtags)
    behind = np.array([v.co.y < 0.0 for v in obj.data.vertices])
    names = cut.kit.BODY_HEIGHT_MORPHS
    starbloom_sliders.even_sliders(obj, ref, form, names, ~np.isin(tags, (cut.TAG_SLEEVE, cut.TAG_FRILL, cut.TAG_TORSO)), bow_at,
                                   (tags == cut.TAG_TORSO) & behind)
    hips = [{name: 1.0} for name in ("Body_Hip_Width", "Body_Glute_Volume", "Body_Thigh_Fullness", "Body_Fat_Mass", "Body_Muscle_Mass", "Body_Frame_Stocky")]
    starbloom_sliders.keep_order(obj, ref, names, starbloom_sliders.layer_of_pieces(obj, *BUILT), hips + figures(cut))


def settle_gown(cut, obj, ref, form, wtags):
    """The skirt moves together, and the collar stays outside of the sleeves and the bodice."""
    one_movement(cut, obj, ref, form, wtags, BOW_Z)
    tags, names = np.array(wtags), cut.kit.BODY_HEIGHT_MORPHS
    front = np.array([v.co.y > 0.0 for v in obj.data.vertices])
    collar_points = tags == cut.TAG_FRILL
    starbloom_sliders.lift_collar(obj, ref, names, collar_points, ~collar_points & (tags != cut.TAG_TORSO), (tags == cut.TAG_TORSO) & front, LINING,
                                  [{name: 1.0} for name in names] + figures(cut))


def dresses(cut) -> dict:
    """The entry for the list of dresses. `cut` = the module build_dresses."""
    return {
        "dress_05a_starbloom_aurora_gown": {
            "display_name": "Starbloom Aurora Gown",
            "build": lambda ref, form: build_gown(cut, ref, form),
            "tri_budget": TRI_BUDGET,
            "sort_order": 250,
            "fabric_class": 0,
            "pattern_id": 0,
            "hidden_body_zones": 2,
            "wind_flutter_strength": 0.75,
            "float_gravity_scale": 0.85,
            "cloth_from": (0.980, 0.840),                              # slowly, or the petals move through the drapes
            "open_share": OPEN_SHARE,
            "tuck_sleeves": True,
            "tuck_cape": "shoulders",
            "after_sliders": lambda obj, ref, form, wtags: settle_gown(cut, obj, ref, form, wtags),
            "more_keys": lambda obj, wtags, ref, form: (
                tuck_brooch(cut, obj, wtags), starbloom_sliders.add_saddle_key(obj, [tag != cut.TAG_TORSO for tag in wtags])),
            "default_palette": ["#2A2974", "#58D6CC", "#F1EBDD"],
        },
    }
