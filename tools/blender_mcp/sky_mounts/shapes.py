"""Signed-distance shapes: ellipsoids and lofts that blend into one smooth body.

Blender axes in metres: +X right, +Y forward (where the mount looks), +Z up.
A `Shape` is an ordered list of parts. It can be evaluated at any point (for
projection and exact smooth normals) or on a grid (for the first mesh).
"""
import numpy as np


def smin(a, b, k):
    if k <= 0:
        return np.minimum(a, b)
    h = np.maximum(k - np.abs(a - b), 0.0) / k
    return np.minimum(a, b) - h * h * k * 0.25


def smax(a, b, k):
    return -smin(-a, -b, k)


def unit(v):
    v = np.asarray(v, float)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def rot(axis, deg):
    a = np.radians(deg)
    x, y, z = unit(axis)
    c, s, t = np.cos(a), np.sin(a), 1 - np.cos(a)
    return np.array([[t*x*x+c, t*x*y-s*z, t*x*z+s*y], [t*x*y+s*z, t*y*y+c, t*y*z-s*x], [t*x*z-s*y, t*y*z+s*x, t*z*z+c]])


def spline(P, n):
    """Centripetal Catmull-Rom through the rows of P, n samples per span (end point included)."""
    P = np.asarray(P, float)
    if len(P) == 2:
        t = np.linspace(0, 1, n + 1)[:, None]
        return P[0] * (1 - t) + P[1] * t
    Q = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]])
    out = []
    for i in range(1, len(Q) - 2):
        p0, p1, p2, p3 = Q[i-1], Q[i], Q[i+1], Q[i+2]
        d = [max(np.linalg.norm(b[:3] - a[:3]), 1e-6) ** 0.5 for a, b in ((p0, p1), (p1, p2), (p2, p3))]
        t0, t1, t2, t3 = 0, d[0], d[0] + d[1], d[0] + d[1] + d[2]
        t = np.linspace(t1, t2, n, endpoint=False)[:, None]
        A1 = (t1-t)/(t1-t0)*p0 + (t-t0)/(t1-t0)*p1
        A2 = (t2-t)/(t2-t1)*p1 + (t-t1)/(t2-t1)*p2
        A3 = (t3-t)/(t3-t2)*p2 + (t-t2)/(t3-t2)*p3
        B1 = (t2-t)/(t2-t0)*A1 + (t-t0)/(t2-t0)*A2
        B2 = (t3-t)/(t3-t1)*A2 + (t-t1)/(t3-t1)*A3
        out.append((t2-t)/(t2-t1)*B1 + (t-t1)/(t2-t1)*B2)
    out.append(P[-1:])
    return np.vstack(out)


class Ellipsoid:
    def __init__(self, c, r, R=None):
        self.c = np.asarray(c, float)
        self.r = np.asarray(r, float) * np.ones(3)
        self.R = np.eye(3) if R is None else np.asarray(R, float)  # columns = own axes in world space

    def bounds(self):
        e = np.sqrt(((self.R * self.r) ** 2).sum(1))
        return self.c - e, self.c + e

    def dist(self, P):
        q = (P - self.c) @ self.R
        k1 = np.sqrt(((q / self.r) ** 2).sum(-1))
        k2 = np.sqrt(((q / self.r ** 2) ** 2).sum(-1))
        d = k1 * (k1 - 1.0) / np.maximum(k2, 1e-6)
        return np.where(k1 < 0.3, (k1 - 1.0) * self.r.min(), d)


class Loft:
    """A tube along a curved line. Rows: x, y, z, half width, height above, height below (metres).

    `side` is the direction of the half width; it stays roughly constant along the line.
    `cap` = rounded length beyond the first and the last row. `power` 2 is an ellipse, more is boxier.
    """
    def __init__(self, rows, side=(1, 0, 0), cap=None, power=2.0, n=10):
        rows = np.asarray(rows, float)
        if rows.shape[1] == 4:
            rows = np.hstack([rows, rows[:, 3:4], rows[:, 3:4]])
        elif rows.shape[1] == 5:
            rows = np.hstack([rows, rows[:, 4:5]])
        S = spline(rows, n)
        S[:, 3:] = np.maximum(S[:, 3:], 1e-3)
        self.C, self.rad = S[:, :3], S[:, 3:]
        T = np.gradient(self.C, axis=0)
        self.T = unit(T)
        s = np.asarray(side, float) * np.ones((len(S), 3))
        s = s - (s * self.T).sum(1, keepdims=True) * self.T
        self.S = unit(s)
        self.U = np.cross(self.S, self.T)
        self.p = power
        r0, r1 = self.rad[0], self.rad[-1]
        self.cap = (r0.min(), r1.min()) if cap is None else cap
        d = np.linalg.norm(np.diff(self.C, axis=0), axis=1)
        self.arc = np.concatenate([[0], np.cumsum(d)])

    def bounds(self):
        m = self.rad.max(1)[:, None]
        lo, hi = (self.C - m).min(0), (self.C + m).max(0)
        c = max(self.cap)
        return lo - c, hi + c

    def locate(self, P):
        """Place on the line whose cross-section plane holds each point: segment index and fraction.

        Planes (instead of nearest points) keep the surface smooth on the outside of a bend.
        """
        n = len(P)
        m = len(self.C)
        near = np.empty(n, int)
        c2 = (self.C * self.C).sum(1)
        for a in range(0, n, 100000):
            q = P[a:a+100000]
            near[a:a+100000] = np.argmin(c2 - 2 * (q @ self.C.T), 1)
        idx = np.clip(near, 0, m - 2)
        fr = np.zeros(n)
        best = np.full(n, 9.0)
        g = lambda i: ((P - self.C[i]) * self.T[i]).sum(1)
        cache = {}
        for o in (-2, -1, 0, 1, 2, 3):
            cache[o] = g(np.clip(near + o, 0, m - 1))
        for o in (-2, -1, 0, 1, 2):
            i = near + o
            ok = (i >= 0) & (i <= m - 2)
            g0, g1 = cache[o], cache[o + 1]
            hit = ok & (g0 >= 0) & (g1 < 0)
            c = abs(o + 0.5)
            use = hit & (c < best)
            idx[use] = i[use]
            fr[use] = (g0 / np.where(hit, g0 - g1, 1.0))[use]
            best[use] = c
        miss = best > 8
        first = miss & (near <= 1) & (g(np.zeros(n, int)) < 0)
        last = miss & (near >= m - 2) & (g(np.full(n, m - 1)) >= 0)
        idx[first], fr[first] = 0, 0.0
        idx[last], fr[last] = m - 2, 1.0
        rest = miss & ~first & ~last
        fr[rest] = np.where(near[rest] >= m - 1, 1.0, 0.0)
        return idx, fr

    def local(self, P):
        i, t = self.locate(P)
        t = t[:, None]
        L = lambda A: A[i] * (1 - t) + A[i + 1] * t
        C, T, S, U, R = L(self.C), unit(L(self.T)), unit(L(self.S)), unit(L(self.U)), L(self.rad)
        q = P - C
        arc = self.arc[i] * (1 - t[:, 0]) + self.arc[i + 1] * t[:, 0]
        return (q * S).sum(1), (q * U).sum(1), (q * T).sum(1), R, arc, i + t[:, 0]

    def dist(self, P):
        a, b, c, R, arc, _ = self.local(P)
        A = R[:, 0]
        B = np.where(b >= 0, R[:, 1], R[:, 2])
        p = self.p
        u, v = np.abs(a) / A, np.abs(b) / B
        s = u ** p + v ** p
        m = s ** (1 / p)
        g = np.sqrt((u ** (p - 1) / A) ** 2 + (v ** (p - 1) / B) ** 2) * np.maximum(m, 1e-6) ** (1 - p)
        end0, end1 = arc <= 1e-9, arc >= self.arc[-1] - 1e-9
        cc = np.where(end0, c / max(self.cap[0], 1e-4), np.where(end1, c / max(self.cap[1], 1e-4), 0.0))
        C2 = np.where(end0, max(self.cap[0], 1e-4), max(self.cap[1], 1e-4))
        k = np.sqrt(m * m + cc * cc)
        gk = np.sqrt((m * g) ** 2 + (cc / C2) ** 2) / np.maximum(k, 1e-6)
        d = (k - 1) / np.maximum(gk, 1e-3)
        lim = np.minimum(A, B)
        return np.where(k < 0.35, (k - 1) * lim, d)


class Half:
    """Everything on one side of a plane (use with 'cut')."""
    def __init__(self, p, n, lo, hi):
        self.p, self.n, self.lo, self.hi = np.asarray(p, float), unit(n), np.asarray(lo, float), np.asarray(hi, float)

    def bounds(self):
        return self.lo, self.hi

    def dist(self, P):
        return (P - self.p) @ self.n


class Shape:
    def __init__(self, default_k=0.03):
        self.parts = []  # (op, prim, k)
        self.k = default_k

    def add(self, prim, k=None, mirror=False):
        self.parts.append(('add', prim, self.k if k is None else k))
        return self

    def cut(self, prim, k=0.01):
        self.parts.append(('cut', prim, k))
        return self

    def dent(self, prim, depth, k=0.02):
        """Push the surface in by at most `depth` around prim."""
        self.parts.append(('dent', prim, (depth, k)))
        return self

    def bounds(self):
        b = [p.bounds() for o, p, _ in self.parts if o == 'add']
        return np.min([x[0] for x in b], 0), np.max([x[1] for x in b], 0)

    def _apply(self, D, P, op, prim, k):
        d = prim.dist(P)
        if op == 'add':
            return smin(D, d, k)
        if op == 'cut':
            return smax(D, -d, k)
        depth, kk = k
        w = np.clip(0.5 - d / (2 * kk), 0, 1)
        return D + depth * w * w * (3 - 2 * w)

    def __call__(self, P):
        P = np.array(np.atleast_2d(P), float)
        P[:, 0] = np.abs(P[:, 0])  # only the +X half is described
        D = np.full(len(P), 1e3)
        for op, prim, k in self.parts:
            lo, hi = prim.bounds()
            m = (max(k) if isinstance(k, tuple) else k) + 0.05
            s = np.all((P >= lo - m) & (P <= hi + m), 1)
            if op == 'add':
                far = D > 5  # keep a usable distance outside of every box
                s = s | far
            if s.any():
                D[s] = self._apply(D[s], P[s], op, prim, k)
        return D

    def normal(self, P, h=0.003):
        P = np.atleast_2d(np.asarray(P, float))
        g = np.zeros_like(P)
        for e in ((1, -1, -1), (-1, -1, 1), (-1, 1, -1), (1, 1, 1)):
            e = np.array(e, float)
            g += self(P + e * h)[:, None] * e
        return unit(g)

    def project(self, P, it=6, plane_x=None):
        """Move points onto the surface; points flagged in plane_x keep x = 0."""
        P = np.array(P, float)
        for _ in range(it):
            d = self(P)
            n = self.normal(P)
            if plane_x is not None:
                n[plane_x, 0] = 0
                n = unit(n)
            P -= np.clip(d, -0.03, 0.03)[:, None] * n
            if plane_x is not None:
                P[plane_x, 0] = 0
        return P

    def grid(self, h, half=True, pad=0.03):
        lo, hi = self.bounds()
        lo, hi = lo - pad, hi + pad
        ax = []
        for a in range(3):
            if a == 0 and half:
                ax.append(np.arange(-0.5 * h, hi[0] + h, h))
            else:
                ax.append(np.arange(lo[a], hi[a] + h, h))
        D = np.full([len(a) for a in ax], 1e3, np.float32)
        for op, prim, k in self.parts:
            plo, phi = prim.bounds()
            m = (max(k) if isinstance(k, tuple) else k) + 2 * h
            sl = [slice(np.searchsorted(ax[a], plo[a] - m), np.searchsorted(ax[a], phi[a] + m)) for a in range(3)]
            G = np.stack(np.meshgrid(*[ax[a][sl[a]] for a in range(3)], indexing='ij'), -1)
            if G.size == 0:
                continue
            sub = D[tuple(sl)]
            D[tuple(sl)] = self._apply(sub.ravel(), G.reshape(-1, 3), op, prim, k).reshape(sub.shape)
        return ax, D


def surface_nets(ax, D):
    """Quads split into triangles, one vertex per cell that the surface crosses."""
    S = D < 0
    nx, ny, nz = D.shape
    c = [(i, j, k) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
    cnt = sum(S[i:nx-1+i, j:ny-1+j, k:nz-1+k].astype(np.int8) for i, j, k in c)
    act = (cnt > 0) & (cnt < 8)
    ids = np.full(act.shape, -1, int)
    I = np.argwhere(act)
    ids[act] = np.arange(len(I))
    acc = np.zeros((len(I), 3))
    w = np.zeros(len(I))
    for a, b in [(p, q) for p in c for q in c if sum(abs(x-y) for x, y in zip(p, q)) == 1 and p < q]:
        va = D[I[:, 0]+a[0], I[:, 1]+a[1], I[:, 2]+a[2]]
        vb = D[I[:, 0]+b[0], I[:, 1]+b[1], I[:, 2]+b[2]]
        m = (va < 0) != (vb < 0)
        t = va[m] / (va[m] - vb[m])
        pa, pb = np.array(a, float), np.array(b, float)
        acc[m] += pa + (pb - pa) * t[:, None]
        w[m] += 1
    P = I + acc / w[:, None]
    h = [ax[a][1] - ax[a][0] for a in range(3)]
    V = np.stack([ax[a][0] + P[:, a] * h[a] for a in range(3)], 1)
    F = []
    # x edges
    for axis in range(3):
        o = [0, 1, 2]
        o.remove(axis)
        n = [nx, ny, nz]
        sl0 = [slice(None)] * 3
        sl1 = [slice(None)] * 3
        sl0[axis] = slice(0, n[axis]-1)
        sl1[axis] = slice(1, n[axis])
        A, B = S[tuple(sl0)], S[tuple(sl1)]
        E = np.argwhere(A != B)
        ok = (E[:, o[0]] > 0) & (E[:, o[1]] > 0) & (E[:, o[0]] < n[o[0]]-1) & (E[:, o[1]] < n[o[1]]-1)
        E = E[ok]
        flip = A[E[:, 0], E[:, 1], E[:, 2]]
        q = []
        for du, dv in ((-1, -1), (0, -1), (0, 0), (-1, 0)):
            e = E.copy()
            e[:, o[0]] += du
            e[:, o[1]] += dv
            q.append(ids[e[:, 0], e[:, 1], e[:, 2]])
        q = np.stack(q, 1)
        if axis == 1:
            flip = ~flip
        q[~flip] = q[~flip][:, ::-1]
        F += [q[:, [0, 1, 2]], q[:, [0, 2, 3]]]
    F = np.concatenate(F)
    return V, F[(F >= 0).all(1)]
