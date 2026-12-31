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
