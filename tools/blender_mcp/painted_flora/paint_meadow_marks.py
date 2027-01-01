"""Paints what a meadow shows from afar: rows of grass blades, lines of small flowers, and the brush.

python3 tools/blender_mcp/painted_flora/paint_meadow_marks.py    (needs numpy and Pillow)

It writes to assets/tracks/flora/:
  meadow_marks.png  2 x 8 cells, the upper half rows of grass, the lower half lines of flowers:
                    R tone 0 dark .. 1 light, G petal, B 1 for the second colour of a line, A shape
  meadow_brush.png  the brush of the meadow, can be tiled: R broad sweeps, G thin wisps
  paint_grid.png    64 x 64 random values for paint_noise() in shaders/painted_noise.gdshaderinc
"""

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT_DIR = Path(__file__).resolve().parents[3] / "assets" / "tracks" / "flora"
CELL_W, CELL_H = 512, 128
FINE = 4  # painted at four times the size, then scaled down
rng = np.random.default_rng(5)


class Card:
    """One cell, measured in its pixels: x to the right, y up from the ground."""

    def __init__(self):
        size = (CELL_W * FINE, CELL_H * FINE)
        self.layers = [Image.new("L", size, 0) for _ in range(4)]  # tone, petal, second, shape
        self.pens = [ImageDraw.Draw(layer) for layer in self.layers]

    def paint(self, points, tone, petal=0.0, second=0.0):
        places = [(x * FINE, (CELL_H - y) * FINE) for x, y in points]
        for pen, value in zip(self.pens, (tone, petal, second, 1.0), strict=True):
            pen.polygon(places, fill=round(255 * min(1.0, max(0.0, value))))

    def blade(self, x, y, height, lean, width, tone):
        """A blade of grass that bends over to the side and gets lighter towards its tip."""
        u = np.linspace(0, 1, 8)
        way_x = x + lean * u**1.6
        way_y = y + height * (u - 0.10 * u**2 * min(1.0, abs(lean) / 30))
        half = width * 0.5 * (0.75 + 0.5 * u) * (1 - u**2.2) + 0.4
        for i in range(7):
            left = [(way_x[i] - half[i], way_y[i]), (way_x[i + 1] - half[i + 1], way_y[i + 1])]
            right = [(way_x[i + 1] + half[i + 1], way_y[i + 1]), (way_x[i] + half[i], way_y[i])]
            self.paint(left + right, tone + 0.26 * (u[i] - 0.4))

    def flower(self, x, y, size, second):
        """A small flower seen from the side: petals in the light, the lower rim in shade, a darker middle."""
        a = np.linspace(0, 2 * np.pi, 41)[:-1]
        turn = rng.uniform(0, 2 * np.pi)
        r = size * (0.84 + 0.16 * np.cos(5 * a + turn))
        squeeze = rng.uniform(0.62, 0.85)

        def ring(k, up):
            return list(
                zip(x + r * k * np.cos(a), y + up + r * k * squeeze * np.sin(a), strict=True)
            )

        self.paint(ring(1.0, 0), 0.42, 1.0, second)
        self.paint(ring(0.90, size * 0.14), 0.88, 1.0, second)
        self.paint(ring(0.30, size * 0.10), 0.30, 1.0, second)

    def finish(self):
        """Scales down and lets the colours run out over the edge, for clean mipmaps."""
        inside = np.asarray(self.layers[3], np.float32) / 255
        small = []
        for layer in self.layers[:3]:
            value = np.asarray(layer, np.float32) / 255 * inside
            total, weight = value + 1e-5 * 0.4, inside + 1e-5
            for radius in (8, 30, 90):
                rest = 1 - np.clip(weight, 0, 1)
                total, weight = (
                    total + soften(value, radius) * rest,
                    weight + soften(inside, radius) * rest,
                )
            small.append(shrink(np.clip(total / weight, 0, 1)))
        return np.stack([*small, shrink(inside)], -1)


def soften(z, radius):
    picture = Image.fromarray((np.clip(z, 0, 1) * 255).astype(np.uint8))
    return np.asarray(picture.filter(ImageFilter.GaussianBlur(radius)), np.float32) / 255


def shrink(z):
    picture = Image.fromarray((z * 255 + 0.5).astype(np.uint8))
    return np.asarray(picture.resize((CELL_W, CELL_H), Image.BOX), np.float32) / 255


def grass_row(card, height, count, first=0.0, last=1.0, tone=0.42):
    """Blades side by side like a fringe: uneven, lower towards both ends, all leaning a little with the wind."""
    swell = rng.uniform(0, 6.28, 3)
    for u in rng.permutation(np.linspace(0, 1, count) + rng.normal(0, 0.012, count)):
        u = float(np.clip(u, 0, 1))
        wave = 0.72 + 0.18 * np.sin(u * 7 + swell[0]) + 0.12 * np.sin(u * 17 + swell[1])
        ends = max(0.0, 1 - abs(2 * u - 1) ** 3) ** 0.7
        tall = height * wave * (0.30 + 0.70 * ends) * rng.uniform(0.70, 1.15)
        x = CELL_W * (0.05 + 0.86 * (first + (last - first) * u))
        lean = tall * (0.34 + rng.normal(0, 0.16))
        one = tone + rng.choice((-0.24, -0.08, 0.0, 0.0, 0.28)) + rng.normal(0, 0.05)
        card.blade(x, rng.uniform(0, 7), tall, lean, rng.uniform(7.0, 10.5), one)


def grass_card(kind):
    card = Card()
    height, count = (
        (112, 46),
        (92, 40),
        (120, 38),
        (80, 44),
        (104, 34),
        (70, 38),
        (96, 30),
        (118, 50),
    )[kind]
    if kind in (4, 6):  # two shorter rows with a gap
        gap = rng.uniform(0.40, 0.60)
        grass_row(card, height, count // 2, 0.0, gap - 0.06)
        grass_row(card, height * 0.8, count // 2, gap + 0.08, 1.0)
    else:
        grass_row(card, height, count)
    return card


def flower_card(count):
    card = Card()
    grass_row(card, 52, 26, tone=0.32)
    places = []
    middle = rng.uniform(0.35, 0.65, 2)
    for _ in range(6000):
        if len(places) == count:
            break
        x = CELL_W * float(np.clip(rng.normal(rng.choice(middle), 0.20), 0.05, 0.95))
        y = rng.uniform(26, 112) * (1 - 0.5 * abs(x / CELL_W - 0.5))
        size = rng.uniform(8.5, 12.5)
        if all(np.hypot(x - q[0], (y - q[1]) * 1.25) > (size + q[2]) * 0.95 for q in places):
            places.append((x, y, size))
    for x, y, size in sorted(places, key=lambda p: -p[1]):
        card.flower(x, y, size, 1.0 if rng.random() < 0.35 else 0.0)
    return card


def strokes(size, long, wide, bend=0.0):
    """Noise of strokes that run from left to right, long and wide in pixels; can be tiled; -1 to 1."""
    f = np.fft.fftfreq(size)
    fx, fy = np.meshgrid(f, f)
    keep = np.exp(-((fx * long) ** 2) - (fy * wide) ** 2) - np.exp(
        -((fx * long * 4) ** 2) - (fy * wide * 4) ** 2
    )
    z = np.fft.ifft2(np.fft.fft2(rng.normal(0, 1, (size, size))) * keep).real
    if bend:  # the strokes swing a little instead of running along a ruler
        y, x = np.mgrid[0:size, 0:size]
        turn = 2 * np.pi / size
        swing = bend * (
            np.sin(x * turn + 2.1 * np.sin(y * turn)) + 0.5 * np.sin(2 * x * turn + 1.0)
        )
        low = np.floor(swing).astype(int)
        part = swing - low
        z = z[(y + low) % size, x] * (1 - part) + z[(y + low + 1) % size, x] * part
    order = np.argsort(np.argsort(z.ravel())).reshape(size, size)
    return order / (size * size - 1) * 2 - 1  # every tone equally often


def paint_brush(size=1024, blades=34000):
    """R soft patches of light and shade, G the blades that carry the tone of the place where they stand upwards."""
    patches = strokes(size, 200, 62, 9) + 0.35 * strokes(size, 110, 24, 9)
    patches = np.argsort(np.argsort(patches.ravel())).reshape(size, size) / (size * size - 1)
    soft = 0.5 + (patches - 0.5) * 0.62
    k = 2  # drawn at twice the size, then made smaller
    img = Image.fromarray((soft * 255).astype(np.uint8), "L").resize(
        (size * k, size * k), Image.BICUBIC
    )
    d = ImageDraw.Draw(img)
    crowd = strokes(
        size, 120, 50, 9
    )  # blades stand close together in some places and leave others calm
    foot = rng.uniform(0, size, (blades, 2))
    foot = foot[np.argsort(foot[:, 1])]  # from the back to the front
    for x, y in foot:
        here = crowd[int(y), int(x)]
        if rng.random() > 0.55 + 0.55 * here:
            continue
        long = rng.uniform(13, 34) * (1.15 + 0.35 * here)
        wide = rng.uniform(1.5, 3.4)
        lean = np.radians(rng.normal(27, 9))
        bend = rng.normal(-0.20, 0.16)
        tone = patches[int(y), int(x)] + rng.normal(0.0, 0.13)
        ink = int(np.clip(0.5 + (tone - 0.5) * 0.95, 0, 1) * 255)
        s = np.linspace(0, 1, 6)
        turn = lean + bend * s
        px = x + long * s * np.cos(turn)
        py = y - long * s * np.sin(turn)
        half = 0.5 * wide * np.sqrt(np.clip(1 - s, 0, 1)) * (0.55 + 0.45 * np.minimum(1, s * 4))
        nx, ny = np.sin(lean), np.cos(lean)
        rim = [
            *zip(px + nx * half, py + ny * half),
            *zip((px - nx * half)[::-1], (py - ny * half)[::-1]),
        ]
        for ox in (0, -size) if px.max() > size - 4 else (0,):
            for oy in (0, size) if py.min() < 4 else (0,):
                d.polygon([((qx + ox) * k, (qy + oy) * k) for qx, qy in rim], fill=ink)
    painted = np.asarray(img.resize((size, size), Image.LANCZOS), float) / 255
    return np.stack(
        [patches, np.clip(0.5 + (painted - soft) * 1.0, 0, 1), np.zeros_like(patches)], -1
    )


def paint_grid():
    """Random values for the soft patches. They come from the shader formula that painted the approved meadow, so its
    light and dark patches stay where they are."""
    f = np.float32
    cell = ((np.arange(64) + 32) % 64 - 32).astype(f)
    x, y = np.meshgrid(cell * f(127.1), cell * f(311.7))
    x, y = x - np.floor(x), y - np.floor(y)
    d = x * (x + f(34.23)) + y * (y + f(34.23))
    value = (x + d) * (y + d)
    return value - np.floor(value)


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    cards = [grass_card(k) for k in range(8)] + [
        flower_card(n) for n in (9, 12, 15, 18, 11, 14, 21, 7)
    ]
    cells = [card.finish() for card in cards]
    rows = [np.concatenate(cells[i : i + 2], 1) for i in range(0, 16, 2)]
    picture = np.concatenate(rows, 0)
    Image.fromarray((picture * 255 + 0.5).astype(np.uint8), "RGBA").save(
        OUT_DIR / "meadow_marks.png"
    )
    brush = Image.fromarray((paint_brush() * 255 + 0.5).astype(np.uint8), "RGB")
    brush.save(OUT_DIR / "meadow_brush.png")
    grid = Image.fromarray((paint_grid() * 255 + 0.5).astype(np.uint8), "L")
    grid.save(OUT_DIR / "paint_grid.png")
    print("painted meadow_marks.png, meadow_brush.png and paint_grid.png")


if __name__ == "__main__":
    main()
