"""Painting the body: colour zones and shading maps, texel by texel from the place on the model."""
import numpy as np
from .shapes import unit
from .strokes import even
from .uvpaint import shingles, smoothstep, hash01, raster


class Canvas:
    """All texels of the +X half with their place on the body, plus the maps to fill.

    mask: R belly, G muzzle, B stocking height, A trim.
    ilm:  R light in the hollows, G highlight on ridges (0.5 = none), B material, A ink line.
    tone: drawn shading that multiplies the colour (feathers, fur, soft hollows), at twice the size.
    """
    def __init__(self, uv, F, V, N, res=2048, pad=16, worn=None):
        """worn: places and normals after a mouth that was shaped open has been closed; what lies over the skin that gives way is drawn there."""
        self.res = res
        V1, N1 = (V, N) if worn is None else worn
        e, g = V1[F[:, 1:]] - V1[F[:, :1]], uv[F[:, 1:]] - uv[F[:, :1]]
        a3, a2 = np.linalg.norm(np.cross(e[:, 0], e[:, 1]), axis=1), np.abs(g[:, 0, 0] * g[:, 1, 1] - g[:, 0, 1] * g[:, 1, 0])
        size = [np.bincount(F.ravel(), np.repeat(a, 3), len(V)) for a in (a3, a2)]
        size = np.sqrt(size[0] / np.maximum(size[1], 1e-12)) / res
        side = lambda X, i, j: np.linalg.norm(X[F[:, i]] - X[F[:, j]], axis=1)
        pull = np.max([np.abs(np.log(np.maximum(side(V1, i, j), 1e-6) / np.maximum(side(V, i, j), 1e-6))) for i, j in ((0, 1), (1, 2), (2, 0))], 0)
        give = np.zeros(len(V))
        np.maximum.at(give, F.ravel(), np.repeat(smoothstep(.35, .70, pull), 3))
        at, self.has, self.tri = raster(uv, F, res, {'P': V, 'N': N, 'S': size, 'P1': V1, 'N1': N1, 'G': give}, pad)
        length = lambda n: n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        self.P, self.N, self.P1, self.N1 = at['P'], length(at['N']), at['P1'], length(at['N1'])
        self.px = np.clip(at['S'][:, 0], .0004, .004)     # size of a texel on the model, in metres
        self.flat = 1 - at['G'][:, 0]                     # 0 where skin that gives way is squeezed or pulled: no fine lines there
        k = len(self.P)
        self.mask = np.zeros((k, 4))
        self.ilm = np.tile([1.0, 0.5, 0.22, 0.0], (k, 1))
        self.tone = np.full((k, 3), .90)
        # one texel of every 2 x 2 block stands for the slow measurements
        i = np.flatnonzero(self.has.ravel())
        _, self.sub, self.rep = np.unique(i // res // 2 * res + i % res // 2, return_index=True, return_inverse=True)
        self.rep = self.rep.ravel()
        # between two such texels the measured values run evenly; across the edge of a patch they do not
        at = np.full((res // 2 + 1, res // 2 + 1), -1)
        r, q = i // res, i % res
        at[r[self.sub] // 2, q[self.sub] // 2] = np.arange(len(self.sub))
        self.near = np.stack([at[(r + a) // 2, (q + b) // 2] for a in (0, 1) for b in (0, 1)], 1)
        far = np.linalg.norm(self.P[self.sub[self.near]] - self.P[self.sub[self.rep]][:, None], axis=2) > 6 * self.px[:, None]
        self.near = np.where((self.near < 0) | far, self.rep[:, None], self.near)

    def coarse(self, fn):
        """fn(places, normals) for every texel, measured at half the size."""
        A = np.asarray(fn(self.P[self.sub], self.N[self.sub]), float)
        return sum(A[self.near[:, k]] for k in range(4)) / 4

    def occlusion(self, shape, steps=((.02, .25), (.06, .35), (.15, .40)), lo=.55):
        """Light in the hollows, 1 = open."""
        a = self.coarse(lambda P, N: sum(w * np.clip(shape(P + N * h) / h, 0, 1) for h, w in steps))
        self.ilm[:, 0] *= lo + (1 - lo) * a
        return a

    def ridges(self, shape, h=.05):
        """How much the body bulges here: 0 flat or hollow, 1 a thin ridge. In a crease between two shapes the distance inside is wrong, so the outside decides there."""
        return self.coarse(lambda P, N: np.clip(1 + shape(P - N * h) / h, 0, 1) * smoothstep(.84, .96, shape(P + N * h) / h))

    def draw(self, k, colour):
        """Multiply the tone by a colour where k is 1."""
        self.tone *= 1 - np.clip(k, 0, 1)[:, None] * (1 - np.asarray(colour, float))

    def line(self, k, strength=0.8, dark=0.62):
        """Draw an ink line where k is 1."""
        k = np.clip(k, 0, 1)
        self.ilm[:, 0] *= 1 - (1 - dark) * k
        self.ilm[:, 3] = np.maximum(self.ilm[:, 3], strength * k)

    def shade(self, k, dark):
        self.ilm[:, 0] *= 1 - (1 - dark) * np.clip(k, 0, 1)

    def light(self, k, to=0.75):
        self.ilm[:, 1] = np.maximum(self.ilm[:, 1], 0.5 + (to - 0.5) * np.clip(k, 0, 1))

    def feathers(self, f, on, ink=0.75, line=0.0028, shadow=0.35, shaft=0.35, tone=0.06, depth=0.012, dark=0.60, calm=0.0):
        """Shade one plumage where `on` is true: rim lines, shadow under the next feather, soft shafts."""
        k = np.where(on, 1.0, 0.0)
        # some feathers are only hinted at, so that the pattern does not look like fish scales
        w = 1 - calm * smoothstep(0.35, 0.75, f.rnd2)
        self.line(k * w * smoothstep(line, line * 0.35, f.rim), ink, dark)
        self.shade(k * smoothstep(depth, 0.0, f.under), 1 - shadow)
        self.shade(k * smoothstep(0.9, 0.2, f.t) * 0.5, 0.90)
        self.shade(k * f.rnd, 1 - tone)
        self.light(k * smoothstep(0.35, 0.8, f.t) * smoothstep(0.55, 0.15, np.abs(f.u)) * smoothstep(0, line * 2, f.rim), 0.5 + shaft * 0.5)

    def images(self, base_mask=(0, 0, 0, 0), base_ilm=(1, .5, .22, 0)):
        """Mask and light map at half the size, tone at full size; the left side is the mirror image."""
        out, r = [], self.res
        for A, b, half in ((self.mask, base_mask, True), (self.ilm, base_ilm, True), (self.tone, (.9, .9, .9), False)):
            I = np.tile(np.asarray(b, np.float32), (r, r, 1))
            I[self.has] = A
            if half:
                I = I.reshape(r // 2, 2, r // 2, 2, -1).mean((1, 3))
            w = I.shape[1]
            if not half:
                I[:, w // 2:] = even(I[:, w // 2:])
            I[:, :w // 2] = I[:, w // 2:][:, ::-1]
            out.append(np.clip(np.round(I * 255), 0, 255).astype(np.uint8))
        out[2] = np.dstack([out[2], np.full((r, r, 1), 255, np.uint8)])
        return out


class Rows:
    """Feather or scale rows along a line, `n` per half turn, sized by the girth of the body."""
    def __init__(self, line, n, aspect=0.75, start='end', full=False, lo=0.0, grow=None):
        self.line, self.n, self.full = line, n, full
        girth = np.pi * (line.rad[:, 0] + 0.5 * (line.rad[:, 1] + line.rad[:, 2])) * 0.5
        step = np.maximum(girth / n * aspect, lo)
        if grow is not None:
            step = step * grow(line.C)
        rate = 1 / step
        cum = np.concatenate([[0], np.cumsum(0.5 * (rate[1:] + rate[:-1]) * np.diff(line.arc))])
        self.sign = 1.0
        if start == 'end':
            cum = cum[-1] - cum
        self.arc, self.cum, self.step = line.arc, cum, step

    def place(self, P):
        a, b, c, R, arc, _ = self.line.local(P)
        ext = np.where((arc <= 1e-9) | (arc >= self.arc[-1] - 1e-9), c, 0)
        o = np.argsort(self.arc)
        row = np.interp(arc, self.arc, self.cum)
        e = np.where(arc <= 1e-9, (self.cum[1] - self.cum[0]) / (self.arc[1] - self.arc[0]), (self.cum[-1] - self.cum[-2]) / (self.arc[-1] - self.arc[-2]))
        row = row + ext * e
        B = np.where(b >= 0, R[:, 1], R[:, 2])
        f = np.arctan2(a / R[:, 0] if self.full else np.abs(a) / R[:, 0], b / B)
        return row, f / np.pi * self.n, np.interp(arc, self.arc, self.step)

    def centre(self, row, col, along=0.8):
        """Point on the line's own surface in the middle of a feather."""
        r = row + along
        o = np.argsort(self.cum)
        arc = np.interp(r, self.cum[o], self.arc[o])
        i = np.clip(np.searchsorted(self.arc, arc) - 1, 0, len(self.arc) - 2)
        t = ((arc - self.arc[i]) / (self.arc[i+1] - self.arc[i]))[:, None]
        L = lambda A: A[i] * (1 - t) + A[i+1] * t
        f = col / self.n * np.pi
        R = L(self.line.rad)
        s, c = np.sin(f), np.cos(f)
        return L(self.line.C) + L(self.line.S) * (R[:, 0] * s)[:, None] + L(self.line.U) * (np.where(c >= 0, R[:, 1], R[:, 2]) * c)[:, None], arc


class Rings:
    """Rows around a pole (head feathers grow away from the beak)."""
    def __init__(self, centre, axis, n, step, radius, up=(0, 0, 1)):
        self.c, self.ax = np.asarray(centre, float), unit(axis)
        self.up = unit(np.asarray(up, float) - (np.asarray(up, float) @ self.ax) * self.ax)
        self.sd = np.cross(self.ax, self.up)
        if self.sd[0] < 0:
            self.sd = -self.sd
        self.n, self.step, self.r = n, step, radius

    def place(self, P):
        q = P - self.c
        d = unit(q)
        t = np.arccos(np.clip(d @ self.ax, -1, 1))
        f = np.arctan2(np.abs(d @ self.sd), d @ self.up)
        return t * self.r / self.step, f / np.pi * self.n, np.full(len(P), self.step)

    def centre(self, row, col, along=0.8):
        t = (row + along) * self.step / self.r
        f = col / self.n * np.pi
        d = np.cos(t)[:, None] * self.ax + np.sin(t)[:, None] * (np.cos(f)[:, None] * self.up + np.sin(f)[:, None] * self.sd)
        return self.c + d * self.r, t * self.r


class Plumage:
    """One field of overlapping feathers, evaluated for all texels."""
    def __init__(self, field, P, reach=1.8, point=0.45, width=1.12, jitter=0.25, sharp=1.6, along=0.8, tip=0.5):
        row, col, cell = field.place(P)
        self.R, self.C, self.t, self.u, self.e, self.s = shingles(row, col, reach, point, width, jitter, sharp, tip)
        self.cell = cell
        self.rim = self.e * cell        # metres to the own rim
        self.under = self.s * cell      # metres to the rim of the feather above
        self.at, self.arc = field.centre(self.R, self.C, along)
        self.rnd = hash01(self.R, self.C, 5)
        self.rnd2 = hash01(self.R, self.C, 9)

    def mean(self, P, on):
        """Average place of every feather, taken over its texels where `on` is true."""
        key = np.round(self.R * 2).astype(int) * 4096 + np.round(self.C * 2).astype(int)
        _, inv = np.unique(key, return_inverse=True)
        inv = inv.ravel()
        n = inv.max() + 1
        c = np.maximum(np.bincount(inv[on], minlength=n), 1)
        return np.stack([np.bincount(inv[on], P[on, k], n) / c for k in range(3)], 1)[inv]


def write_png(path, A):
    """Plain PNG writer, so that no image library is needed."""
    import struct
    import zlib
    A = np.asarray(A, np.uint8)
    h, w, c = A.shape
    # filter 1 (difference to the left texel) keeps the files small
    B = A.astype(np.int16)
    B[:, 1:] -= A[:, :-1]
    raw = np.concatenate([np.ones((h, 1), np.uint8), (B % 256).astype(np.uint8).reshape(h, -1)], 1).tobytes()
    chunk = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
    with open(path, 'wb') as f:
        f.write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, {1: 0, 3: 2, 4: 6}[c], 0, 0, 0))
                + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))
