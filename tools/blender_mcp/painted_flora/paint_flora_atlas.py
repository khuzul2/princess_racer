"""Paints the leaves, blossoms and petals of the painted plants, their colours and the bark.

python3 tools/blender_mcp/painted_flora/paint_flora_atlas.py    (needs numpy and Pillow)

It writes to assets/tracks/flora/:
  flora_atlas.png    4 x 4 cells: R tone 0 dark .. 1 light, G petal, B flower heart, A shape
  flora_palette.png  one row per plant colour, from deep shade on the left to highlight
  flora_bark.png     tone of the bark, can be tiled
Nothing holds a colour in the atlas: the shader looks it up in the palette by tone and light.
"""

import multiprocessing
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

OUT_DIR = Path(__file__).resolve().parents[3] / "assets" / "tracks" / "flora"
CELL = 512
SIZE = CELL * 2  # painted at twice the size, then scaled down
PI = np.pi
TURN = 2 * np.pi
rng = np.random.default_rng(0)


def to_image(z):
    return Image.fromarray((np.clip(z, 0, 1) * 255).astype(np.uint8))


def shrink(z):
    small = to_image(z).resize((CELL, CELL), Image.BOX)
    return np.asarray(small).astype(np.float32) / 255


def blur(z, radius):
    top = max(1e-6, float(z.max()))
    picture = Image.fromarray((np.clip(z / top, 0, 1) * 255 + 0.5).astype(np.uint8))
    soft = np.asarray(picture.filter(ImageFilter.GaussianBlur(radius)))
    return soft.astype(np.float32) / 255 * top


class Cell:
    """One cell of the atlas; places run from 0 to 1, y points down."""

    def __init__(self):
        self.tone = np.full((SIZE, SIZE), 0.5, np.float32)
        self.petal, self.heart, self.shape = np.zeros((3, SIZE, SIZE), np.float32)

    def stamp(
        self, p, angle, length, width, outline, tone, petal=0.0, heart=0.0, squeeze=1.0,
        shadow=0.34, offset=0.05,
    ):  # fmt: skip
        """Paints a leaf that starts at p and points along angle, with a soft shadow below it.

        outline(u) is its half width from the foot (u 0) to the tip (u 1),
        tone(u, v) its painted tone with v from -1 to 1 across the leaf.
        """
        length, width = length * SIZE, width * SIZE
        px, py = p[0] * SIZE, p[1] * SIZE
        ca, sa = np.cos(angle), np.sin(angle)
        reach = int(np.hypot(length, width) * 1.12) + 6
        x0, x1 = max(0, int(px - reach)), min(SIZE, int(px + reach))
        y0, y1 = max(0, int(py - reach)), min(SIZE, int(py + reach))
        if x1 <= x0 or y1 <= y0:
            return
        y, x = np.mgrid[y0:y1, x0:x1].astype(np.float32)
        dx, dy = x - px, y - py
        area = (slice(y0, y1), slice(x0, x1))

        def along_across(dx, dy):
            return (dx * ca + dy * sa) / length, (-dx * sa + dy * ca) / (width * squeeze)

        if shadow > 0:
            far = offset * SIZE
            u, v = along_across(dx - far * 0.45, dy - far)
            d = outline(np.clip(u, 0, 1)) - np.abs(v) * 0.93
            self.tone[area] *= 1 - shadow * np.clip(d * 3.2, 0, 1) * (u > -0.02) * (u < 1.02)
        u, v = along_across(dx, dy)
        half = outline(np.clip(u, 0, 1))
        m = np.clip((half - np.abs(v)) * width * squeeze + 0.5, 0, 1) * (u >= 0) * (u <= 1)
        if m.max() <= 0:
            return
        t = np.clip(tone(np.clip(u, 0, 1), v / np.maximum(half, 1e-3)), 0, 1)
        for layer, value in ((self.tone, t), (self.petal, petal), (self.heart, heart)):
            layer[area] = layer[area] * (1 - m) + value * m
        self.shape[area] = np.maximum(self.shape[area], m)

    def finish(self):
        """Scales down and lets the colours run out over the edge, for clean mipmaps."""
        shape = shrink(self.shape)
        inside = shape > 0.02
        layers = []
        for z in (self.tone, self.petal, self.heart):
            painted = np.where(inside, shrink(z * self.shape) / np.maximum(shape, 0.02), 0)
            known = inside.astype(np.float32)
            wide = painted * known
            for radius in (2, 6, 18, 60):
                soft, weight = blur(wide * known, radius), blur(known, radius)
                new = (known < 0.5) & (weight > 0.012)
                wide = np.where(new, soft / np.maximum(weight, 0.004), wide)
                known = np.where(new, 1, known)
            layers.append(np.where(inside, painted, wide))
        return np.stack([*layers, shape], -1)


# --- outlines and tones -----------------------------------------------------


def arc(u, power, bend):
    return np.power(np.maximum(np.sin(PI * np.power(u, bend)), 0), power)


def broad(u):
    return np.power(np.sin(PI * np.power(u, 0.72)), 0.85) * (1 - 0.25 * u)


def oval(u):
    return arc(u, 0.75, 0.85)


def serrated(u):
    return oval(u) * (1 + 0.07 * np.sin(u * 46))


def long_leaf(u):
    return arc(u, 0.8, 0.62)


def blade(u):
    return (1 - u) ** 0.62 * (0.55 + 0.45 * np.minimum(1, u * 6))


def rounded(u, widest, power, bend=1.0):
    rise = np.power(np.sin(PI * 0.5 * np.power(np.clip(u / widest, 0, 1), bend)), power)
    end = np.sqrt(np.maximum(1 - ((u - widest) / (1 - widest)) ** 2, 0))
    return np.where(u < widest, rise, end)


def petal_outline(u):
    return rounded(u, 0.8, 0.9, 0.75)


def lobe(u):
    return rounded(u, 0.72, 0.8)


def disc_outline(u):
    return np.sqrt(np.maximum(1 - (2 * u - 1) ** 2, 0))


def leaf_tone(base, rib=0.10, half=0.10, tip=0.16):
    """One half of the leaf is lighter than the other, with a light middle rib."""
    side = np.sign(rng.uniform(-1, 1))

    def tone(u, v):
        t = base + tip * (u - 0.45) + half * np.tanh(v * 5) * side
        t = t + rib * np.exp(-((v * 9) ** 2)) * (u < 0.93)
        t = t - 0.10 * np.clip(np.abs(v) - 0.8, 0, 1) * 4 * (side * v < 0)
        return t + 0.035 * np.sin(u * 24 + np.abs(v) * 7)

    return tone


def spread(count, radius, apart):
    """Random places in an uneven disc around the middle of the cell."""
    places = []
    for _ in range(count * 400):
        if len(places) >= count:
            break
        a = rng.uniform(0, TURN)
        r = radius * np.sqrt(rng.uniform(0, 1))
        r = r * (1 + 0.10 * np.sin(3 * a + 1) + 0.07 * np.sin(5 * a))
        p = (0.5 + r * np.cos(a), 0.5 + r * np.sin(a))
        if all((p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 > apart**2 for q in places):
            places.append(p)
    return places


# --- leaves -----------------------------------------------------------------


def leaf_cluster(count, radius, length, width, outline, apart, loose=0.8, tones=(0.34, 0.66)):
    c = Cell()
    for layer in range(3):
        places = spread(count, radius * (1 - 0.10 * layer), apart)
        rng.shuffle(places)
        base = tones[0] + (tones[1] - tones[0]) * layer / 2
        for p in places:
            out = np.arctan2(p[1] - 0.5, p[0] - 0.5)
            r = np.hypot(p[0] - 0.5, p[1] - 0.5) / radius
            angle = out + rng.normal(0, loose * (1.25 - 0.7 * r))
            k = rng.uniform(0.78, 1.18)
            back = length * k * 0.45
            foot = (p[0] - np.cos(angle) * back, p[1] - np.sin(angle) * back)
            tone = leaf_tone(base + rng.normal(0, 0.075))
            squeeze = rng.uniform(0.62, 1.0)
            c.stamp(foot, angle, length * k, width * k, outline, tone, squeeze=squeeze)
    return c


def maple():
    c = Cell()
    fingers = ((1.75, 0.45), (1.05, 0.72), (0.5, 0.92))
    for layer in range(3):
        places = spread(24, 0.37 * (1 - 0.1 * layer), 0.075)
        rng.shuffle(places)
        for p in places:
            out = np.arctan2(p[1] - 0.5, p[0] - 0.5) + rng.normal(0, 0.7)
            k = rng.uniform(0.8, 1.15)
            base = 0.36 + 0.15 * layer + rng.normal(0, 0.06)
            turns = [(side * a, n) for a, n in fingers for side in (-1, 1)] + [(0, 1.0)]
            for turn, n in turns:
                tone = leaf_tone(base, half=0.05)
                size = (0.105 * k * n, 0.021 * k)
                c.stamp(p, out + turn, *size, broad, tone, shadow=0.18, offset=0.012)
    return c


def fir():
    c = Cell()
    for i in range(-4, 5):
        a = PI / 2 + i * 0.17
        length = 0.80 * (1 - 0.055 * abs(i))
        foot = (0.5 + i * 0.012, 0.06)

        def on_twig(u, a=a, length=length, foot=foot):
            return (foot[0] + np.cos(a) * length * u, foot[1] + np.sin(a) * length * u)

        for side in (-1, 1):
            for u in np.linspace(0.08, 1, 34):
                turn = a + side * rng.uniform(0.45, 0.85)
                size = 0.088 * (1.15 - u * 0.55) * rng.uniform(0.8, 1.15)
                base = 0.34 + 0.22 * u + rng.normal(0, 0.05)
                c.stamp(
                    on_twig(u), turn, size, 0.0085, long_leaf,
                    lambda u, v, base=base: base + 0.18 * u, shadow=0.16, offset=0.008,
                )  # fmt: skip
        tip = on_twig(0.98)
        c.stamp(tip, a, 0.05, 0.010, long_leaf, lambda u, v: 0.62 + 0.2 * u, shadow=0)
    return c


def willow():
    c = Cell()
    for layer in range(3):
        for x in np.linspace(0.07, 0.93, 13) + rng.normal(0, 0.018, 13):
            length = rng.uniform(0.62, 0.95)
            phase = rng.uniform(0, 6)
            for u in np.linspace(0, 1, 30):
                p = (x + 0.022 * np.sin(phase + u * 4), 0.02 + u * length)
                side = rng.choice((-1, 1))
                angle = PI / 2 + side * rng.uniform(0.18, 0.62)
                size = 0.085 * rng.uniform(0.75, 1.15)
                tone = leaf_tone(
                    0.34 + 0.13 * layer + 0.14 * u + rng.normal(0, 0.05), half=0.05
                )
                c.stamp(p, angle, size, 0.0125, long_leaf, tone, shadow=0.16, offset=0.008)
    return c


def grass():
    c = Cell()
    for layer in range(3):
        for _ in range(26):
            x = 0.5 + rng.normal(0, 0.17)
            lean = ((x - 0.5) * 1.3 + rng.normal(0, 0.16)) * 0.62
            foot = (min(0.86, max(0.14, x)), 0.99)
            length = rng.uniform(0.45, 0.92) * (1 - 0.12 * layer)
            width = 0.022 * rng.uniform(0.8, 1.3)
            base = 0.26 + 0.10 * layer + rng.normal(0, 0.05)
            c.stamp(
                foot, -PI / 2 + lean, length, width, blade,
                lambda u, v, base=base: base + 0.42 * u + 0.07 * np.tanh(v * 4),
                shadow=0.14, offset=0.008,
            )  # fmt: skip
    return c


def frond_and_plain():
    """Left half: a fern frond with its foot at the bottom. Right half: plain leaf green."""

    def leaflet(u):
        return arc(u, 0.75, 0.55) * (1 + 0.13 * np.sin(u * 44))

    c = Cell()
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / SIZE
    for u in np.linspace(0.07, 0.985, 23):
        p = (0.25 + 0.012 * np.sin(u * 3), 0.985 - u * 0.955)
        wide = max(0.022, 0.232 * min(1, (u * 2.6 + 0.30)) ** 0.8 * (1 - u) ** 0.60)
        for side in (-1, 1):
            base = 0.30 + 0.26 * u + rng.normal(0, 0.03)
            c.stamp(
                p, -PI / 2 + side * (1.22 - 0.38 * u), wide, 0.0165 * (1.1 - 0.35 * u), leaflet,
                lambda u, v, base=base: base + 0.24 * u + 0.06 * np.tanh(v * 4),
                shadow=0.10, offset=0.006,
            )  # fmt: skip
    c.stamp((0.25, 0.995), -PI / 2, 0.93, 0.0060, blade, lambda u, v: 0.60, shadow=0)
    waves = np.zeros((SIZE, SIZE), np.float32)
    for _ in range(9):
        across = x * TURN * rng.integers(3, 16) * 2 + rng.uniform(0, 6)
        bend = 0.9 * np.sin(y * TURN * rng.integers(1, 3))
        waves += np.sin(across + bend) * rng.uniform(0.3, 1)
    waves /= np.abs(waves).max()
    right = SIZE // 2 + SIZE // 64
    c.tone[:, right:] = (0.40 + 0.34 * (1 - y) + 0.10 * waves)[:, right:]
    c.shape[:, right:] = 1
    return c


# --- flowers ----------------------------------------------------------------


def flower(
    c, p, r, count, outline, width, base, tilt=1.0, heart=0.16, inner=-0.22, lobes=False,
    shadow=0.30, yellow=1.0,
):  # fmt: skip
    """A flower seen at an angle: tilt squeezes it along a random axis."""
    axis = rng.uniform(0, PI)
    a0 = rng.uniform(0, 6.28)
    ax, ay = np.cos(axis), np.sin(axis)
    for i in rng.permutation(count):
        a = a0 + i * TURN / count + rng.normal(0, 0.05)
        vx, vy = np.cos(a), np.sin(a)
        d = vx * ax + vy * ay
        vx, vy = vx - ax * d * (1 - tilt), vy - ay * d * (1 - tilt)
        angle = np.arctan2(vy, vx)
        squeeze = max(0.35, tilt + (1 - tilt) * abs(d))
        one = base + rng.normal(0, 0.05)
        shape = dict(petal=1.0, squeeze=squeeze, offset=0.012)
        length = r * np.hypot(vx, vy)
        if lobes:

            def half_petal(u, v, one=one):
                t = one + inner * (1 - u) ** 1.5 + 0.15 * (u - 0.5)
                return t - 0.08 * (np.abs(v) > 0.86)

            for turn in (-0.17, 0.17):
                shade = shadow if turn < 0 else 0
                at = angle + turn * squeeze
                c.stamp(
                    p, at, length, r * width * 0.62, outline, half_petal, shadow=shade, **shape
                )
            continue

        def whole_petal(u, v, one=one):
            t = one + inner * (1 - u) ** 1.6 + 0.13 * (u - 0.5)
            return t + 0.05 * np.sin(v * 9) * (u > 0.2) - 0.10 * (np.abs(v) > 0.82)

        c.stamp(p, angle, length, r * width, outline, whole_petal, shadow=shadow, **shape)
    for _ in range(9 if heart > 0 else 0):
        a = rng.uniform(0, 6.28)
        q = r * heart * rng.uniform(0.2, 1.1)
        at = (p[0] + np.cos(a) * q - 0.004, p[1] + np.sin(a) * q * tilt)
        c.stamp(at, 0, 0.011, 0.0055, oval, lambda u, v: 0.62 + 0.2 * u, 1.0, yellow, shadow=0)


def blossoms(count, radius, r, apart, loose_petals):
    """A spray of cherry blossoms: full in the middle, single blossoms at the edge."""
    c = Cell()
    arms = [(rng.uniform(0, 6.28), rng.uniform(0.80, 1.0)) for _ in range(6)]
    arms = [(i * TURN / 6 + rng.normal(0, 0.28), arm[1]) for i, arm in enumerate(arms)]
    for p in spread(loose_petals // 2, radius * 1.08, 0.06):
        a = rng.uniform(0, 6.28)
        c.stamp(p, a, 0.036, 0.017, oval, lambda u, v: 0.60 + 0.2 * u, 1.0, shadow=0)

    def fits(p):
        d = np.hypot(p[0] - 0.5, p[1] - 0.5) / radius
        a = np.arctan2(p[1] - 0.5, p[0] - 0.5)
        near = min(abs((a - b + PI) % TURN - PI) / 0.42 / (0.55 + 0.45 * k) for b, k in arms)
        return d < 0.50 + 0.55 * max(0, 1 - near) and (d < 0.70 or rng.random() < 0.72)

    for layer in range(3):
        places = spread(int(count * 1.5), radius * 1.08 * (1 - 0.07 * layer), apart)
        places = [p for p in places if fits(p)]
        rng.shuffle(places)
        for p in places:
            size = r * rng.uniform(0.80, 1.18)
            base = 0.41 + 0.155 * layer + rng.normal(0, 0.055)
            tilt = rng.uniform(0.55, 1.0)
            yellow = 0.8 if rng.random() < 0.6 else 0
            flower(
                c, p, size, 5, lobe, 0.50, base, tilt, inner=-0.30, lobes=True, yellow=yellow
            )
    return c


def florets():
    c = Cell()
    for layer in range(3):
        places = spread(46, 0.40 * (1 - 0.1 * layer), 0.052)
        rng.shuffle(places)
        for p in places:
            size = 0.066 * rng.uniform(0.85, 1.12)
            base = 0.42 + 0.16 * layer + rng.normal(0, 0.055)
            tilt = rng.uniform(0.6, 1.0)
            flower(
                c, p, size, 4, petal_outline, 0.60, base, tilt, 0.10, inner=-0.16, yellow=0.5
            )
    return c


def rose_from_above():
    c = Cell()
    rings = ((6, 0.44, 0.56, 0.60), (6, 0.36, 0.62, 0.60), (5, 0.275, 0.56, 0.66))
    rings += ((5, 0.20, 0.48, 0.72), (4, 0.13, 0.38, 0.8))
    for ring, (count, r, base, width) in enumerate(rings):
        for i in rng.permutation(count):
            a = i * TURN / count + ring * 0.55 + rng.normal(0, 0.08)
            one = base + rng.normal(0, 0.04)

            def tone(u, v, one=one):
                return one + 0.34 * np.power(u, 3) - 0.20 * (1 - u) + 0.03 * np.sin(v * 8)

            foot = (0.5 - np.cos(a) * 0.03, 0.5 - np.sin(a) * 0.03)
            size = (r + 0.03, r * width)
            c.stamp(foot, a, *size, petal_outline, tone, 1.0, shadow=0.42, offset=0.018)
    for i in range(3):
        at = (0.5 + rng.normal(0, 0.01), 0.5 + rng.normal(0, 0.01))
        c.stamp(
            at, i * 2.1, 0.055, 0.04, petal_outline, lambda u, v: 0.22 + 0.3 * u, 1.0,
            shadow=0.4, offset=0.008,
        )  # fmt: skip
    return c


def rose_petals():
    """Two petals side by side, foot at the bottom: a wide outer and a narrow inner one."""
    c = Cell()
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / SIZE
    u = 1 - y
    long = np.clip(u, 0, 1)
    for middle, width, k in ((0.25, 0.235, 3), (0.75, 0.215, 8)):
        v = (x - middle) / width
        wave = 0.018 * np.sin(v * 5 + k) + 0.010 * np.sin(v * 11 + 2 * k)
        side = 0.30 + 0.70 * np.sin(PI * 0.5 * np.clip(u / 0.60, 0, 1)) ** 0.9
        top = 0.375 + wave - 0.030 * np.exp(-((v * 3.2) ** 2))
        end = np.sqrt(np.maximum(1 - ((u - 0.60) / top) ** 2, 0))
        d = (np.where(u < 0.60, side, end) - np.abs(v)) * width * SIZE
        m = np.clip(d + 0.5, 0, 1) * (np.abs(x - middle) < 0.249) * (u > 0.004)
        edge = np.clip(d / (0.055 * SIZE), 0, 1)
        t = 0.26 + 0.50 * long**1.15 + 0.05 * np.sin(v * 7 + 1.3 * np.sin(u * 3 + k)) * u
        t = t + 0.035 * np.sin(v * 17 + k) * u - 0.10 * np.exp(-((v * 4) ** 2)) * (1 - u)
        t = t + 0.17 * (1 - edge) ** 1.5 * np.clip((u - 0.35) / 0.4, 0, 1)
        fold = np.exp(-(((edge - 0.62) / 0.16) ** 2))
        t = t - 0.10 * fold * np.clip((u - 0.45) / 0.3, 0, 1)
        c.tone = np.where(m > 0, t, c.tone)
        c.shape = np.maximum(c.shape, m)
    c.petal[:] = 1
    return c


def flower_heart(c, left, r, base, fall, grain):
    def tone(u, v):
        t = base - fall * ((2 * u - 1) ** 2 + v * v * 0.5)
        return t + grain[0] * np.sin(u * grain[1]) * np.sin(v * grain[2])

    c.stamp((left, 0.5), 0, 2 * r, r, disc_outline, tone, 1.0, 1.0, shadow=0.3, offset=0.012)


def daisy():
    c = Cell()
    for layer, r in enumerate((0.45, 0.41)):
        for i in range(13):
            a = (i + layer * 0.5) * TURN / 13 + rng.normal(0, 0.05)
            length = r * rng.uniform(0.93, 1.04)
            base = 0.60 + 0.14 * layer + rng.normal(0, 0.04)

            def tone(u, v, base=base):
                return base + 0.16 * (u - 0.5) + 0.06 * np.sin(v * 7)

            size = (length, 0.072)
            c.stamp((0.5, 0.5), a, *size, petal_outline, tone, 1.0, shadow=0.22, offset=0.012)
    flower_heart(c, 0.375, 0.125, 0.62, 0.35, (0.06, 70, 30))
    return c


def cosmos():
    c = Cell()
    flower(
        c, (0.5, 0.5), 0.475, 8, petal_outline, 0.335, 0.62, heart=0, inner=-0.42, lobes=True,
        shadow=0.22,
    )  # fmt: skip
    flower_heart(c, 0.42, 0.08, 0.6, 0.3, (0.08, 60, 24))
    return c


CELLS = (
    lambda: leaf_cluster(46, 0.38, 0.165, 0.052, broad, 0.052),
    lambda: leaf_cluster(40, 0.37, 0.185, 0.066, oval, 0.058, 0.9),
    lambda: leaf_cluster(95, 0.39, 0.098, 0.034, broad, 0.034, 1.0),
    lambda: leaf_cluster(58, 0.38, 0.135, 0.050, serrated, 0.045, 0.95, (0.30, 0.62)),
    lambda: blossoms(64, 0.385, 0.056, 0.046, 20),
    lambda: blossoms(52, 0.385, 0.063, 0.052, 13),
    maple,
    fir,
    willow,
    florets,
    rose_from_above,
    daisy,
    grass,
    rose_petals,
    cosmos,
    frond_and_plain,
)


def paint_cell(i):
    global rng
    rng = np.random.default_rng(100 + i)
    return CELLS[i]().finish()


# --- colours: five picture colours per row, from deep shade to highlight -----

# fmt: off
PALETTE = dict(
    leaf_spring=((26, 66, 54), (50, 106, 62), (98, 150, 66), (154, 190, 80), (204, 218, 118)),
    leaf_deep=((20, 52, 54), (36, 86, 64), (70, 124, 66), (120, 164, 78), (176, 198, 108)),
    leaf_birch=((48, 82, 48), (92, 128, 54), (150, 176, 68), (204, 210, 96), (236, 232, 150)),
    leaf_willow=((38, 78, 60), (76, 120, 70), (132, 166, 84), (184, 204, 116), (222, 228, 160)),
    needle=((18, 46, 56), (32, 76, 74), (56, 108, 82), (96, 144, 96), (148, 180, 120)),
    maple=((92, 22, 40), (150, 40, 42), (208, 76, 44), (240, 134, 62), (252, 192, 104)),
    blossom_pink=((104, 48, 96), (168, 88, 142), (224, 132, 172), (246, 178, 204), (254, 218, 231)),
    blossom_white=((92, 88, 124), (150, 148, 182), (206, 198, 212), (244, 234, 232), (255, 250, 242)),
    rose_red=((84, 14, 44), (146, 26, 58), (204, 52, 76), (236, 104, 110), (252, 176, 164)),
    rose_pink=((116, 34, 76), (182, 70, 110), (230, 116, 146), (250, 170, 184), (255, 218, 216)),
    rose_apricot=((134, 58, 52), (200, 98, 72), (240, 150, 100), (252, 196, 146), (255, 230, 196)),
    rose_white=((128, 104, 122), (182, 162, 166), (226, 208, 198), (248, 236, 220), (255, 250, 240)),
    lavender=((56, 40, 104), (96, 72, 156), (142, 112, 200), (184, 156, 226), (222, 204, 244)),
    sky_blue=((40, 58, 124), (70, 98, 174), (112, 146, 216), (162, 190, 238), (212, 226, 250)),
    yellow=((150, 92, 24), (206, 140, 26), (244, 194, 44), (254, 224, 98), (255, 244, 176)),
    daisy=((116, 120, 148), (172, 178, 200), (224, 226, 232), (248, 247, 242), (255, 254, 248)),
    bark=((46, 34, 40), (82, 60, 58), (132, 96, 78), (182, 140, 110), (220, 186, 150)),
    bark_birch=((70, 66, 78), (128, 122, 128), (188, 182, 176), (228, 222, 210), (250, 246, 236)),
    grass=((34, 78, 46), (72, 116, 56), (128, 164, 70), (178, 198, 96), (214, 220, 130)),
    heart=((120, 60, 20), (182, 108, 24), (232, 168, 40), (252, 210, 84), (255, 238, 150)),
)
# fmt: on


def paint_palette():
    table = np.zeros((32, 256, 3), np.uint8)
    for row, colors in enumerate(PALETTE.values()):
        c = np.array(colors, float)
        x = np.linspace(0, 4, 256)
        k = np.minimum(x.astype(int), 3)
        f = (x - k)[:, None]
        f = f * f * (3 - 2 * f) * 0.5 + f * 0.5
        table[row] = (c[k] * (1 - f) + c[k + 1] * f).round()
    return Image.fromarray(table)


def paint_bark(size=512):
    """Long brush strokes that run along the trunk."""
    r = np.random.default_rng(5)
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / size
    tone = np.full((size, size), 0.5, np.float32)

    def wrap(v):
        return (v + 0.5) % 1 - 0.5

    for _ in range(520):
        cx, cy = r.uniform(0, 1, 2)
        long, wide = r.uniform(0.10, 0.34), r.uniform(0.010, 0.034)
        base, bend, phase = r.normal(0.5, 0.17), r.uniform(0.012, 0.03), r.uniform(0, 6)
        dy = wrap(y - cy)
        dx = wrap(x - cx - bend * np.sin(dy * 9 + phase))
        m = np.clip((1 - (dy / long) ** 2) * 1.6, 0, 1)
        m = m * np.clip(1.6 - np.abs(dx) / wide * 1.6, 0, 1)
        tone = tone * (1 - m) + (base + 0.10 * (dx / wide) * np.sign(base - 0.5)) * m
    for _ in range(60):
        cx, cy = r.uniform(0, 1, 2)
        long, wide = r.uniform(0.08, 0.22), r.uniform(0.004, 0.009)
        dy = wrap(y - cy)
        dx = wrap(x - cx - 0.02 * np.sin(dy * 11 + cx * 9))
        m = np.clip((1 - (dy / long) ** 2) * 1.5, 0, 1)
        tone *= 1 - 0.45 * m * np.clip(1.5 - np.abs(dx) / wide * 1.5, 0, 1)
    return to_image(tone).convert("RGB")


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    with multiprocessing.Pool() as pool:
        cells = pool.map(paint_cell, range(len(CELLS)), chunksize=1)
    rows = [np.concatenate(cells[i : i + 4], 1) for i in range(0, 16, 4)]
    atlas = (np.concatenate(rows).clip(0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(atlas).save(OUT_DIR / "flora_atlas.png", optimize=True)
    paint_palette().save(OUT_DIR / "flora_palette.png")
    paint_bark().save(OUT_DIR / "flora_bark.png")


if __name__ == "__main__":
    main()
