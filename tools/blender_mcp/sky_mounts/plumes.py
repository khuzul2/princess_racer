"""Neck ruffs, crests and tail tufts: closed feathers and locks with a painted grey map.

The game colours them from root to tip by the red channel: .14 ink, .18 root, .62 tip, brighter = light.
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


def collar(skin, centre, up, side, back, count, length, boxes, lift, phase=0.0, notch=.62, width=1.12, mat='mane', tag='ruff', seed=0, body=None):
    """Closed ring of overlapping feathers around the neck.

    centre(t), up(t), side(t): cross-section at the angle t (0 = nape, 180 = throat); back(t): direction of growth.
    length(t) in metres; lift(t) = height of the point above the skin.
    """
    parts = []
    for i in range(count):
        t = 360 * (i + .5 + phase) / count
        t = (t + 180) % 360 - 180
        if t < -1e-6 and abs(abs(t) - 180) > 1e-6:
            continue                       # left side is mirrored
        L = length(abs(t)) * (1 + .10 * (hash01(i, seed) - .5))
        half = 180 / count * width
        q = np.radians([t - half, t, t + half])
        d = [unit(side(t) * np.sin(a) + up(t) * np.cos(a)) for a in q]
        c, g = centre(abs(t)), unit(back(abs(t)))
        s = np.array([0, notch * .55, notch, .90, 1.0]) * L
        O = c + g * s[:, None]
        rows = [skin.cast(O, np.tile(k, (5, 1))) for k in d]
        yield t, L, rows, i


def ring_feather(rows, L, lift, box, h=.006, roll=0.0, mat='mane', tag='ruff'):
    """Closed feather from three lines on the skin (left, shaft, right), five stations each."""
    (A, NA), (M, NM), (B, NB) = rows
    up = lift * np.array([-.10, .30, .55, .92, 1.0])
    f = lambda P, N, k: P + N * k[:, None]
    m = f(M, NM, up + h * np.array([.5, 1, 1, .7, 0]))
    e = up - h * np.array([1.2, 1, 1, .6, 0]) + 0 * L
    a, b = f(A, NA, e), f(B, NB, e)
    a[3], b[3] = m[3] + (a[3] - m[3]) * .58, m[3] + (b[3] - m[3]) * .58
    V = [a[0], m[0], b[0], a[2], m[1], b[2], a[3], b[3], m[4]]
    u0, v0, u1, v1 = box
    um, v = .5 * (u0 + u1), lambda k: v0 + (v1 - v0) * k
    uv = [[u0, v(0)], [um, v(0)], [u1, v(0)], [u0, v(.62)], [um, v(.42)], [u1, v(.62)], [um + (u0 - um) * .58, v(.90)], [um + (u1 - um) * .58, v(.90)], [um, v(1)]]
    top = [[0, 1, 4], [0, 4, 3], [1, 2, 4], [2, 5, 4], [3, 4, 6], [4, 5, 7], [4, 7, 8], [4, 8, 6]]
    low = [[0, 3, 5], [0, 5, 2], [3, 6, 7], [3, 7, 5], [6, 8, 7], [0, 2, 1]]
    F = np.array([[x, z, y] for x, y, z in top] + [[x, z, y] for x, y, z in low])
    return outward(Part(mat, np.array(V), F, uv=np.array(uv), crease=75, tag=tag))


# ---------------------------------------------------------------- grey map
def stamp_feather(res, seed=0, root=.24, tip=.60, dark_tip=0.0, splits=3):
    """One feather, root at the top of the image, point at the bottom."""
    h, w = res
    t, x = (np.indices((h, w)) + .5) / np.array([h, w])[:, None, None]
    a = x * 2 - 1
    lim = np.interp(t, [0, .25, .62, .82, .92, 1.0], [.93, .97, .97, .76, .54, .02])
    d = lim - np.abs(a)
    g = root + (tip - root) * smoothstep(.12, .92, t + .06 * np.abs(a))
    g = g - dark_tip * smoothstep(.70, .98, t)
    g += .035 * np.sin((t * 1.0 - np.abs(a) * .42) * 2 * np.pi * 26 + seed)
    g += .06 * smoothstep(.55, .05, np.abs(a)) * smoothstep(.1, .5, t) + .10 * smoothstep(.05, .015, np.abs(a)) * smoothstep(1, .85, t)
    ink = smoothstep(.085, .02, d)
    rng = np.random.default_rng(seed + 3)
    for _ in range(splits):
        t0, sg, ln = rng.uniform(.35, .9), rng.choice([-1, 1]), rng.uniform(.4, .8)
        q = np.abs(a) / np.maximum(lim, .05)
        ink = np.maximum(ink, smoothstep(.013, .003, np.abs(t - t0 - np.abs(a) * .42 + .1)) * (np.sign(a) == sg) * smoothstep(1 - ln, 1, q) * .8)
    return np.clip(g * (1 - ink) + .13 * ink, 0, 1)


def stamp_lock(res, seed=0, root=.22, tip=.64, strands=5):
    """One lock of hair: long strands that run together at the point."""
    h, w = res
    t, x = (np.indices((h, w)) + .5) / np.array([h, w])[:, None, None]
    a = x * 2 - 1
    lim = np.interp(t, [0, .3, .6, .85, 1.0], [.95, .97, .82, .46, .03])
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


def atlas(stamps, cols=4, rows=2, res=(1024, 1024)):
    """Grey map from drawn stamps; returns the image and one texture box per stamp."""
    H, W = res
    A = np.full((H, W), .4)
    ch, cw = H // rows, W // cols
    boxes = []
    for i, fn in enumerate(stamps):
        r, c = divmod(i, cols)
        A[r * ch:(r + 1) * ch, c * cw:(c + 1) * cw] = fn((ch, cw))
        boxes.append(box(i, cols, rows))
    g = np.round(np.clip(A, 0, 1) * 255).astype(np.uint8)
    return np.dstack([g, g, g, np.full_like(g, 255)])


def box(i, cols=4, rows=2, pad=.012):
    r, c = divmod(i, cols)
    return ((c + pad) / cols, (r + pad * .5) / rows, (c + 1 - pad) / cols, (r + 1 - pad * .5) / rows)
