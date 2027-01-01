"""Evens out the texture layout. Where the skin folds, between a thigh and the belly or behind a knee, a patch that was unrolled around a limb
squeezes its triangles to slivers, and the painting smears there. Those triangles get room again; the rest of the patch stays as it was unrolled."""
import numpy as np


def _flat(P, F):
    """Every triangle laid flat: two edges as columns."""
    a, b, c = P[F[:, 0]], P[F[:, 1]], P[F[:, 2]]
    e, g = b - a, c - a
    l = np.linalg.norm(e, axis=1)
    x = e / np.maximum(l, 1e-9)[:, None]
    s = (g * x).sum(1)
    D = np.zeros((len(F), 2, 2))
    D[:, 0, 0], D[:, 0, 1], D[:, 1, 1] = np.maximum(l, 1e-7), s, np.maximum(np.linalg.norm(g - s[:, None] * x, axis=1), 1e-7)
    return D


def _sides(x, F):
    return np.stack([x[F[:, 1]] - x[F[:, 0]], x[F[:, 2]] - x[F[:, 0]]], 2)


def stretch(P, F, uv):
    """Picture length per metre of skin: largest and smallest for every triangle, and whether it lies face up."""
    J = _sides(uv, F) @ np.linalg.inv(_flat(P, F))
    s = np.linalg.svd(J, compute_uv=False)
    return s[:, 0], s[:, 1], np.linalg.det(J)


def _lowest(f, x, steps=400, keep=10, tol=1e-6):
    """Small quasi-Newton search (L-BFGS) for the lowest value of f, which returns value and slope."""
    v, g = f(x)
    S, Y = [], []
    for _ in range(steps):
        q, al = g.copy(), []
        for s, y in zip(S[::-1], Y[::-1]):
            al.append((s @ q) / (s @ y))
            q -= al[-1] * y
        if S:
            q *= (S[-1] @ Y[-1]) / (Y[-1] @ Y[-1])
        for s, y, a in zip(S, Y, al[::-1]):
            q += (a - (y @ q) / (s @ y)) * s
        d = -q if S else -g / max(np.abs(g).max(), 1e-12) * .05
        m = d @ g
        if m >= 0:
            S, Y = [], []
            continue
        t = 1.0
        while t > 1e-9:
            w, h = f(x + t * d)
            if np.isfinite(w) and w <= v + 1e-4 * t * m:
                break
            t *= .5
        else:
            break
        s, y = t * d, h - g
        if s @ y > 1e-12 * (y @ y):
            S, Y = (S + [s])[-keep:], (Y + [y])[-keep:]
        x, g, last, v = x + s, h, v, w
        if last - v < tol * abs(v):
            break
    return x


def overlaps(uv, F):
    """How many triangles lie on top of another one of the same patch."""
    T = uv[F]
    Q = np.concatenate([(T * np.array(w)[None, :, None]).sum(1) for w in ((.34, .33, .33), (.8, .1, .1), (.1, .8, .1), (.1, .1, .8))])
    own = np.tile(np.arange(len(F)), 4)
    a, M = T[:, 0], _sides(uv, F)
    d = np.linalg.det(M)
    ok = np.abs(d) > 1e-14
    I = np.linalg.inv(M[ok])
    r = Q[:, None] - a[ok][None]
    u, v = r[..., 0] * I[None, :, 0, 0] + r[..., 1] * I[None, :, 0, 1], r[..., 0] * I[None, :, 1, 0] + r[..., 1] * I[None, :, 1, 1]
    hit = (u > .02) & (v > .02) & (u + v < .98) & (np.flatnonzero(ok)[None] != own[:, None])
    return len(set(own[hit.any(1)]))


def even(P, F, uv, low=.70, high=1.50, hold=.010):
    """New places for the corners of one patch. Each triangle wants the shape it has, with its stretch kept between `low` and `high` times the
    middle of the patch; `hold` ties every corner to its old place. Returns the old places where nothing is squeezed."""
    s1, s2, det = stretch(P, F, uv)
    D = _flat(P, F)
    A = np.abs(np.linalg.det(D)) / 2
    mid = np.sqrt(np.sum(A * s1 * s2) / A.sum())
    if mid < 1e-3 * np.median(s1):                                                  # laid on a line on purpose
        return uv
    turned = np.sign(np.sum(A * np.sign(det)))                                      # most triangles of the patch lie this way up
    if not ((s2 < low * .9 * mid) | (det * turned <= 0)).any():
        return uv
    flip = np.array([1.0, turned])
    x0 = uv * flip
    U, S, Vt = np.linalg.svd(_sides(x0, F) @ np.linalg.inv(D))
    bad = np.linalg.det(_sides(x0, F)) <= 0
    S = np.clip(S, low * mid, high * mid)
    S[bad] = mid
    Vt[:, 1] *= np.sign(np.linalg.det(Vt))[:, None]
    G = np.linalg.inv((S[:, :, None] * Vt) @ D)                                     # back from the wanted shape
    w = .3 + .7 * A / A.mean()
    w /= w.sum()
    step = np.sqrt(A.mean()) * mid
    n = len(uv)

    def cost(eps):
        def f(z):
            x = z.reshape(n, 2) * step
            J = _sides(x, F) @ G
            d = J[:, 0, 0] * J[:, 1, 1] - J[:, 0, 1] * J[:, 1, 0]
            C = np.stack([np.stack([J[:, 1, 1], -J[:, 1, 0]], 1), np.stack([-J[:, 0, 1], J[:, 0, 0]], 1)], 1)
            r = np.sqrt(eps * eps + d * d)
            k, dk = .5 * (d + r), .5 * (1 + d / r)
            top = (J * J).sum((1, 2)) + 1 + d * d
            v = (w * top / k).sum()
            H = (w / k)[:, None, None] * (2 * J + (2 * d)[:, None, None] * C) - (w * top * dk / (k * k))[:, None, None] * C
            H = H @ np.swapaxes(G, 1, 2)
            g = np.zeros((n, 2))
            np.add.at(g, F[:, 1], H[:, :, 0])
            np.add.at(g, F[:, 2], H[:, :, 1])
            np.add.at(g, F[:, 0], -H.sum(2))
            o = (x - x0) / step
            return v + hold * (o * o).sum() / n, (g * step + 2 * hold * o / n).ravel()
        return f
    z = (x0 / step).ravel()
    for eps in (1.0, .3, .1, .03, .01, .001):
        z = _lowest(cost(eps), z)
    return z.reshape(n, 2) * step * flip


def even_all(P, F, uv, lab, log=None):
    """All patches of a body, one by one. A patch that would come to lie on itself is tied more firmly, or stays as it was."""
    out = uv.copy()
    of = lab[F[:, 0]]
    for i in np.unique(of):
        T = F[of == i]
        v, f = np.unique(T, return_inverse=True)
        f = f.reshape(-1, 3)
        was = overlaps(uv[v], f)
        for hold in (.010, .05, .25, 1.0):
            new = even(P[v], f, uv[v], hold=hold)
            if (stretch(P[v], f, new)[2] * np.sign(np.sum(stretch(P[v], f, new)[2])) > 0).all() and overlaps(new, f) <= was:
                out[v] = new
                break
        if log is not None:
            a, b = stretch(P[v], f, uv[v]), stretch(P[v], f, out[v])
            log.append((int(i), len(f), was, overlaps(out[v], f), float(a[1].min()), float(b[1].min()), np.ptp(uv[v], axis=0).round(3).tolist(), np.ptp(out[v], axis=0).round(3).tolist()))
    return out
