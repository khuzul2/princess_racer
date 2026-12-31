"""Texture layout and painting. Every texel knows its place on the model."""
import numpy as np


def pack(boxes, W=0.47, H=0.96, pad=0.008):
    """Skyline packing of (w, h) boxes into W x H; returns the largest scale and the corners."""
    boxes = np.asarray(boxes, float)

    def fit(s):
        order = sorted(range(len(boxes)), key=lambda i: (-boxes[i, 1], i))
        sky = [(0.0, 0.0, W)]  # x, y, width
        pos = [None] * len(boxes)
        for i in order:
            w, h = boxes[i] * s + pad
            best = None
            for a in range(len(sky)):
                x, y, left, k = sky[a][0], 0.0, w, a
                if x + w > W + pad + 1e-9:
                    break
                while left > 1e-9 and k < len(sky):
                    y = max(y, sky[k][1])
                    left -= sky[k][2]
                    k += 1
                if y + h <= H + pad and (best is None or y < best[1] - 1e-9):
                    best = (x, y)
            if best is None:
                return None
            x, y = best
            pos[i] = (x, y)
            new = []
            for sx, sy, sw in sky:
                l, r = max(sx, x), min(sx + sw, x + w)
                if r <= l:
                    new.append((sx, sy, sw))
                    continue
                if sx < x:
                    new.append((sx, sy, x - sx))
                if sx + sw > x + w:
                    new.append((x + w, sy, sx + sw - x - w))
            new.append((x, y + h, w))
            sky = sorted(new)
        return pos
    lo, hi = 1e-4, 10.0
    for _ in range(40):
        m = (lo * hi) ** 0.5
        if fit(m):
            lo = m
        else:
            hi = m
    return lo, fit(lo)


def raster(uv, F, res, attrs, pad=10):
    """Interpolate vertex data over the UV triangles. Returns a dict of images and the cover mask."""
    px = uv * [res, res] - 0.5
    if 'P' in attrs:  # badly stretched triangles first, so that good ones lie on top
        V = attrs['P']
        a3 = np.linalg.norm(np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]), axis=1)
        e1, e2 = uv[F[:, 1]] - uv[F[:, 0]], uv[F[:, 2]] - uv[F[:, 0]]
        F = F[np.argsort(-np.abs(e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]) / np.maximum(a3, 1e-9), kind='stable')]
    tri = np.full((res, res), -1, int)
    b1 = np.zeros((res, res), np.float32)
    b2 = np.zeros((res, res), np.float32)
    for t, f in enumerate(F):
        a, b, c = px[f]
        x0, x1 = int(np.floor(min(a[0], b[0], c[0]))), int(np.ceil(max(a[0], b[0], c[0])))
        y0, y1 = int(np.floor(min(a[1], b[1], c[1]))), int(np.ceil(max(a[1], b[1], c[1])))
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, res - 1), min(y1, res - 1)
        if x1 < x0 or y1 < y0:
            continue
        d = (b[0]-a[0]) * (c[1]-a[1]) - (c[0]-a[0]) * (b[1]-a[1])
        if abs(d) < 1e-12:
            continue
        X, Y = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        u = ((X-a[0]) * (c[1]-a[1]) - (c[0]-a[0]) * (Y-a[1])) / d
        v = ((b[0]-a[0]) * (Y-a[1]) - (X-a[0]) * (b[1]-a[1])) / d
        e = 0.02
        m = (u >= -e) & (v >= -e) & (u + v <= 1 + e)
        if m.any():
            yy, xx = Y[m], X[m]
            tri[yy, xx], b1[yy, xx], b2[yy, xx] = t, u[m], v[m]
    cover = tri >= 0
    # grow the borders so that filtering never picks up empty texels
    ty, tx = np.indices((res, res))
    src = np.where(cover, ty * res + tx, -1)
    for _ in range(pad):
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            s = np.roll(src, (dy, dx), (0, 1))
            if dy == 1: s[0] = -1
            if dy == -1: s[-1] = -1
            if dx == 1: s[:, 0] = -1
            if dx == -1: s[:, -1] = -1
            src = np.where((src < 0) & (s >= 0), s, src)
    has = src >= 0
    out = {}
    s = src[has]
    t = tri.ravel()[s]
    u, v = b1.ravel()[s][:, None], b2.ravel()[s][:, None]
    for k, A in attrs.items():
        A = np.asarray(A, float)
        A = A[:, None] if A.ndim == 1 else A
        out[k] = A[F[t, 0]] * (1 - u - v) + A[F[t, 1]] * u + A[F[t, 2]] * v
    return out, has, t


def hash01(i, j, k=0):
    h = np.sin(i * 127.1 + j * 311.7 + k * 74.7) * 43758.5453
    return h - np.floor(h)


def shingles(row, col, reach=1.75, point=0.55, width=1.08, jitter=0.0, sharp=1.8, tip=0.5):
    """Overlapping feathers or scales.

    row grows from the head towards the tail, col runs around the body, one unit per feather.
    Feathers closer to the head lie on top. Returns for every texel: row and column of the
    feather on top, place along it (0 root .. 1 tip), place across it (-1..1), distance to its
    rim, and the distance to the rim of the feather that lies over it (for its shadow).
    `tip` 0.5 gives round ends, 1 gives pointed ones.
    """
    n = len(row)
    R, C, T, U, E = np.zeros(n), np.zeros(n), np.full(n, .02), np.zeros(n), np.zeros(n)
    S = np.full(n, 9.0)
    done = np.zeros(n, bool)
    base = np.floor(row)
    for k in range(int(np.ceil(reach)), -1, -1):
        r = base - k
        off = 0.5 * np.mod(r, 2)
        c = np.floor(col - off + 0.5)
        j = (hash01(r, c, 1) - 0.5) * jitter
        t = (row - r + j) / reach
        u = (col - c - off) * 2 / width
        s = np.clip((t - point) / max(1 - point, 1e-3), 0, 1)
        hw = np.clip(1 - s ** sharp, 0, 1) ** tip
        rim = np.minimum((hw - np.abs(u)) * width * 0.5 * (0.8 if tip > .7 else 1.0), (1 - t) * reach)
        hit = ~done & (t >= 0) & (rim > 0)
        out = ~done & ~hit & (t >= 0)
        S[out] = np.minimum(S[out], -rim[out])
        R[hit], C[hit], T[hit], U[hit], E[hit] = r[hit], (c + off)[hit], t[hit], u[hit], rim[hit]
        done |= hit
    left = ~done
    R[left], C[left] = base[left], np.floor(col[left] + 0.5)
    return R, C, T, U, E, S


def ramp(g, rows):
    """Greys to colours: rows of grey, r, g, b."""
    rows = np.asarray(rows, float)
    return np.stack([np.interp(g, rows[:, 0], rows[:, k]) for k in (1, 2, 3)], -1)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)
