"""Saddle, quilted cloth, straps, stirrups and bridle, fitted to the skin of each mount.

Texture columns of the shared saddle map: leather u < .32, velvet .36-.64, gold > .70.
"""
import numpy as np
from .shapes import unit, spline
from .parts import Part, tube, ring
from .fit import Skin, lift

LEATHER, GOLD, VELVET = .18, .85, .50
GRAIN = .60
SIDE = np.array([-1.0, 1, 1])


def both(G):
    """Mirror a grid whose first column lies on the middle line."""
    return np.concatenate([(G[:, 1:] * SIDE)[:, ::-1], G], 1)


def loop(C, r, up, sides=5, u=GOLD, tag=''):
    """Ring-shaped tube through the points C (closed)."""
    C = np.asarray(C, float)
    n = len(C)
    T = unit(np.roll(C, -1, 0) - np.roll(C, 1, 0))
    up = unit(np.broadcast_to(np.asarray(up, float), C.shape))
    B = unit(np.cross(T, up))
    A = np.cross(B, T)
    r = np.broadcast_to(np.asarray(r, float), (n,))
    q = ring(sides, start=np.pi / sides)
    V = (C[:, None] + r[:, None, None] * (q[None, :, :1] * B[:, None] + q[None, :, 1:] * A[:, None])).reshape(-1, 3)
    uv = np.stack([np.tile(u + .02 * np.cos(np.arange(sides)), n), np.repeat(.1 + .8 * np.arange(n) / n, sides)], 1)
    F = []
    for i in range(n):
        for j in range(sides):
            a, b = i * sides + j, i * sides + (j + 1) % sides
            c, d = ((i + 1) % n) * sides + j, ((i + 1) % n) * sides + (j + 1) % sides
            F += [[a, b, d], [a, d, c]]
    return Part('tack', V, outwards(V, F, C), uv=uv, crease=60, tag=tag)


def outwards(V, F, C):
    """Turn the triangles so that they face away from the nearest point of the core line C."""
    F = np.asarray(F, int)
    m = V[F].mean(1)
    near = C[np.argmin(((m[:, None] - np.asarray(C)[None]) ** 2).sum(-1), 1)]
    fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    return F[:, ::-1].copy() if (fn * (m - near)).sum() < 0 else F


def stations(lines, tol, most, sym=False):
    """Indices along equally sampled lines so that straight pieces between them stay within tol."""
    n = len(lines[0])
    keep = {0, n - 1} | ({(n - 1) // 2} if sym else set())
    while len(keep) < most:
        k = sorted(keep)
        worst, at = tol, None
        for a, b in zip(k[:-1], k[1:]):
            if b - a < 2:
                continue
            for Q in lines:
                d = Q[b] - Q[a]
                t = np.clip((Q[a + 1:b] - Q[a]) @ d / max(d @ d, 1e-12), 0, 1)
                e = np.linalg.norm(Q[a + 1:b] - Q[a] - t[:, None] * d, axis=1)
                i = int(np.argmax(e))
                if e[i] > worst:
                    worst, at = e[i], a + 1 + i
        if at is None:
            break
        keep |= {at} | ({n - 1 - at} if sym else set())
    return np.array(sorted(keep))


def grid(nr, nc, V=None, N=None):
    """Two triangles per cell, split along the shorter diagonal; turned towards N."""
    F = []
    for i in range(nr - 1):
        for j in range(nc - 1):
            p, q, r, s = i * nc + j, i * nc + j + 1, (i + 1) * nc + j + 1, (i + 1) * nc + j
            d = V is None or np.linalg.norm(V[p] - V[r]) <= np.linalg.norm(V[q] - V[s])
            F += [[p, q, r], [p, r, s]] if d else [[p, q, s], [q, r, s]]
    F = np.array(F)
    if N is not None:
        fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        if (fn * N[F].mean(1)).sum() < 0:
            F = F[:, ::-1].copy()
    return F


class Fitter:
    def __init__(self, shape, rig, body, anchor):
        self.shape, self.rig, self.a = shape, rig, np.asarray(anchor, float)
        self.halves, self.saddler = body, None
        self.skin = Skin.of(body)

    def cast(self, O, D):
        return self.skin.cast(O, D)

    def middle(self, y):
        """Height of the body's centre at y."""
        z = np.linspace(self.a[2] - .75, self.a[2] + .15, 90)
        out = []
        for k in np.atleast_1d(y):
            i = np.flatnonzero(self.shape(np.stack([np.zeros(90), np.full(90, k), z], 1)) < 0)
            out.append(.5 * (z[i[0]] + z[i[-1]]) if len(i) else self.a[2] - .3)
        return np.array(out)

    def side(self, y, z, off=0.0):
        """Point on the skin at y, z (from the middle outwards), moved out by off."""
        y, z = np.broadcast_arrays(np.asarray(y, float), np.asarray(z, float))
        P, N = self.cast(np.stack([np.zeros(y.size), y.ravel(), z.ravel()], 1), [1, 0, 0])
        return (P + N * np.reshape(np.broadcast_to(off, y.shape), (-1, 1))).reshape(y.shape + (3,)), N.reshape(y.shape + (3,))

    def rigid(self, p, bone):
        p.W = self.rig.one(bone, len(p.V))
        return p

    # ---------------------------------------------------------- straps
    def strap(self, P, N, width, thick=.0055, gap=.0006, u=LEATHER, on=None, rigid=None, tag='strap', tol=.0016, most=26, sym=False):
        """Band with four corners per station. `on` lists what it lies on; None leaves it free.

        On a skin the stations go where the facets below bend, so few of them follow it closely.
        """
        P, N = np.asarray(P, float), unit(np.asarray(N, float))
        w = np.broadcast_to(np.asarray(width, float), (len(P),))
        if on is not None:
            S = spline(np.column_stack([P, w]), 10)
            P, w = S[:, :3], S[:, 3]
            _, P, N, _, _ = on[0].closest(P)
        n = len(P)
        T = unit(np.gradient(P, axis=0))
        N = unit(N - T * (N * T).sum(1, keepdims=True))
        B = np.cross(T, N)
        L, R = P - B * w[:, None] * .5, P + B * w[:, None] * .5
        ML, MR = N, N
        if on is not None:
            _, L, ML, _, _ = on[0].closest(L)
            _, R, MR, _, _ = on[0].closest(R)
            keep = stations([L, R], tol, most, sym)
            L, R, ML, MR = L[keep], R[keep], ML[keep], MR[keep]
            n = len(keep)
            f = np.array([[i, i + 1, n + i + 1] for i in range(n - 1)] + [[i, n + i + 1, n + i] for i in range(n - 1)])
            M = np.concatenate([ML, MR])
            Q = lift(np.concatenate([L, R]) + M * gap, f, M, on, gap, 10)
            L, R = Q[:n], Q[n:]
        V = np.stack([L, R, R + MR * thick, L + ML * thick], 1).reshape(-1, 3)
        arc = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(.5 * (L + R), axis=0), axis=1))])
        uv = np.repeat(np.stack([np.full(n, u), arc / GRAIN], 1), 4, 0)
        across = np.linalg.norm(R - L, axis=1) * .5 / GRAIN
        uv[:, 0] += (np.array([-1, 1, 1.1, -1.1])[None] * across[:, None]).ravel()
        F = []
        for i in range(n - 1):
            for j in range(4):
                a, b = 4 * i + j, 4 * i + (j + 1) % 4
                F += [[a, b, b + 4], [a, b + 4, a + 4]]
        e = 4 * (n - 1)
        F += [[0, 2, 1], [0, 3, 2], [e, e + 1, e + 2], [e, e + 2, e + 3]]
        core = .25 * V.reshape(-1, 4, 3).sum(1)
        p = Part('tack', V, outwards(V, F, spline(core, 3)), uv=uv, crease=50, tag=tag)
        p.W = self.rig.one(rigid, len(p.V)) if rigid else self.skin.weights(p.V)
        return p

    # ---------------------------------------------------------- saddle
    def cloth(self, y0, y1, low, rows=6, cols=6, off=.010, corner=.055, band=.015, u=.6995):
        """Quilted cloth down to the height `low`, with rounded corners, a gold band and a rim that reaches the skin."""
        self.low = low
        ys = np.concatenate([[y0], np.linspace(y0 + band, y1 - band, rows - 1), [y1]])
        zc = self.middle(ys)
        an = np.radians(np.linspace(0, 150, 100))
        G, M = [], []
        for k, y in enumerate(ys):
            P, N = self.cast(np.tile([0, y, zc[k]], (100, 1)), np.stack([np.sin(an), 0 * an, np.cos(an)], 1))
            P[0, 0] = N[0, 0] = 0
            d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
            e = min(y - y0, y1 - y)
            z = low + (corner * (1 - np.sqrt(1 - (1 - e / corner) ** 2)) if e < corner else 0)
            i = np.argmax(P[:, 2] < z)
            end = np.interp(z, P[[i, i - 1], 2], d[[i, i - 1]])
            s = np.append(np.linspace(0, end - band, cols), end)
            f = lambda A: np.stack([np.interp(s, d, A[:, i]) for i in range(3)], 1)
            G.append(f(P))
            M.append(unit(f(N)))
        G, M = both(np.array(G)), both(np.array(M))
        nr, nc = G.shape[:2]
        V, N = (G + M * off).reshape(-1, 3), M.reshape(-1, 3)
        F = grid(nr, nc, V, N)
        V = lift(V, F, N, [self.skin], off - .002)
        self.top = Skin(V, F)       # what the saddle and its flaps lie on
        gi, gj = np.indices((nr, nc)).reshape(2, -1)
        edge = lambda q: (gi[q] == 0) | (gi[q] == nr - 1) | (gj[q] == 0) | (gj[q] == nc - 1)
        gold = edge(F).any(1)
        idx = [(0, j) for j in range(nc)] + [(i, nc - 1) for i in range(1, nr)] + [(nr - 1, j) for j in range(nc - 2, -1, -1)] + [(i, 0) for i in range(nr - 2, 0, -1)]
        k = np.array([i * nc + j for i, j in idx])
        m = len(k)
        low_ = lift(V[k] - N[k] * (off - .0030), np.array([[i, (i + 1) % m, (i + 1) % m] for i in range(m)]), N[k], [self.skin], .0016)
        R = np.vstack([V[k], low_])
        g = np.array([[i, (i + 1) % m, m + (i + 1) % m] for i in range(m)] + [[i, m + (i + 1) % m, m + i] for i in range(m)])
        out = V[k] - V.mean(0)
        fn = np.cross(R[g[:, 1]] - R[g[:, 0]], R[g[:, 2]] - R[g[:, 0]])
        if (fn[:m] * out).sum() < 0:
            g = g[:, ::-1]
        o = len(V)
        FF = np.vstack([F[~gold], F[gold] + o, g + 2 * o])
        VV = np.vstack([V, V, R])
        q = np.stack([.40 + .20 * gi / (nr - 1), .06 + .88 * np.abs(gj - nc // 2) / (nc // 2)], 1)
        uv = np.vstack([q, np.column_stack([np.full(o, u), q[:, 1]]), np.column_stack([np.full(2 * m, u), np.tile(np.linspace(.1, .9, m), 2)])])
        used, inv = np.unique(FF, return_inverse=True)
        c = Part('tack', VV[used], inv.reshape(-1, 3), uv=uv[used], crease=60, tag='cloth')
        c.W = self.skin.weights(c.V)
        return [c]

    def flaps(self, yc, half, z0, height, slant=0.0, off=.0075, thick=.0065, nu=5, nv=5, bone='Spine_02'):
        u, v = np.meshgrid(np.linspace(-1, 1, nu), np.linspace(0, 1, nv))
        r = np.sqrt(np.clip(1 - (np.maximum(v - .62, 0) / .40) ** 2 * .75, 0, 1))
        y = yc + slant * v + u * half * (1 - .10 * v) * r
        z = z0 - height * v + .022 * u ** 2 * v
        P, N = self.side(y, z)
        P, N = P.reshape(-1, 3), N.reshape(-1, 3)
        F = grid(nv, nu, P, N)
        P = P + N * .010
        d, X, _, _, _ = self.top.closest(P)
        P = lift(P, F, N, [self.top, self.skin], [off, .012])
        edge = [i * nu for i in range(nv)] + [(nv - 1) * nu + j for j in range(1, nu)] + [i * nu + nu - 1 for i in range(nv - 2, -1, -1)] + list(range(nu - 2, 0, -1))
        o, m = len(P), len(edge)
        # the inside has the same outline and a coarse grid of its own
        B = lift(P - N * thick, F, N, [self.top, self.skin], .0006)
        V = np.vstack([P, B])
        G = np.array([[a, b, o + b] for a, b in zip(edge, edge[1:] + edge[:1])] + [[a, o + b, o + a] for a, b in zip(edge, edge[1:] + edge[:1])])
        fn = np.cross(V[G[:, 1]] - V[G[:, 0]], V[G[:, 2]] - V[G[:, 0]])
        if (fn * (V[G].mean(1) - P.mean(0))).sum() < 0:
            G = G[:, ::-1]
        G = np.vstack([G, F[:, ::-1] + o])
        F = np.vstack([F, G])
        uv = np.stack([.06 + .24 * (V[:, 1] - V[:, 1].min()) / np.ptp(V[:, 1]), (V[:, 2] - V[:, 2].min()) / np.ptp(V[:, 1]) * .24], 1)
        p = self.rigid(Part('tack', V, F, uv=uv, crease=48, tag='flap'), bone)
        top = F[:len(F) - len(G)]
        self.flap = Skin(np.vstack([P, P * SIDE]), np.vstack([top, top[:, ::-1] + o]))       # both sides
        q = p.mirrored(self.rig.twin)
        q.uv = p.uv.copy()
        return [p, q]

    def seat(self, rows, skirt=.170, bone='Spine_02', rim=(1, -2)):
        """rows: (forward of the anchor, height above it, half width, drop at the edge)."""
        a = self.a
        G, W = [], []

        def arc(y, th):
            """The cloth at y under the angles th from the vertical."""
            t = np.radians(th)
            return self.top.cast(np.tile([0, y, self.middle(y)[0]], (len(t), 1)), np.stack([np.sin(t), 0 * t, np.cos(t)], 1))
        th = np.linspace(0, 80, 81)
        for j, (dy, dz, w, drop) in enumerate(rows):
            y, z0 = a[1] + dy, a[2] + dz
            q, n = arc(y, th)
            i = np.argmax(q[:, 2] < min(a[2] - skirt, q[50, 2]))        # lower edge of the skirt
            top = np.array([[0, y, z0], [.42 * w, y, z0 - .05 * drop], [.78 * w, y, z0 - .36 * drop], [w, y, z0 - drop]])
            s = np.array([q[i - 9] + n[i - 9] * .022, q[i] + n[i] * .009])
            m = .5 * (top[3] + s[0]) + unit(n[i - 14]) * .010
            G.append(np.vstack([top, m, s]))
            W.append(np.vstack([np.tile([0, 0, 1.0], (4, 1)), n[[i - 14, i - 9, i]]]))
            W[-1][3] = unit(n[i - 14] + [0, 0, .5])
            if j in (0, len(rows) - 1):                                 # front and back run down onto the cloth
                back = 1 if j else -1
                k = np.array([0, .18, .35, .52, .70, .86, 1.0])
                e = [arc(y + back * (.020 - .010 * u), [u * th[i]]) for u in k]
                e = [np.concatenate([o[h] for o in e]) for h in (0, 1)]
                G.insert(0 if back < 0 else len(G), e[0] + e[1] * .0045)
                W.insert(0 if back < 0 else len(W), e[1])
        G, W = both(np.array(G)), both(np.array(W))
        nr, nc = G.shape[:2]
        V, W = G.reshape(-1, 3), W.reshape(-1, 3)
        F = grid(nr, nc, V, np.tile([0.0, 0, 1], (len(V), 1)) + V * [2, 0, 0])
        V = lift(V, F, W, [self.top, self.flap], [.003, .0110], 12)     # the skirt covers the upper end of flap and leather
        G = V.reshape(G.shape)
        uv = np.stack([np.tile(np.interp(np.abs(np.arange(nc) - nc // 2), [0, nc // 2], [.06, .30]), nr), np.repeat(np.linspace(.1, .34, nr), nc)], 1)
        out = [self.rigid(Part('tack', V, F, uv=uv, crease=55, tag='seat'), bone)]
        for e, r, t in ((rim[0] + 1, .0105, -.004), (nr - 1 + rim[1], .0100, .004)):
            C = G[e, nc // 2 - 4:nc // 2 + 5] + [0, t, .004]
            C[[0, -1]] = C[[1, -2]] + (C[[0, -1]] - C[[1, -2]]) * .75
            q = r * np.array([.25, .72, .94, 1, 1, 1, .94, .72, .25])
            out.append(self.rigid(tube('tack', np.column_stack([C, q]), 4, side=(0, 1, 0), uvbox=(GOLD, .1, GOLD + .06, .9), crease=60, tag='rim'), bone))
        return out

    def girth(self, y, width=.052, over=.020, n=9):
        """Strap under the belly; its ends lie on the lower edge of the cloth."""
        zc = self.middle(y)[0]
        ray = lambda a: self.cast(np.tile([0, y, zc], (len(a), 1)), np.stack([np.sin(a), 0 * a, np.cos(a)], 1))
        t = np.radians(np.arange(60, 130))
        a = np.linspace(t[np.argmax(ray(t)[0][:, 2] < self.low + over)], np.pi, n)
        P, N = ray(np.concatenate([a, -a[-2::-1]]))
        return [self.strap(P, N, width, gap=.0012, on=[self.skin, self.top], tag='girth', sym=True, tol=.003)]

    def stirrups(self, sock, y_top, z_top, bone='Spine_02', half=.058, height=.140):
        """Leathers and irons on both sides."""
        s = np.asarray(sock, float)
        z = np.array([z_top, .5 * (z_top + s[2] + height + .06), s[2] + height + .055])
        y = np.linspace(y_top, s[1] + .010, 3)
        P, N = self.side(y, z)
        P = lift(P + N * .02, np.array([[0, 1, 1], [1, 2, 2]]), N, [self.flap, self.top], [.0025, .008])
        eye = s + [-.004, 0, height]
        P, N = np.vstack([P, eye]), np.vstack([N * [1, 0, .3], [1, 0, .15]])
        L = self.strap(P, N, .024, .005, rigid=bone, tag='leather')
        k = np.array([(-1, .06), (-1.04, .30), (-.80, .62), (-.38, .90), (0, 1.0), (.38, .90), (.80, .62), (1.04, .30), (1, .06), (.55, 0), (-.55, 0)])
        C = np.stack([s[0] + k[:, 0] * half, np.full(len(k), s[1]), s[2] - .003 + k[:, 1] * height], 1)
        I = self.rigid(loop(C, np.where(k[:, 1] < .1, .0085, .0075), [0, 1, 0], 4, tag='iron'), bone)
        return self.pair(L) + self.pair(I)

    def pair(self, p):
        q = p.mirrored(self.rig.twin)
        q.uv = p.uv.copy()
        return [p, q]

    def medal(self, p, n, r=.045, up=(0, 0, 1), bone=None):
        """Gold disc with a red stone."""
        p, n = np.asarray(p, float), unit(np.asarray(n, float))
        x = unit(np.asarray(up, float) - (np.asarray(up, float) @ n) * n)   # first corner on top: both halves are alike
        row = lambda h, k: [*(p + n * h), r * k, r * k]
        d = tube('tack', [row(-.004, .85), row(.005, 1.0), row(.011, .72)], 8, side=x, uvbox=(GOLD, .3, GOLD + .05, .6), crease=40, tag='medal')
        g = tube('tack', [row(.010, .42), row(.017, .30), row(.020, 0)], 5, side=x, uvbox=(.485, .47, .515, .53), crease=40, tag='gem')
        for q in (d, g):
            q.W = self.rig.one(bone, len(q.V)) if bone else np.tile(self.skin.weights(p[None]), (len(q.V), 1))
        return [d, g]
