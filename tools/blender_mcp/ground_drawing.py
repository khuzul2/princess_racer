"""A drawn part of an approved sheet as a large clean picture: cut out along its outline, leader lines closed, the paper around
it filled with what lies at its edge, enlarged, and its strands drawn again as long clean strokes. A script that paints a mount
can read the artist's own lines and colours from it instead of inventing some. Used by `ground_lion_hair_paint.py` and `ground_lion_drawn.py`.
"""
import bpy
import numpy as np

from ground_hair import curve

ZOOM = 6  # dots of the picture for each pixel of the sheet
LUM = np.array((0.299, 0.587, 0.114), np.float32)


def colours(path):
    """The sheet's colours from 0 to 255, first row at the top."""
    img = bpy.data.images.load(path, check_existing=False)
    img.colorspace_settings.name = "Non-Color"
    w, h = img.size
    dots = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(dots)
    bpy.data.images.remove(img)
    return 255.0 * dots.reshape(h, w, 4)[::-1, :, :3]


def blur(a, s):
    """Gaussian blur; where it is wide, three running means do the same much faster."""
    for axis in (0, 1):
        a = np.moveaxis(a, axis, 0)
        if s < 3.0:
            r = int(3 * s + 1)
            k = np.exp(-0.5 * (np.arange(-r, r + 1) / s) ** 2)
            b = np.pad(a, ((r, r), (0, 0)), mode="edge")
            a = sum(w * b[i : i + len(a)] for i, w in enumerate(k / k.sum()))
        else:
            n = 2 * int(round(0.5 * (np.sqrt(4.0 * s * s + 1.0) - 1.0))) + 1
            for _ in range(3):
                c = np.cumsum(np.pad(a, ((n // 2 + 1, n // 2), (0, 0)), mode="edge"), axis=0, dtype=np.float64)
                a = ((c[n:] - c[:-n]) / n).astype(np.float32)
        a = np.moveaxis(a, 0, axis)
    return a


def inside(points, x, y):
    """Which places lie within a closed line."""
    out = np.zeros(x.shape, bool)
    for (x0, y0), (x1, y1) in zip(points, points[1:] + points[:1]):
        if y0 != y1:
            out ^= ((y0 > y) != (y1 > y)) & (x < (x1 - x0) * (y - y0) / (y1 - y0) + x0)
    return out


def enlarge(a, n):
    """Cubic interpolation to `n` times the size."""
    for axis in (0, 1):
        a = np.moveaxis(a, axis, 0)
        at = (np.arange(len(a) * n) + 0.5) / n - 0.5
        i = np.floor(at).astype(int)
        f = (at - i)[:, None]
        p = [a[np.clip(i + k, 0, len(a) - 1)] for k in (-1, 0, 1, 2)]
        a = 0.5 * (2 * p[1] + (p[2] - p[0]) * f + (2 * p[0] - 5 * p[1] + 4 * p[2] - p[3]) * f**2 + (3 * p[1] - p[0] - 3 * p[2] + p[3]) * f**3)
        a = np.moveaxis(a, 0, axis)
    return a.astype(np.float32)


def along(u, sure, cs, sn, length, step=0.6):
    """Every dot becomes the mean along the hair through it, as far as the drawing is `sure` there."""
    h, w = u.shape
    y0, x0 = np.mgrid[0:h, 0:w].astype(np.float32)
    out, much = u * sure, sure.copy()
    for way in (-1.0, 1.0):
        y, x, dx, dy = y0, x0, way * cs, way * sn
        for n in range(1, int(2.4 * length / step) + 1):
            x, y = np.clip(x + step * ZOOM * dx, 0, w - 1), np.clip(y + step * ZOOM * dy, 0, h - 1)
            i, j = (y + 0.5).astype(np.int32), (x + 0.5).astype(np.int32)
            share = float(np.exp(-0.5 * (n * step / length) ** 2)) * sure[i, j]
            out, much = out + share * u[i, j], much + share
            turn = np.where(cs[i, j] * dx + sn[i, j] * dy < 0, -1.0, 1.0).astype(np.float32)  # the way on, whichever way the angle is written
            dx, dy = cs[i, j] * turn, sn[i, j] * turn
    return np.where(much > 0.5, out / np.maximum(much, 0.5), u)


def strokes(u, sure, *, length=3.0, steps=10, fine=0.45, wide=2.6, pace=0.4):
    """Draws the strands again. First the mean along the hair: specks go and lines run on. Then a shock filter, which moves
    every dot toward the light or dark stroke that it belongs to: soft lines get clean edges. The direction of the hair is that
    of the surroundings, `wide` pixels of the sheet around."""
    gy, gx = np.gradient(blur(u, 0.6 * ZOOM))
    a, b, c = (blur(q * sure, wide * ZOOM) for q in (gx * gx, gx * gy, gy * gy))
    turn = 0.5 * np.arctan2(2 * b, a - c)  # across the hair
    cs, sn = np.cos(turn), np.sin(turn)
    u = along(u, sure, -sn, cs, length)
    for _ in range(steps):
        gy, gx = np.gradient(blur(u, fine * ZOOM))
        gyy, gyx = np.gradient(gy)
        gxy, gxx = np.gradient(gx)
        way = -np.tanh((cs * cs * gxx + 2 * cs * sn * gxy + sn * sn * gyy) * ZOOM * ZOOM / 3.0)
        p = np.pad(u, 1, mode="edge")
        near = [q - u for q in (p[1:-1, :-2], p[1:-1, 2:], p[:-2, 1:-1], p[2:, 1:-1])]
        up = np.hypot(np.maximum(0, np.maximum(near[0], near[1])), np.maximum(0, np.maximum(near[2], near[3])))
        down = np.hypot(np.minimum(0, np.minimum(near[0], near[1])), np.minimum(0, np.minimum(near[2], near[3])))
        u = u + pace * np.where(way > 0, way * up, way * down)
    return u


class View:
    """One view of the sheet. `outline` runs around the part that is wanted, `holes` are left out of it, `leaders` are lines
    drawn over it (from, to, half width), `dots` the ends of such lines (centre, radius), `added` the strands that they hide
    (half width, how much lighter or darker, points). All in pixels of the sheet. What is narrower than `broad` counts as a
    stroke, the rest as light and shade; `hand` says how the strokes are drawn, `rich` how much stronger than drawn its light
    colours are wanted."""

    def __init__(self, sheet, outline, holes=(), leaders=(), dots=(), added=(), *, margin=14, rim=2, broad=7.0, hue=3.5, paper=222.0, rich=1.0, hand={}):
        xs, ys = zip(*outline)
        self.x0, self.y0 = int(min(xs)) - margin, int(min(ys)) - margin
        part = sheet[self.y0 : int(max(ys)) + margin, self.x0 : int(max(xs)) + margin]
        light = part @ LUM
        y, x = np.mgrid[0 : part.shape[0], 0 : part.shape[1]] + 0.5
        x, y = x + self.x0, y + self.y0
        over, ends = np.zeros(light.shape, bool), np.zeros(light.shape, bool)
        for (ax, ay), (bx, by), half in leaders:
            t = np.clip(((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / max((bx - ax) ** 2 + (by - ay) ** 2, 1e-9), 0.0, 1.0)
            over |= np.hypot(x - ax - t * (bx - ax), y - ay - t * (by - ay)) <= half
        for (ax, ay), r in dots:
            ends |= np.hypot(x - ax, y - ay) <= r
        good = inside(list(outline), x, y) & ((blur((light > paper).astype(np.float32), 0.8) < 0.1) | over | ends)
        self.within = blur(good.astype(np.float32), 1.6)
        for hole in holes:
            good &= ~inside(list(hole), x, y)
        for _ in range(rim):  # without the ink of the outline
            p = np.pad(good, 1)
            good = good & p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:]
        bare = good & ~over & ~ends
        soft = enlarge(self._bridged(self._filled(light, bare), bare, good & over & ~ends), ZOOM)
        self.whole = strokes(soft, np.clip(enlarge(blur(good.astype(np.float32), 0.7), ZOOM) * 2.0 - 1.0, 0.0, 1.0), **hand)
        for half, much, *points in added:
            self._add(half, much, points)
        self.broad = blur(self.whole, broad * ZOOM)
        self.hue = np.stack([blur(self._filled(part[..., c], bare), hue) for c in range(3)], axis=-1)
        shine = np.maximum(self.hue @ LUM, 1.0)[..., None]
        self.hue = 1.0 + (self.hue / shine - 1.0) * (1.0 + (rich - 1.0) * np.clip((shine - 105.0) / 50.0, 0.0, 1.0))  # colour for a brightness of 1
        self.dots = part[bare]

    @staticmethod
    def _filled(part, good):
        out, have, left = np.where(good, part, 0.0), good.astype(np.float32), ~good
        new = out.copy()
        for s in (1.0, 1.6, 2.5, 4.0, 7.0, 12.0, 20.0, 40.0):
            much = blur(have, s)
            now = left & (much > 0.15)
            new[now] = (blur(out, s) / np.maximum(much, 1e-6))[now]
            left &= ~now
        new[left] = part[good].mean()
        return np.where(good, part, blur(new, 1.0))

    @staticmethod
    def _bridged(part, good, over):
        """Draws the hair on across a leader line: each dot there lies between two that are found along the hair on both sides."""
        gy, gx = np.gradient(part)
        p = np.pad(good, 1)
        sure = (good & p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:]).astype(np.float32)
        a, b, c = (blur(q * sure, 2.5) for q in (gx * gx, gx * gy, gy * gy))
        turn = 0.5 * np.arctan2(2 * b, a - c) + 0.5 * np.pi
        new, (h, w) = part.copy(), part.shape
        for i, j in zip(*np.nonzero(over)):
            ends = []
            for way in (-1, 1):
                y, x, t = float(i), float(j), turn[i, j]
                for n in range(1, 60):
                    y, x = y + 0.4 * way * np.sin(t), x + 0.4 * way * np.cos(t)
                    m, k = int(round(y)), int(round(x))
                    if not (0 <= m < h - 1 and 0 <= k < w - 1):
                        break
                    if good[m, k]:
                        ends.append((n, part[m, k]))
                        break
                    u = turn[m, k]  # follow the hair, whichever way the angle is written
                    t = u if np.cos(u - t) > 0 else u + np.pi
            if len(ends) == 2:
                (n0, v0), (n1, v1) = ends
                new[i, j] = (v0 * n1 + v1 * n0) / (n0 + n1)
        return new

    def _add(self, half, much, points):
        """Draws one strand that ends in points."""
        share = np.linspace(0.0, 1.0, 60)
        line = (curve(points, share) - (self.x0, self.y0)) * ZOOM
        (x0, y0), (x1, y1) = np.maximum(line.min(0) - half * ZOOM - 2, 0).astype(int), np.minimum(line.max(0) + half * ZOOM + 3, self.whole.shape[::-1]).astype(int)
        y, x = np.mgrid[y0:y1, x0:x1] + 0.5
        far = np.hypot(x[..., None] - line[:, 0], y[..., None] - line[:, 1])
        near = far.argmin(axis=-1)
        cover = np.clip((half * ZOOM * np.sin(np.pi * share**0.8) ** 0.7)[near] - far.min(axis=-1) + 0.5, 0.0, 1.0)
        self.whole[y0:y1, x0:x1] += (much * cover).astype(np.float32)

    def _at(self, p, zoom, x, y):
        h, w = p.shape[:2]
        row, col = np.clip((y - self.y0) * zoom - 0.5, 0, h - 1.001), np.clip((x - self.x0) * zoom - 0.5, 0, w - 1.001)
        i, j = row.astype(int), col.astype(int)
        u, v = ((q - k)[(...,) + (None,) * (p.ndim - 2)] for q, k in ((row, i), (col, j)))
        return (p[i, j] * (1 - v) + p[i, j + 1] * v) * (1 - u) + (p[i + 1, j] * (1 - v) + p[i + 1, j + 1] * v) * u

    def read(self, x, y):
        """Broad brightness there with its hue, and how much the strokes differ from that brightness."""
        broad = self._at(self.broad, ZOOM, x, y)
        return np.concatenate([broad[..., None], self._at(self.hue, 1, x, y)], axis=-1), self._at(self.whole, ZOOM, x, y) - broad

    def shows(self, x, y):
        """1 where the sheet shows the wanted part, 0 where it ends or something lies over it."""
        return self._at(self.within, 1, x, y)
