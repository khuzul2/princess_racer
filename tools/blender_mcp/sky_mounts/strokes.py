"""Feathers and fur on the body, drawn as single strokes that lie over each other from the tail to the head.

Every stroke is placed on the surface with its own direction, size and colour. Its root melts into
what lies below, only the free end shows a line and a small shadow, like brush work on a painting.
"""
import numpy as np
from .shapes import unit
from .uvpaint import smoothstep, hash01


def scatter(V, F, spacing, seed=1, pool=26, rest=None):
    """Even but irregular points on a surface; spacing(P) = distance to the neighbours in metres. rest: the same surface in the pose
    that `spacing` knows; then the places on it are returned too."""
    rest = V if rest is None else rest
    rng = np.random.default_rng(seed)
    T = V[F]
    n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    area = np.linalg.norm(n, axis=1) * .5
    r0 = np.maximum(spacing(rest[F].mean(1)), 1e-3)
    want = area / r0 ** 2 * pool
    k = np.floor(want + rng.random(len(F))).astype(int)
    f = np.repeat(np.arange(len(F)), k)
    a, b = rng.random(len(f)), rng.random(len(f))
    m = a + b > 1
    a[m], b[m] = 1 - a[m], 1 - b[m]
    at = lambda T: T[f, 0] + (T[f, 1] - T[f, 0]) * a[:, None] + (T[f, 2] - T[f, 0]) * b[:, None]
    P, P0 = at(T), at(rest[F])
    order = rng.permutation(len(P))
    P, P0, f = P[order], P0[order], f[order]
    r = np.maximum(spacing(P0), 1e-3)
    cell = r.max()
    grid, keep = {}, []
    key = np.floor(P / cell).astype(int)
    for i in range(len(P)):
        c = key[i]
        ok = True
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for dz in (-1, 0, 1):
                    for j in grid.get((c[0] + dx, c[1] + dy, c[2] + dz), ()):
                        q = P[i] - P[j]
                        if q @ q < min(r[i], r[j]) ** 2:
                            ok = False
                            break
                    if not ok:
                        break
                if not ok:
                    break
            if not ok:
                break
        if ok:
            keep.append(i)
            grid.setdefault(tuple(c), []).append(i)
    return (P[keep], unit(n)[f[keep]]) if rest is V else (P[keep], unit(n)[f[keep]], P0[keep])


class Brush:
    """Finds the texels around a stroke and paints it on a Canvas (mask = colour zones, tone = drawn shading)."""
    def __init__(self, canvas, cell=.022):
        self.c, self.cell = canvas, cell
        k = np.floor(canvas.P / cell).astype(np.int64)
        self.lo = k.min(0) - 1
        self.dim = k.max(0) - self.lo + 2
        key = ((k - self.lo) @ np.array([self.dim[1] * self.dim[2], self.dim[2], 1]))
        self.order = np.argsort(key, kind='stable')
        self.start = np.searchsorted(key[self.order], np.arange(self.dim.prod() + 1))
        self.P, self.N = canvas.P.astype(np.float32), canvas.N.astype(np.float32)
        self.px = canvas.px                   # size of a texel: edges and lines get at least that soft

    def near(self, lo, hi):
        a = np.maximum(np.floor(lo / self.cell).astype(int) - self.lo, 0)
        b = np.minimum(np.floor(hi / self.cell).astype(int) - self.lo, self.dim - 1)
        out = []
        for x in range(a[0], b[0] + 1):
            for y in range(a[1], b[1] + 1):
                i = (x * self.dim[1] + y) * self.dim[2]
                s, e = self.start[i + a[2]], self.start[i + b[2] + 1]
                if e > s:
                    out.append(self.order[s:e])
        return np.concatenate(out) if out else np.zeros(0, int)

    def stroke(self, root, normal, d, l, w, weights, seed=0, tone=1.0, tip=.05, line=.0024, ink=.40, inkc=(.50, .42, .40), shadow=.008, dark=.22, melt=(.10, .55), points=1, bend=0.0, sharp=1.5, warm=.04, facet=0.0, sun=(0, 0, 1.0)):
        """One feather or tuft of fur. weights = colour zones, tone = brightness, points = number of ends; facet: light on the half that looks towards `sun`, the other half gets a third of it as shade."""
        d = unit(d - normal * (d @ normal))
        s = np.cross(normal, d)
        end = root + d * l
        m = w * .6 + shadow
        i = self.near(np.minimum(root, end) - m, np.maximum(root, end) + m)
        if not len(i):
            return
        q = self.P[i] - root
        h = np.abs(q @ normal)
        ok = (h < .5 * l + .01) & (self.N[i] @ normal > .15)
        i, q = i[ok], q[ok]
        if not len(i):
            return
        t, a = q @ d / l, q @ s
        a = a - bend * w * np.clip(t, 0, 1.2) ** 2
        x = np.clip((t - .42) / .58, 0, 1)
        hw = w * .5 * np.where(t < .42, .72 + .28 * np.sin(np.clip(t / .42, 0, 1) * np.pi / 2), np.maximum(1 - x ** sharp, 0) ** .85)
        reach = 1.0
        if points > 1:                                    # ragged end with several points
            k = (a / w + .5) * points
            k = np.abs(k - np.floor(k) - .5) * 2          # 0 in the middle of a point, 1 in a notch
            jag = (.16 + .10 * hash01(seed, 5)) * k
            reach = 1 - jag
            hw = w * .5 * np.where(t < .42, .72 + .28 * np.sin(np.clip(t / .42, 0, 1) * np.pi / 2), np.maximum(1 - np.clip((t - .42) / .58, 0, 1) ** (sharp * 1.5), 0) ** .7)
        side = hw - np.abs(a)
        tipd = (reach - t) * l * .55
        e = np.minimum(side * .9, tipd)                   # metres to the rim
        px = self.px[i]
        inside = (e > -.5 * px) & (t > 0)
        C = self.c
        # small shadow on what lies below, only around the free end
        o = (e < 1.1 * px) & (t > .35)                      # also below the soft rim, or a pale seam shines through it
        if dark > 0 and o.any():
            k = smoothstep(shadow, 0, np.maximum(-e[o], 0)) * smoothstep(.35, .75, t[o]) * dark
            C.tone[i[o]] *= 1 - k[:, None] * np.array([.92, 1.0, 1.0])
        i, t, e, a, hw, px = i[inside], t[inside], e[inside], a[inside], hw[inside], px[inside]
        if not len(i):
            return
        on = (smoothstep(melt[0], melt[1], t) * smoothstep(-.5 * px, np.maximum(.0014, 1.0 * px), e))[:, None]
        r = hash01(seed, 1), hash01(seed, 2)
        T = tone * (1 + tip * smoothstep(.45, 1.0, t) - .5 * tip * smoothstep(.75, .3, t))
        T = T * (1 + .045 * smoothstep(.010, .004, e) * smoothstep(.45, .8, t))
        if facet:
            y = a / np.maximum(hw, 1e-4) * (1 if s @ np.asarray(sun, float) >= 0 else -1)          # 1 = the rim that looks to the light
            lit = smoothstep(.02, .02 + np.maximum(.12, 1.5 * px / np.maximum(hw, 1e-4)), y) * smoothstep(1.0, .72, y) * smoothstep(.34, .50, t) * smoothstep(1.02, .86, t)
            T = T + facet * (lit - .33 * smoothstep(.0, -.5, y) * smoothstep(.3, .6, t))
        T = T[:, None] * (1 + warm * (r[0] - .5) * np.array([.3, -.6, -1.4]))
        thick = line * (.6 + .8 * smoothstep(-1, 1, a / np.maximum(hw, 1e-4) * (1 if r[1] > .5 else -1)))
        thick = np.maximum(thick, 2.2 * px)
        k = (smoothstep(thick, thick * .15, e) * smoothstep(.45, .85, t) * ink)[:, None]
        T = T * (1 - k * (1 - np.asarray(inkc)))
        C.tone[i] = C.tone[i] * (1 - on) + T * on
        if weights is not None:
            C.mask[i] = C.mask[i] * (1 - on) + np.asarray(weights) * on

    def lay(self, P, N, D, L, W, colours, order, style=None, seed=0):
        """Many strokes, painted in the given order; strokes at the middle line are drawn for both sides."""
        style = style or (lambda i: {})
        for j in np.argsort(order, kind='stable'):
            st = style(j)
            if st is None:
                continue
            k = seed * 10007 + int(j)
            a = (hash01(k, 7) - .5) * 2 * st.pop('turn', 9)
            c, s = np.cos(np.radians(a)), np.sin(np.radians(a))
            d = D[j] * c + np.cross(N[j], D[j]) * s
            l, w = L[j] * (1 + (hash01(k, 8) - .5) * .3), W[j] * (1 + (hash01(k, 9) - .5) * .3)
            self.stroke(P[j], N[j], d, l, w, None if colours is None else colours[j], seed=k, bend=(hash01(k, 10) - .5) * .5, **st)
            if P[j, 0] < w * 1.2 + max(-d[0], 0) * l:
                m = np.array([-1.0, 1, 1])
                self.stroke(P[j] * m, N[j] * m, d * m, l, w, None if colours is None else colours[j], seed=k, bend=0.0, **st)


# ---------------------------------------------------------------- painting after a drawing, in its own pixels
def to_line(line, X, Y, wide=1.0):
    """Distance to a drawn line and how far along it, in pixels of the drawing."""
    L = np.asarray(line, float)
    best, at = np.full(np.shape(X), 1e9), np.zeros(np.shape(X))
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(L, axis=0), axis=1))])
    for k in range(len(L) - 1):
        e = L[k + 1] - L[k]
        t = np.clip(((X - L[k, 0]) * e[0] + (Y - L[k, 1]) * e[1]) / (e @ e), 0, 1)
        d = np.hypot(X - L[k, 0] - t * e[0], Y - L[k, 1] - t * e[1])
        m = d < best
        best, at = np.where(m, d, best), np.where(m, (s[k] + t * (s[k + 1] - s[k])) / s[-1], at)
    return best, at


def pen(line, X, Y, wide, soft=1.2):
    """A stroke that swells in the middle and runs out thin at both ends."""
    d, t = to_line(line, X, Y)
    w = wide * np.sin(np.pi * np.clip(.12 + .80 * t, 0, 1)) ** .7
    return smoothstep(w + soft, w - soft, d)


def inside(poly, X, Y):
    """Whether places lie inside a drawn outline."""
    L, on = np.asarray(poly, float), np.zeros(np.shape(X), bool)
    for (x0, y0), (x1, y1) in zip(L, np.roll(L, -1, 0)):
        if y0 != y1:
            on ^= ((y0 > Y) != (y1 > Y)) & (X < x0 + (Y - y0) * (x1 - x0) / (y1 - y0))
    return on


def patch(poly, X, Y, soft=2.0):
    """1 inside a drawn outline, 0 outside; its edge is `soft` pixels wide."""
    d, _ = to_line(np.vstack([poly, poly[:1]]), X, Y)
    return smoothstep(-soft, soft, np.where(inside(poly, X, Y), d, -d))


def soften(A, wide):
    """A picture blurred over some texels."""
    n = int(np.ceil(2.5 * wide))
    k = np.exp(-.5 * (np.arange(-n, n + 1) / wide) ** 2)
    for ax in (0, 1):
        m = A.shape[ax]
        B = np.take(A, np.clip(np.arange(-n, m + n), 0, m - 1), ax)
        A = sum(w * (B[i:i + m] if ax == 0 else B[:, i:i + m]) for i, w in enumerate(k / k.sum()))
    return A


def even(T, reach=2.0):
    """Evens out the steps that the grid of the texture leaves in slanting lines and edges: every texel becomes the mean of the places beside it
    along the stroke. Across the stroke nothing gets softer."""
    T = np.asarray(T, np.float32)
    gy, gx = np.gradient(T.mean(2))
    xx, yy, xy = (soften(a, 1.3) for a in (gx * gx, gy * gy, gx * gy))
    clear = (np.sqrt((xx - yy) ** 2 + 4 * xy ** 2) / (xx + yy + 1e-9)) ** 2 * smoothstep(1e-5, 2e-4, xx + yy)
    a = .5 * np.arctan2(2 * xy, xx - yy) + np.pi / 2       # along the stroke
    dx, dy = np.cos(a), np.sin(a)
    h, w = a.shape
    Y, X = np.mgrid[0:h, 0:w]
    out, total = T.copy(), 1.0
    for t in (.8, 1.6, 2.4, 3.2):
        g = float(np.exp(-.5 * (t / reach) ** 2))
        for s in (t, -t):
            x, y = np.clip(X + s * dx, 0, w - 1.001), np.clip(Y + s * dy, 0, h - 1.001)
            i, j = y.astype(int), x.astype(int)
            f, e = (y - i)[..., None], (x - j)[..., None]
            out += g * ((T[i, j] * (1 - e) + T[i, j + 1] * e) * (1 - f) + (T[i + 1, j] * (1 - e) + T[i + 1, j + 1] * e) * f)
        total += 2 * g
    k = clear[..., None]
    return T * (1 - k) + out / total * k
