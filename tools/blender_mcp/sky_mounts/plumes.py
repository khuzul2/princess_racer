"""Neck ruffs, crests and tail tufts: closed feathers and locks with a painted grey map.

The game colours them from root to tip by the red channel: .14 ink, .18 root, .62 tip, brighter = light.
All values here are these linear ones; `atlas` encodes them for the file.
"""
import numpy as np
from .shapes import unit, spline
from .parts import Part, outward
from .uvpaint import smoothstep, hash01


def leaf(C, S, N, w, h, uvbox, mat='mane', sag=0.0, tag='plume'):
    """One closed feather or lock. Rings of left, ridge and right; the last row of C is the point."""
    C, S, N = np.asarray(C, float), unit(np.asarray(S, float)), unit(np.asarray(N, float))
    k = len(C) - 1
    w, h = np.asarray(w, float)[:k, None] * .5, np.asarray(h, float)[:k, None]
    u0, v0, u1, v1 = uvbox
    arc = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(C, axis=0), axis=1))])
    v = v0 + (v1 - v0) * arc / arc[-1]
    wm = max(w.max(), 1e-6)
    V = np.stack([C[:k] - S[:k] * w - N[:k] * sag, C[:k] + N[:k] * h, C[:k] + S[:k] * w - N[:k] * sag], 1).reshape(-1, 3)
    uv = np.stack([np.stack([.5 * (u0 + u1) + s * .5 * (u1 - u0) * w[:, 0] / wm, v[:k]], 1) for s in (-1, 0, 1)], 1).reshape(-1, 2)
    V, uv = np.vstack([V, C[k]]), np.vstack([uv, [.5 * (u0 + u1), v[k]]])
    F = [[0, 1, 2]]
    for i in range(k - 1):
        for j in range(3):
            a, b = 3 * i + j, 3 * i + (j + 1) % 3
            F += [[a, b, b + 3], [a, b + 3, a + 3]]
    o = 3 * (k - 1)
    F += [[o + j, o + (j + 1) % 3, 3 * k] for j in range(3)]
    F = np.array(F)
    F[1:] = F[1:, ::-1]
    return outward(Part(mat, V, F, uv=uv, crease=75, tag=tag))


def skirt(skin, line, root, edge, n, lift, strip, notch=.70, seed=0, tag='ruff', soft=.8, vary=1.0):
    """One ring of pointed feathers around the neck, made as a closed sheet with free points.

    line = the loft of the body; root(t), edge(t) = places along it where the ring starts and where its points end
    (t = angle in degrees, 0 = nape, 180 = throat); lift(t) = height of the points above the skin; strip = its part
    of the texture (u0, v0, u1, v1), u from the nape to the throat, v from the root to the points.
    soft = how far the light follows the round neck instead of the flat faces; vary = how much the feathers differ from
    each other in width, length and direction (give the same value to `paint_skirt`).
    Returns the +X half and, per vertex, the angle and the place between root (0) and point (1).
    """
    r = lambda k, *q: vary * (np.array([hash01(int(i), seed, *q) for i in np.atleast_1d(k)]) - .5)
    tb, tc = np.linspace(0, 180, n + 1), (np.arange(n) + .5) * 180 / n
    w = 180 / n
    tb[1:-1] += r(np.arange(1, n), 1) * .16 * w
    rows = [(tb, 0 * tb, -.004 + 0 * tb), (tb, .46 + 0 * tb, .62 * lift(tb)), (tb, notch * (1 + .10 * r(np.arange(n + 1), 2)), .86 * lift(tb)),
            (tb, notch * (1 + .10 * r(np.arange(n + 1), 2)), .86 * lift(tb) - .007), (tc + r(np.arange(n), 3) * .22 * w, 1 + .16 * r(np.arange(n), 4), lift(tc) * (1 + .3 * r(np.arange(n), 5)))]
    T, K, H = (np.concatenate(x) for x in zip(*rows))
    s = root(T) + (edge(T) - root(T)) * K
    i = np.clip(np.interp(s, line.arc, np.arange(len(line.arc))), 0, len(line.arc) - 1)
    at = lambda A: np.stack([np.interp(i, np.arange(len(A)), A[:, k]) for k in range(3)], 1)
    q = np.radians(T)
    P, N = skin.cast(at(line.C), np.sin(q)[:, None] * [1.0, 0, 0] + np.cos(q)[:, None] * unit(at(line.U)))
    mid = (T < 1e-9) | (T > 180 - 1e-9)
    N[mid, 0] = 0
    P[mid, 0] = 0
    V = P + unit(N) * H[:, None]
    u0, v0, u1, v1 = strip
    uv = np.stack([u0 + (u1 - u0) * T / 180, v0 + (v1 - v0) * np.clip(K / 1.09, 0, 1)], 1)
    F, m = [], n + 1
    for j in range(n):
        c = 4 * m + j
        for a, b in ((0, m), (m, 2 * m)):
            F += [[a + j, a + j + 1, b + j + 1], [a + j, b + j + 1, b + j]]
        F += [[2 * m + j, 2 * m + j + 1, c]]
        F += [[3 * m + j, c, 3 * m + j + 1], [j, 3 * m + j, 3 * m + j + 1], [j, 3 * m + j + 1, j + 1]]
    F = np.array(F)
    fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    top = np.tile([1, 1, 1, 1, 1, 0, 0, 0], n).astype(bool)
    if (fn[top] * N[F[top]].mean(1)).sum() < 0:
        F = F[:, ::-1]
    p = Part('mane', V, F, uv=uv, crease=62, tag=tag)
    src = np.argmin(((p.V[:, None] - V[None]) ** 2).sum(-1), 1)
    face = np.zeros(len(p.V))                            # corners of the upper side only
    fn = unit(np.cross(p.V[p.F[:, 1]] - p.V[p.F[:, 0]], p.V[p.F[:, 2]] - p.V[p.F[:, 0]]))
    np.maximum.at(face, p.F.ravel(), np.repeat((fn * N[src][p.F].mean(1)).sum(1) > .2, 3).astype(float))
    p.N = unit(p.N * (1 - soft * face[:, None]) + unit(N)[src] * soft * face[:, None])
    return p, T[src], np.clip(K[src], 0, 1), P[src]


def stamp_feather(res, seed=0, root=.40, tip=.65, dark_tip=0.0, splits=3, outline=((0, .93), (.25, .97), (.62, .97), (.82, .76), (.92, .54), (1, .02))):
    """One feather, root at the top of the image, point at the bottom."""
    h, w = res
    t, x = (np.indices((h, w)) + .5) / np.array([h, w])[:, None, None]
    a = x * 2 - 1
    lim = np.interp(t, *np.array(outline).T)
    d = lim - np.abs(a)
    g = root + (tip - root) * smoothstep(.12, .92, t + .06 * np.abs(a))
    g = g - dark_tip * smoothstep(.70, .98, t)
    f = t - np.abs(a) * .30
    g += .012 * np.sin(f * 131 + 3 * np.sin(f * 23 + seed)) + .012 * np.sin(f * 71 + 2.5 * np.sin(f * 13 + 2 * seed)) + .016 * np.sin(a * 9 + 3 * t + seed)
    g += .05 * smoothstep(.30, .08, d) * smoothstep(.2, .6, t) + .05 * smoothstep(.07, .02, np.abs(a)) * smoothstep(1, .7, t)
    ink = smoothstep(.085, .02, d)
    rng = np.random.default_rng(seed + 3)
    for _ in range(splits):
        t0, sg, ln = rng.uniform(.35, .9), rng.choice([-1, 1]), rng.uniform(.4, .8)
        q = np.abs(a) / np.maximum(lim, .05)
        ink = np.maximum(ink, smoothstep(.013, .003, np.abs(t - t0 - np.abs(a) * .42 + .1)) * (np.sign(a) == sg) * smoothstep(1 - ln, 1, q) * .8)
    return np.clip(g * (1 - ink) + .13 * ink, 0, 1)


def stamp_lock(res, seed=0, root=.34, tip=.66, strands=5, outline=((0, .95), (.3, .97), (.6, .82), (.85, .46), (1, .03))):
    """One lock of hair: long strands that run together at the point."""
    h, w = res
    t, x = (np.indices((h, w)) + .5) / np.array([h, w])[:, None, None]
    a = x * 2 - 1
    lim = np.interp(t, *np.array(outline).T)
    q = a / np.maximum(lim, .03)
    rng = np.random.default_rng(seed + 11)
    g = root + (tip - root) * smoothstep(.10, .95, t)
    ink = smoothstep(.10, .02, (1 - np.abs(q)) * lim)
    pos = np.linspace(-.8, .8, strands) + rng.uniform(-.10, .10, strands)
    for k, p in enumerate(pos):
        c = p + .10 * np.sin(t * 3.0 + rng.uniform(0, 6))
        wd = rng.uniform(.045, .085)
        dd = np.abs(q - c)
        g += (.09 if k % 2 else .05) * smoothstep(.22, .05, np.abs(q - c - .16))
        ink = np.maximum(ink, smoothstep(wd, wd * .3, dd) * smoothstep(rng.uniform(.0, .25), .5, t) * rng.uniform(.35, .75))
    return np.clip(g * (1 - ink) + .15 * ink, 0, 1)


def paint_skirt(shape, n, look, rows=2, notch=.70, seed=0, ink=.15, more=1.5, vary=1.0):
    """Grey map of one ring: rows of pointed feathers, the last one with its points on the points of the sheet.

    look(x) = brightness where a feather comes out below the one before, in its middle and at its point; x runs from the
    nape (0) to the throat (1). The rows above the last one hold `more` times as many feathers.
    """
    h, w = shape
    Y, X = (np.indices((h, w)) + .5) / np.array([h, w])[:, None, None]
    K = Y * 1.09
    G = np.asarray(look(X)[0]) * .80
    q = lambda k, *z: hash01(k, seed, *z) - .5
    for row in reversed(range(rows)):                    # the rows near the head lie over the ones behind
        last = row == rows - 1
        m = n if last else int(round(n * more))
        end = 1.0 if last else (row + 1) / rows - .02
        L = 1.35 / rows + .10
        off = 0 if (rows - 1 - row) % 2 == 0 else .5
        for j in range(-1, m + 1):
            k = 100 * row + j + 5
            c = (j + .5 + off + (q(k, 3) * .22 if not last else (hash01(j, seed, 3) - .5) * .22 * vary)) / m
            e = end + (.16 * vary * (hash01(j, seed, 4) - .5) if last else .12 * q(k, 4))
            wd = (1.20 + .18 * q(k, 6)) / m * .5
            x0, x1 = max(int((c - wd * 1.3) * w), 0), min(int((c + wd * 1.3) * w) + 1, w)
            y0, y1 = max(int((e - L) / 1.09 * h), 0), min(int((e + .09) / 1.09 * h) + 1, h)
            if x1 <= x0 or y1 <= y0:
                continue
            s = (slice(y0, y1), slice(x0, x1))
            t, a = (K[s] - (e - L)) / L, (X[s] - c) / wd
            a = a - q(k, 7) * .35 * np.clip(t, 0, 1) ** 2
            lim = np.interp(t, [0, .35, .60, .76, .90, 1.0], [.86, 1.0, .92, .66, .32, 0])
            d = lim - np.abs(a)
            on = (d > 0) & (t < 1) & (t > (0 if row else -9))
            sh = smoothstep(.34, 0, -d) * smoothstep(.35, .7, t) * smoothstep(1.14, 1.0, t)
            G[s] = np.where(on, G[s], G[s] * (1 - .26 * sh))                                       # soft shade on the feathers behind
            g0, g1, g2 = look(np.clip(X[s], 0, 1))
            f = t - np.abs(a) * .30
            g = g0 + (g1 - g0) * smoothstep(.30, .62, f + .12) + (g2 - g1) * smoothstep(.66, .98, t + .08 * a * a)
            g = g * (1 + .13 * q(k, 8))
            g = g + .008 * np.sin(f * 83 + 3 * np.sin(f * 17 + k)) + .006 * np.sin(f * 47 + 2.5 * np.sin(f * 11 + 2 * k)) + .014 * np.sin(a * 7.5 + 2 * t + k)      # soft, uneven strokes
            g = g + .055 * smoothstep(.34, .10, d) * smoothstep(.45, .85, t)                      # light rim
            g = g - .020 * smoothstep(.035, .010, np.abs(a)) * smoothstep(.35, .5, t) * smoothstep(.85, .6, t)
            line = smoothstep(.10, .035, d * smoothstep(1.02, .90, t) + .03 * smoothstep(.90, 1.02, t)) * smoothstep(.42, .74, t) * (.88 if last else .62 + .3 * hash01(k, 9))
            for m_ in range(3):                                                                   # small splits in the edge
                t0, sg = .52 + .40 * hash01(k, m_, 11), np.sign(hash01(k, m_, 12) - .5)
                line = np.maximum(line, .62 * smoothstep(.022, .005, np.abs(f - t0 + .10)) * (np.sign(a) == sg) * smoothstep(.40, .9, np.abs(a) / np.maximum(lim, .05)) * (hash01(k, m_, 13) > .35))
            g = g * (1 - line) + ink * line
            G[s] = np.where(on, g, G[s])
    return np.clip(G, 0, 1)


def atlas(items, res=1024):
    """Grey map from drawn pieces: (u0, v0, u1, v1) and a function that draws one piece of the given size."""
    A = np.full((res, res), .4)
    for (u0, v0, u1, v1), fn in items:
        x0, x1, y0, y1 = (int(round(k * res)) for k in (u0, u1, v0, v1))
        A[y0:y1, x0:x1] = fn((y1 - y0, x1 - x0))
    A = np.clip(A, 0, 1)
    A = np.where(A <= .0031308, A * 12.92, 1.055 * np.maximum(A, 1e-9) ** (1 / 2.4) - .055)      # the game reads the file as sRGB
    g = np.round(A * 255).astype(np.uint8)
    return np.dstack([g, g, g, np.full_like(g, 255)])


def inner(box, pad=.003):
    """The box without a small margin, so that neighbours in the texture do not bleed in."""
    u0, v0, u1, v1 = box
    return u0 + pad, v0 + pad, u1 - pad, v1 - pad
