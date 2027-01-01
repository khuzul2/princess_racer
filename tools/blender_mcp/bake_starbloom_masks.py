#!/usr/bin/env python3
"""
Draws the mask texture of the Starbloom set: star embroidery, scrolls, star dust, lace, and in the green and alpha channels the
curtains of light that shaders/anime_aurora_band.gdshaderinc reads. Neutral masks only, no colours. Runs with any Python that has numpy, and always gives the same file:
  python tools/blender_mcp/bake_starbloom_masks.py
"""
import math
import os
import struct
import sys
import zlib

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import starbloom_shapes as shapes  # noqa: E402

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(REPO_ROOT, "assets/characters/garments/textures/tex_starbloom_masks_rgba.png")
OUT_LIMBS = os.path.join(REPO_ROOT, "assets/characters/garments/textures/tex_starbloom_limbs_rgba.png")
SIZE = 2048


class Field:
    """A part of the texture with its own measures: x = metres across (0 at the left edge), y = metres from the lower edge."""

    def __init__(self, image, strip, v, width: float, height: float, mirror_x: bool = True):
        high, wide = image.shape[:2]
        edge = shapes.EDGE if strip != (0.0, 1.0) else 0.0
        self.x0, self.x1 = int(round(strip[0] * wide)), int(round(strip[1] * wide))
        self.y0, self.y1 = int(round(v[0] * high)), int(round(v[1] * high))
        inner = (strip[1] - strip[0] - 2.0 * edge) * wide
        xs = (np.arange(self.x0, self.x1) + 0.5 - (strip[0] + edge) * wide) / inner * width
        ys = (np.arange(self.y0, self.y1) + 0.5 - self.y0) / (self.y1 - self.y0) * height
        # At the left edge the picture is mirrored, so that no neighbour shines through in the middle of a petal
        self.x, self.y = np.meshgrid(np.abs(xs) if mirror_x else xs, ys)
        self.px = max(width / inner, height / (self.y1 - self.y0))
        self.fine = min(width / inner, height / (self.y1 - self.y0))
        self.image = image

    def window(self, x0, x1, y0, y1):
        """Rows and columns that touch a box. The mirrored columns at the left edge are always in it."""
        cols = np.where((self.x[0] >= x0 - 2 * self.px) & (self.x[0] <= x1 + 2 * self.px))[0]
        rows = np.where((self.y[:, 0] >= y0 - 2 * self.px) & (self.y[:, 0] <= y1 + 2 * self.px))[0]
        if len(cols) == 0 or len(rows) == 0:
            return None
        return slice(rows[0], rows[-1] + 1), slice(cols[0], cols[-1] + 1)

    def put(self, channel: int, win, cover):
        rows, cols = win
        part = self.image[self.y0 + rows.start:self.y0 + rows.stop, self.x0 + cols.start:self.x0 + cols.stop, channel]
        np.maximum(part, np.clip(cover, 0.0, 1.0), out=part)

    def stroke(self, points, widths, channel: int = 0, gain: float = 1.0):
        """A line through the points. `widths` = full width at the start, the middle and the end, or one number."""
        pts = [np.array(p, dtype=float) for p in points]
        length = [0.0]
        for a, b in zip(pts[:-1], pts[1:]):
            length.append(length[-1] + float(np.linalg.norm(b - a)))
        total = max(length[-1], 1e-9)

        def half(s: float) -> float:
            if isinstance(widths, (int, float)):
                return widths * 0.5
            w0, w1, w2 = widths
            return 0.5 * (w0 + (w1 - w0) * s * 2.0 if s < 0.5 else w1 + (w2 - w1) * (s - 0.5) * 2.0)

        for i, (a, b) in enumerate(zip(pts[:-1], pts[1:])):
            h0, h1 = half(length[i] / total), half(length[i + 1] / total)
            pad = max(h0, h1) + 2.0 * self.px
            win = self.window(min(a[0], b[0]) - pad, max(a[0], b[0]) + pad, min(a[1], b[1]) - pad, max(a[1], b[1]) + pad)
            if win is None:
                continue
            x, y = self.x[win], self.y[win]
            d = b - a
            t = np.clip(((x - a[0]) * d[0] + (y - a[1]) * d[1]) / max(float(d @ d), 1e-12), 0.0, 1.0)
            dist = np.hypot(x - a[0] - t * d[0], y - a[1] - t * d[1])
            self.put(channel, win, gain * (0.5 + (h0 + (h1 - h0) * t - dist) / self.px))

    def star(self, x: float, y: float, tall: float, wide: float, power: float = 0.58, turn: float = 0.0, channel: int = 0,
             gain: float = 1.0, facet: float = 1.0):
        """A star with four rays and hollow sides. `facet` below 1 dims every second facet, as on a cut stone."""
        r = max(tall, wide)
        win = self.window(x - r, x + r, y - r, y + r)
        if win is None:
            return
        dx, dy = self.x[win] - x, self.y[win] - y
        c, s = math.cos(turn), math.sin(turn)
        u, v = np.abs(c * dx + s * dy), np.abs(c * dy - s * dx)
        value = (np.maximum(u, 1e-7) / wide) ** power + (np.maximum(v, 1e-7) / tall) ** power
        # Distance to the outline along the ray from the centre
        reach = np.hypot(u, v) * (np.maximum(value, 1e-6) ** (-1.0 / power) - 1.0)
        cover = np.clip(0.5 + reach * 0.55 / self.px, 0.0, 1.0)
        if facet < 1.0:
            tall_ray = np.clip(0.5 + (v / tall - u / wide) * 0.5 * min(tall, wide) / self.px, 0.0, 1.0)
            above = np.clip(0.5 + (c * dy - s * dx) / self.px, 0.0, 1.0)
            cover = cover * (facet + (1.0 - facet) * (tall_ray * above + (1.0 - tall_ray) * (1.0 - above)))
        self.put(channel, win, gain * cover)

    def ring(self, x: float, y: float, r: float, width: float, a0: float = 0.0, a1: float = 2.0 * math.pi):
        self.stroke([(x + r * math.cos(a0 + (a1 - a0) * i / 48), y + r * math.sin(a0 + (a1 - a0) * i / 48)) for i in range(49)], width)

    def dot(self, x: float, y: float, r: float, channel: int = 0, gain: float = 1.0):
        win = self.window(x - r, x + r, y - r, y + r)
        if win is not None:
            self.put(channel, win, gain * (0.5 + (r - np.hypot(self.x[win] - x, self.y[win] - y)) / self.px))


def spline(controls, n: int = 14):
    """A smooth line through the control points."""
    pts = [controls[0]] + list(controls) + [controls[-1]]
    out = []
    for k in range(len(controls) - 1):
        p0, p1, p2, p3 = (np.array(p, dtype=float) for p in pts[k:k + 4])
        for i in range(n):
            t = i / n
            out.append(0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
                              + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t ** 3))
    out.append(np.array(controls[-1], dtype=float))
    return out


def curl(start, heading: float, size: float, turn: float, n: int = 40):
    """A line that rolls up. `heading` = direction at the start, `turn` = angle in all (positive = to the left)."""
    p = np.array(start, dtype=float)
    out = [p.copy()]
    step = size * 2.6 / n
    for i in range(n):
        t = (i + 0.5) / n
        heading += turn * (0.35 + 1.30 * t) / n
        p = p + step * (1.0 - 0.62 * t) * np.array([math.cos(heading), math.sin(heading)])
        out.append(p.copy())
    return out


def leaf(field, start, heading: float, size: float, width: float):
    field.stroke(curl(start, heading, size * 0.5, 0.7 if math.cos(heading) >= 0.0 else -0.7, 8), (0.0004, width, 0.0003))


def dust(field, rng, count: int, box, density, blocked=None, big: float = 0.0075):
    """Star dust: small stars with four rays and dots. `density(x, y)` = 0..1."""
    placed = []
    for _ in range(count * 60):
        if len(placed) >= count:
            break
        x, y = rng.uniform(box[0], box[1]), rng.uniform(box[2], box[3])
        if rng.random() > density(x, y) or (blocked is not None and blocked(x, y)):
            continue
        size = big * (0.32 + 0.68 * rng.random() ** 2.6)
        if any(math.hypot(x - q[0], y - q[1]) < 1.1 * (size + q[2]) + 0.004 for q in placed):
            continue
        placed.append((x, y, size))
        if size > 0.36 * big:
            field.star(x, y, size, size * 0.62, 0.52)
        else:
            field.dot(x, y, 0.0009)


def streaks(field, rng, count: int, rise, strength: float, lean: float = 0.03):
    """Curtains of light: upright rays, some broad and some fine, that fade towards the waist at different heights."""
    width, height = float(field.x.max()), float(field.y.max())
    light = np.zeros_like(field.x)
    for k in range(count):
        fine = k % 3 == 2
        x0, w = rng.uniform(-0.05, 1.05) * width, width * (rng.uniform(0.012, 0.026) if fine else rng.uniform(0.045, 0.12))
        tilt, sway = rng.uniform(-lean, lean), rng.uniform(1.5, 3.5)
        middle = x0 + tilt * field.y + 0.030 * width * np.sin(sway * field.y / height * math.pi + 40.0 * x0)
        reach = rng.uniform(0.45, 1.0)
        fade = np.clip(1.15 - field.y / (reach * height), 0.0, 1.0) ** 0.7
        light += rng.uniform(0.35, 1.0) * (1.0 if k % 4 else -1.3) * fade * np.exp(-((field.x - middle) / w) ** 2)
    light = np.tanh(light * 0.9) * strength * rise(field.y)
    field.image[field.y0:field.y1, field.x0:field.x1, 1] = np.clip(0.5 + light, 0.02, 1.0)


def hem_line(field, above: float, a0: float, a1: float, width):
    """A line that runs along the hem of a petal. Its distance is measured at a right angle to the hem."""
    pts = []
    for i in range(61):
        a = a0 + (a1 - a0) * i / 60
        slope = (shapes.petal_hem(a + 1e-4) - shapes.petal_hem(max(0.0, a - 1e-4))) / (1e-4 + min(a, 1e-4))
        n = math.hypot(1.0, slope)
        pts.append((a - above * slope / n, shapes.petal_hem(a) + above / n))
    pts = [p for p in pts if p[0] > 0.0]
    field.stroke(pts, width)


def over_hem(a: float, h: float):
    """A point `h` metres above the hem of a petal."""
    return a, shapes.petal_hem(a) + h


def colours_of_light(field, rng, low: float, high: float, top: float, side: float, noise: float = 0.20, count: int = 9):
    """The turn of the colour in the alpha channel: one colour at the hem, another one above, and rays that differ."""
    width = float(field.x.max())
    turn = low + (high - low) * np.clip(field.y / top, 0.0, 1.0) ** 0.8 + side * np.clip((field.x - 0.35 * width) / (0.6 * width), 0.0, 1.0) ** 1.5
    for _ in range(count):
        x0, w = rng.uniform(0.0, width), width * rng.uniform(0.05, 0.14)
        sway = x0 + 0.05 * width * np.sin(field.y / max(top, 1e-6) * 3.0 + 31.0 * x0)
        turn += rng.uniform(-noise, 1.1 * noise) * np.exp(-((field.x - sway) / w) ** 2)
    field.image[field.y0:field.y1, field.x0:field.x1, 3] = 0.1 + 0.9 * np.clip(turn, 0.0, 1.0)


def petal_star(image, rng):
    """Half a petal: a large star in the point, held by a fleur, and scrolls that run up along the hem."""
    f = Field(image, shapes.PETAL_STAR, (0.0, 1.0), shapes.PETAL_HALF, shapes.PETAL_LENGTH)
    streaks(f, rng, 20, lambda y: np.clip(1.25 - y / 0.36, 0.0, 1.0) ** 0.8, 0.48)
    colours_of_light(f, rng, 0.00, 0.50, 0.20, 0.22)
    hem_line(f, 0.0135, 0.016, 0.140, 0.0017)
    f.star(0.0, 0.071, 0.046, 0.026, 0.47, facet=0.58)
    f.star(0.0, 0.071, 0.019, 0.019, 0.42, math.pi / 4.0)
    f.ring(0.0, 0.071, 0.0215, 0.0012, -1.25, 1.25)
    # The fleur: two arms around the star, a small pair above it and a stem
    f.stroke(spline([(0.003, 0.0350), (0.016, 0.0325), (0.031, 0.0400), (0.0395, 0.0560)]) + curl((0.0395, 0.0560), 1.45, 0.0150, 4.9),
             (0.0012, 0.0040, 0.0013))
    f.stroke(spline([(0.003, 0.096), (0.009, 0.1050), (0.019, 0.1075)]) + curl((0.019, 0.1075), 0.05, 0.0120, 4.6), (0.0009, 0.0030, 0.0010))
    f.stroke([(0.0, 0.118), (0.0, 0.137)], (0.0008, 0.0038, 0.0005))
    f.dot(0.0, 0.1455, 0.0018)
    # Scrolls along the hem
    f.stroke(spline([(0.031, 0.0400), (0.050, 0.0440), (0.072, 0.0530), (0.088, 0.0690)]) + curl((0.088, 0.0690), 1.10, 0.0165, 5.0),
             (0.0010, 0.0035, 0.0011))
    f.stroke(spline([(0.074, 0.0550), (0.094, 0.0660), (0.112, 0.0850), (0.1235, 0.1080), (0.1280, 0.1300)]), (0.0008, 0.0028, 0.0007))
    for x, y, h, s in ((0.022, 0.0345, 2.10, 0.012), (0.0585, 0.0460, 1.75, 0.015), (0.100, 0.0710, 0.05, 0.013), (0.1165, 0.0925, 2.15, 0.014),
                       (0.1255, 0.1150, 0.75, 0.012)):
        leaf(f, (x, y), h, s, 0.0038)
    for x, y, r in ((0.0590, 0.0770, 0.0019), (0.1040, 0.0960, 0.0017), (0.0300, 0.1230, 0.0015)):
        f.dot(x, y, r)
    dust(f, rng, 46, (0.006, 0.146, 0.12, 0.385), lambda x, y: 0.10 + 0.90 * max(0.0, 1.0 - (y - 0.12) / 0.26),
         lambda x, y: y < shapes.petal_hem(x) + 0.060 or (x < 0.042 and y < 0.155))


def petal_scroll(image, rng):
    """Half a petal of the lower tiers: long scrolls along the hem and a free star above them."""
    f = Field(image, shapes.PETAL_SCROLL, (0.0, 1.0), shapes.PETAL_HALF, shapes.PETAL_LENGTH)
    streaks(f, rng, 20, lambda y: np.clip(1.35 - y / 0.38, 0.0, 1.0) ** 0.8, 0.48)
    colours_of_light(f, rng, 0.03, 0.56, 0.22, 0.16)
    hem_line(f, 0.0150, 0.016, 0.140, 0.0019)
    f.star(0.0, 0.060, 0.036, 0.021, 0.47, facet=0.58)
    f.stroke(spline([(0.003, 0.0860), (0.012, 0.0700), (0.028, 0.0560), (0.046, 0.0540), (0.060, 0.0640)]) + curl((0.060, 0.0640), 1.05, 0.0240, 5.2),
             (0.0012, 0.0044, 0.0014))
    f.stroke(spline([(0.034, 0.0545), (0.060, 0.0500), (0.084, 0.0620), (0.100, 0.0830)]) + curl((0.100, 0.0830), 1.20, 0.0225, 5.2),
             (0.0010, 0.0041, 0.0013))
    f.stroke(spline([(0.084, 0.0620), (0.104, 0.0760), (0.120, 0.0980), (0.1290, 0.1260)]), (0.0008, 0.0030, 0.0008))
    for x, y, h, s in ((0.020, 0.0620, 2.60, 0.014), (0.050, 0.0505, -0.10, 0.014), (0.0720, 0.0545, 1.90, 0.016), (0.1000, 0.0725, 0.25, 0.014),
                       (0.1170, 0.0930, 2.20, 0.015), (0.1265, 0.1160, 0.90, 0.013)):
        leaf(f, (x, y), h, s, 0.0042)
    f.star(0.092, 0.158, 0.031, 0.0190, 0.46, facet=0.58)
    f.star(0.092, 0.158, 0.012, 0.012, 0.42, math.pi / 4.0)
    f.star(0.0, 0.140, 0.022, 0.013, 0.50)
    for x, y, r in ((0.0760, 0.1010, 0.0020), (0.0, 0.1120, 0.0019), (0.1160, 0.1260, 0.0017)):
        f.dot(x, y, r)
    dust(f, rng, 44, (0.006, 0.146, 0.11, 0.385), lambda x, y: 0.14 + 0.86 * max(0.0, 1.0 - (y - 0.11) / 0.28),
         lambda x, y: y < shapes.petal_hem(x) + 0.075 or math.hypot(x - 0.092, (y - 0.158) * 0.7) < 0.028 or (x < 0.020 and y < 0.168))


def ribbon(image, rng):
    """Streaks along the cloth with soft cross lights, for everything that shimmers."""
    f = Field(image, shapes.RIBBON, (0.0, 1.0), 0.08, 0.64, mirror_x=False)
    streaks(f, rng, 16, lambda y: np.ones_like(y), 0.42, 0.006)
    colours_of_light(f, rng, 0.03, 0.09, 0.64, 0.0, 0.06, 12)
    part = image[f.y0:f.y1, f.x0:f.x1, 1]
    wave = 0.10 * np.sin(f.y * 2.0 * math.pi / 0.16 + 26.0 * f.x) + 0.07 * np.sin(f.y * 2.0 * math.pi / 0.0914 - 44.0 * f.x + 1.0)
    np.clip(part + wave, 0.04, 1.0, out=part)
    dust(f, rng, 46, (0.004, 0.076, 0.010, 0.630), lambda x, y: 0.55, None, 0.0078)


def bodice(image, rng):
    """Half the front of a bodice: the fleur above the pointed waist, the one under the neckline and the piped seam."""
    f = Field(image, shapes.BODICE, (0.0, 1.0), shapes.BODICE_HALF, shapes.BODICE_HEIGHT)
    streaks(f, rng, 14, lambda y: np.clip(1.0 - y / 0.30, 0.0, 1.0) * 0.8, 0.34)
    colours_of_light(f, rng, 0.10, 0.62, 0.20, 0.20)
    # Above the point of the waist
    f.stroke([(0.0, 0.030), (0.0, 0.060)], (0.0008, 0.0046, 0.0006))
    f.stroke(spline([(0.0015, 0.034), (0.010, 0.046), (0.022, 0.0545), (0.032, 0.0680)]) + curl((0.032, 0.068), 1.35, 0.016, 5.0),
             (0.0010, 0.0032, 0.0010))
    f.stroke(spline([(0.0015, 0.058), (0.0065, 0.069), (0.0135, 0.0770)]) + curl((0.0135, 0.077), 0.85, 0.012, 4.8), (0.0008, 0.0026, 0.0009))
    leaf(f, (0.018, 0.0520), 0.10, 0.013, 0.0032)
    leaf(f, (0.026, 0.0590), 2.10, 0.012, 0.0030)
    f.star(0.0, 0.094, 0.0150, 0.0085, 0.58)
    f.dot(0.0, 0.1155, 0.0016)
    f.dot(0.0, 0.1230, 0.0011)
    # Under the neckline
    f.stroke(spline([(0.0, 0.208), (0.006, 0.214), (0.0125, 0.2235), (0.0135, 0.2350)]) + curl((0.0135, 0.235), 1.75, 0.012, -4.6),
             (0.0010, 0.0032, 0.0010))
    f.stroke(spline([(0.002, 0.224), (0.0075, 0.2310), (0.0240, 0.2390)]) + curl((0.024, 0.239), 0.55, 0.011, 4.8), (0.0008, 0.0026, 0.0009))
    f.stroke([(0.0, 0.186), (0.0, 0.207)], (0.0005, 0.0036, 0.0006))
    f.star(0.0, 0.2370, 0.0130, 0.0075, 0.58)
    f.dot(0.0, 0.1790, 0.0014)
    dust(f, rng, 30, (0.004, 0.120, 0.02, 0.19), lambda x, y: 0.5 * max(0.0, 1.0 - y / 0.17),
         lambda x, y: x < 0.046 and y < 0.13, 0.0052)


def collar(image, rng):
    """Half a collar petal and half a cuff petal: small stars joined like a constellation."""
    for v, half, depth, scale in (((0.01, 0.49), shapes.COLLAR_HALF, shapes.COLLAR_DEPTH, 1.0), ((0.51, 0.99), 0.046, 0.070, 0.60)):
        f = Field(image, shapes.COLLAR, v, half, depth)
        streaks(f, rng, 9, lambda y: np.clip(0.35 + 0.8 * y / depth, 0.0, 1.0), 0.30)
        colours_of_light(f, rng, 0.62, 0.20, depth, 0.10)
        # Here y runs from the neckline to the tip. The petal narrows to its tip at y = depth.
        stars = [(0.0, 0.60, 0.0150, 0.0085), (0.23, 0.43, 0.0078, 0.0052), (0.47, 0.50, 0.0092, 0.0058), (0.70, 0.33, 0.0082, 0.0054),
                 (0.0, 0.30, 0.0070, 0.0046), (0.40, 0.20, 0.0058, 0.0040)]
        for i, j in ((0, 1), (1, 2), (2, 3), (1, 4), (1, 5), (3, 5)):
            (x0, y0, *_r), (x1, y1, *_q) = stars[i], stars[j]
            f.stroke([(x0 * half, y0 * depth), (x1 * half, y1 * depth)], 0.0014 * (scale ** 0.5), 0, 0.90)
        for x, y, tall, wide in stars:
            f.star(x * half, y * depth, tall * scale, wide * scale, 0.56)
        for x, y in ((0.60, 0.62), (0.13, 0.72), (0.80, 0.16), (0.16, 0.14), (0.58, 0.06)):
            f.dot(x * half, y * depth, 0.0010 * (scale ** 0.5))


def small_parts(image, rng):
    """Four rows for small parts: smooth cloth, lace, star dust and a band of scrolls."""
    f = Field(image, shapes.SMALL, shapes.DUST_V, 0.10, 0.15, mirror_x=False)
    dust(f, rng, 30, (0.004, 0.096, 0.006, 0.144), lambda x, y: 0.7, None, 0.0070)
    f = Field(image, shapes.SMALL, shapes.LACE_V, 0.12, 0.030, mirror_x=False)
    # The lace: a net, round blossoms and a rim of arches. The dark holes are in the streak channel.
    y0, y1, x0, x1 = f.y0, f.y1, f.x0, f.x1
    period = 0.012
    px = np.mod(f.x, period) / period - 0.5
    net = np.minimum(np.abs(np.mod((f.x + f.y * 1.4) / 0.0030, 1.0) - 0.5), np.abs(np.mod((f.x - f.y * 1.4) / 0.0030, 1.0) - 0.5))
    net = np.clip((0.19 - net) / 0.10, 0.0, 1.0)
    r = np.hypot(px * period, f.y - 0.0155)
    angle = np.arctan2(f.y - 0.0155, px * period)
    blossom = np.clip((0.0030 + 0.0011 * np.cos(5.0 * angle) - r) / 0.0004, 0.0, 1.0) * np.clip((r - 0.0008) / 0.0003, 0.0, 1.0)
    arch = np.abs(f.y - (0.0215 + 0.0052 * np.cos(px * math.pi)))
    solid = np.maximum(np.maximum(net * 0.75, blossom), np.clip((0.0017 - arch) / 0.0004, 0.0, 1.0))
    solid = np.maximum(solid, np.clip((0.0040 - f.y) / 0.0006, 0.0, 1.0))
    image[y0:y1, x0:x1, 2] = solid
    image[y0:y1, x0:x1, 1] = 0.30 + 0.45 * solid
    f = Field(image, shapes.SMALL, shapes.BAND_V, 0.16, 0.020, mirror_x=False)
    for y in (0.0016, 0.0184):
        f.stroke([(-0.01, y), (0.17, y)], 0.0014)
    for k in range(-1, 5):
        x = 0.04 * k
        f.stroke(spline([(x, 0.0055), (x + 0.010, 0.0060), (x + 0.020, 0.0100)]) + curl((x + 0.020, 0.0100), 0.75, 0.0068, 5.0), (0.0006, 0.0019, 0.0007))
        f.stroke(spline([(x + 0.020, 0.0145), (x + 0.030, 0.0140), (x + 0.040, 0.0100)]) + curl((x + 0.040, 0.0100), -0.75, 0.0068, -5.0), (0.0006, 0.0019, 0.0007))


def limbs(image, rng):
    """
    For stockings and shoes, seamless around the limb. Rows from below, as shares of the height:
    SHOE_V the upper of a shoe, unrolled from the toe (u = 0) over the heel (0.5) back to the toe; then the stocking from the
    toes up to the thigh; LIMB_PLAIN_V smooth cloth; LIMB_LACE_V the lace top of the stocking.
    """
    width, height = shapes.LIMB_WIDTH, shapes.LIMB_HEIGHT
    f = Field(image, (0.0, 1.0), (0.0, 1.0), width, height, mirror_x=False)
    row, turn = f.y / height, f.x / width
    around = lambda x0: np.mod(turn - x0 + 0.5, 1.0) - 0.5                        # in turns
    bump = lambda x0, r0, w, h, lean=0.0: np.exp(-((around(x0) - lean * (row - r0)) / w) ** 2 - ((row - r0) / h) ** 2)

    # The stocking: violet at the thigh, a curtain of green light on the calf, violet toes
    light = np.zeros_like(row)
    hue = np.interp(row, (0.18, 0.22, 0.28, 0.33, 0.39, 0.46, 0.53, 0.60, 0.67, 0.74), (0.84, 0.80, 0.56, 0.30, 0.10, 0.02, 0.08, 0.44, 0.74, 0.80))
    for k in range(26):
        thin = k % 3 == 2
        r0, w, h = rng.uniform(0.36, 0.62), rng.uniform(0.010, 0.016) if thin else rng.uniform(0.030, 0.060), rng.uniform(0.07, 0.15)
        ray = bump(rng.random(), r0, w, h, rng.uniform(-0.16, 0.16))
        light += ray * rng.uniform(0.5, 1.1) * (1.0 if k % 4 else -0.7)
        hue += ray * rng.uniform(-0.12, 0.12)

    # The shoe: a gleam over the toes, and clouds of stars behind it
    low, high = shapes.SHOE_V
    shoe = (row < high + 0.012)
    r = (row - low) / (high - low)
    gleam = np.zeros_like(row)
    for x0, r0, w, h, size in ((0.0, 0.46, 0.055, 0.20, 1.7), (0.945, 0.40, 0.050, 0.16, 0.7), (0.17, 0.66, 0.060, 0.13, 0.9), (0.83, 0.66, 0.060, 0.13, 0.8),
                               (0.33, 0.52, 0.045, 0.22, 0.8), (0.67, 0.52, 0.045, 0.22, 0.8), (0.50, 0.62, 0.030, 0.30, 0.8)):
        gleam += size * np.exp(-(around(x0) / w) ** 2 - ((r - r0) / h) ** 2)
    tint = 0.46 - 0.46 * np.exp(-(around(0.0) / 0.10) ** 2)
    for k in range(38):
        x0, r0, w, h = rng.uniform(0.10, 0.90), rng.uniform(0.0, 1.0), rng.uniform(0.018, 0.050), rng.uniform(0.12, 0.30)
        cloud = np.exp(-(around(x0) / w) ** 2 - ((r - r0) / h) ** 2)
        gleam += cloud * rng.uniform(-0.6, 0.9)
        tint += cloud * rng.uniform(-0.25, 0.50)
    light, hue = np.where(shoe, gleam, light), np.where(shoe, tint, hue)
    image[:, :, 1] = np.clip(0.5 + 0.42 * np.tanh(light), 0.05, 1.0)
    image[:, :, 3] = 0.1 + 0.9 * np.clip(hue, 0.0, 1.0)
    seam = lambda x, y: x < 0.006 or x > width - 0.010                            # no cut star at the seam
    dust(f, rng, 54, (0.0, width, 0.012, 0.090), lambda x, y: 0.9, seam, 0.0052)
    dust(f, rng, 34, (0.0, width, 0.240, 0.520), lambda x, y: 0.7, seam, 0.0060)
    dust(f, rng, 62, (0.0, width, 0.520, 0.900), lambda x, y: 0.25 + 0.75 * abs(y - 0.70) / 0.20, seam, 0.0085)

    low, high = shapes.LIMB_PLAIN_V
    plain = (row > low - 0.012) & (row < high + 0.006)
    image[plain] = (0.0, 0.5, 0.0, 0.1)

    # Lace, 90 mm high: a border, a net with two rows of blossoms on leaves, and a rim of arches
    low, high = shapes.LIMB_LACE_V
    y0, y1 = int((low - 0.008) * image.shape[0]), image.shape[0]
    y = (row[y0:y1] - low) / (high - low) * 0.090
    x = turn[y0:y1] * 0.480                                                       # metres around a thigh
    period = 0.480 / shapes.LACE_ARCHES
    cell = lambda shift: (np.mod(x / period + shift, 1.0) - 0.5) * period
    ring = lambda value, half, soft=0.0003: np.clip((half - np.abs(value)) / soft + 0.5, 0.0, 1.0)
    net = np.maximum(ring(np.mod((x + y * 1.15) / 0.0040, 1.0) - 0.5, 0.11, 0.10), ring(np.mod((x - y * 1.15) / 0.0040, 1.0) - 0.5, 0.11, 0.10))
    solid = net * 0.62
    for shift, middle, size in ((0.0, 0.026, 1.0), (0.5, 0.050, 1.0), (0.0, 0.0715, 0.72)):
        px = cell(shift)
        far, angle = np.hypot(px, y - middle), np.arctan2(y - middle, px)
        petals = size * (0.0052 + 0.0022 * np.cos(5.0 * angle - math.pi / 2.0))
        clear = np.clip((petals + 0.0016 - far) / 0.0004, 0.0, 1.0)               # a gap in the net around each blossom
        solid = solid * (1.0 - clear)
        solid = np.maximum(solid, np.clip((petals - far) / 0.0004, 0.0, 1.0) * np.clip((far - 0.0011 * size) / 0.0003, 0.0, 1.0))
        for side in (-1.0, 1.0):                                                  # two leaves beside it
            u = (px * side - 0.0088 * size) * 0.80 + (y - middle + 0.0035) * 0.60
            w = (y - middle + 0.0035) * 0.80 - (px * side - 0.0088 * size) * 0.60
            solid = np.maximum(solid, np.clip((1.0 - (u / (0.0042 * size)) ** 2 - (w / (0.0017 * size)) ** 2) * 3.0, 0.0, 1.0) * 0.95)
    for at, half in ((0.0015, 0.0014), (0.0075, 0.0006), (0.0125, 0.0006)):
        solid = np.maximum(solid, ring(y - at, half))
    solid = np.maximum(solid, np.clip((0.0017 - np.hypot(np.mod(x / 0.006, 1.0) * 0.006 - 0.003, y - 0.0100)) / 0.0003, 0.0, 1.0))
    rim = shapes.lace_rim(cell(0.0) / period)
    solid = np.where(y > rim - 0.0052, np.maximum(ring(y - rim + 0.0045, 0.0007), np.maximum(ring(y - rim + 0.0012, 0.0013), 0.30)), solid)
    image[y0:y1, :, 0] = solid                                                    # threads in the trim colour on a pale lining
    image[y0:y1, :, 1] = 0.5
    image[y0:y1, :, 2] = solid
    image[y0:y1, :, 3] = 0.1


def write_png(path: str, rgba):
    """8-bit RGBA file without any other library. The first row of the array is UV.y = 0, the lowest row of the picture."""
    data = (np.clip(rgba[::-1], 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)
    h, w = data.shape[:2]
    raw = np.zeros((h, w * 4 + 1), dtype=np.uint8)
    raw[:, 1:] = data.reshape(h, -1)

    def chunk(kind: bytes, body: bytes) -> bytes:
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))

    with open(path, "wb") as fh:
        fh.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                 + chunk(b"IDAT", zlib.compress(raw.tobytes(), 9)) + chunk(b"IEND", b""))


def flip(field_fn):
    """Petals, bodice and ribbons are drawn upwards from their free end, but UV.y runs down to it."""
    def run(image, strip, rng):
        part = np.zeros_like(image)
        part[:, :, 1] = 0.5
        part[:, :, 3] = 0.1
        field_fn(part, rng)
        x0, x1 = int(round(strip[0] * SIZE)), int(round(strip[1] * SIZE))
        image[:, x0:x1] = part[::-1, x0:x1]
    return run


def main():
    """Without an argument both textures, with --limbs only the one for stockings and shoes."""
    if "--limbs" not in sys.argv:
        image = np.zeros((SIZE, SIZE, 4), dtype=np.float32)
        image[:, :, 1] = 0.5
        image[:, :, 3] = 0.1
        flip(petal_star)(image, shapes.PETAL_STAR, np.random.default_rng(11))
        flip(petal_scroll)(image, shapes.PETAL_SCROLL, np.random.default_rng(12))
        flip(ribbon)(image, shapes.RIBBON, np.random.default_rng(13))
        flip(bodice)(image, shapes.BODICE, np.random.default_rng(14))
        collar(image, np.random.default_rng(15))
        small_parts(image, np.random.default_rng(16))
        write_png(OUT, image)
        print("[Starbloom] wrote", OUT)
    image = np.zeros((SIZE, SIZE // 2, 4), dtype=np.float32)
    limbs(image, np.random.default_rng(17))
    write_png(OUT_LIMBS, image)
    print("[Starbloom] wrote", OUT_LIMBS)


if __name__ == "__main__":
    main()
