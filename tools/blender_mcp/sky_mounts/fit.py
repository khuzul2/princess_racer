"""Exact distance, rays and skinning on a finished mesh, so that straps and cloth lie on the skin."""
import numpy as np
from .shapes import unit


class Skin:
    def __init__(self, V, F, W=None):
        self.V, self.F, self.W = np.asarray(V, float), np.asarray(F, int), W
        self.T = self.V[self.F]
        n = np.cross(self.T[:, 1] - self.T[:, 0], self.T[:, 2] - self.T[:, 0])
        a = np.linalg.norm(n, axis=1, keepdims=True)
        keep = a[:, 0] > 1e-12
        self.F, self.T, n, a = self.F[keep], self.T[keep], n[keep], a[keep]
        self.n = n / a
        # vertex normals, shared by vertices at the same place
        key = np.unique(np.round(self.V, 5), axis=0, return_inverse=True)[1].ravel()
        N = np.zeros((key.max() + 1, 3))
        for k in range(3):
            np.add.at(N, key[self.F[:, k]], n)
        self.N = unit(N)[key]
        self.c = self.T.mean(1)
        self.r = np.linalg.norm(self.T - self.c[:, None], axis=2).max(1)

    @classmethod
    def of(cls, parts):
        o, V, F, W = 0, [], [], []
        for p in parts:
            V.append(p.V); F.append(p.F + o); W.append(p.W)
            o += len(p.V)
        return cls(np.vstack(V), np.vstack(F), None if any(w is None for w in W) else np.vstack(W))

    def closest(self, P):
        """Signed distance, closest point, smooth normal, triangle and its barycentric weights."""
        P = np.atleast_2d(np.asarray(P, float))
        if len(P) > 600:
            return tuple(np.concatenate(x) for x in zip(*[self.closest(q) for q in np.array_split(P, len(P) // 500 + 1)]))
        # only triangles whose bounding sphere can hold the closest point
        D = np.sqrt(np.maximum((P * P).sum(1)[:, None] + (self.c * self.c).sum(1)[None] - 2 * P @ self.c.T, 0))
        low = D - self.r[None]
        k = max(4, int((low <= D.min(1, keepdims=True) + 1e-6).sum(1).max()))
        c = np.argpartition(low, min(k, len(self.F) - 1), 1)[:, :k]
        A, B, C = (self.T[c][:, :, i] for i in range(3))
        p = P[:, None]
        best, bar = None, None
        # inside the triangle
        e0, e1, w = B - A, C - A, p - A
        d00, d01, d11 = (e0 * e0).sum(-1), (e0 * e1).sum(-1), (e1 * e1).sum(-1)
        d20, d21 = (w * e0).sum(-1), (w * e1).sum(-1)
        q = np.maximum(d00 * d11 - d01 * d01, 1e-24)
        v, u = (d11 * d20 - d01 * d21) / q, (d00 * d21 - d01 * d20) / q
        ok = (v >= 0) & (u >= 0) & (u + v <= 1)
        bar = np.stack([1 - u - v, v, u], -1)
        x = A + e0 * v[..., None] + e1 * u[..., None]
        best = np.where(ok, ((p - x) ** 2).sum(-1), 1e9)
        for i, j in ((0, 1), (1, 2), (2, 0)):
            a, b = self.T[c][:, :, i], self.T[c][:, :, j]
            e = b - a
            t = np.clip(((p - a) * e).sum(-1) / np.maximum((e * e).sum(-1), 1e-24), 0, 1)
            y = a + e * t[..., None]
            d = ((p - y) ** 2).sum(-1)
            s = d < best
            m = np.zeros(bar.shape)
            m[..., i], m[..., j] = 1 - t, t
            best = np.where(s, d, best)
            bar = np.where(s[..., None], m, bar)
            x = np.where(s[..., None], y, x)
        i = np.argmin(best, 1)
        r = np.arange(len(P))
        tie = best <= best[r, i][:, None] + 1e-9
        pn = unit((self.n[c] * tie[..., None]).sum(1))
        X, bar, tri = x[r, i], bar[r, i], c[r, i]
        d = np.sqrt(best[r, i]) * np.where(((P - X) * pn).sum(1) < 0, -1, 1)
        return d, X, unit((self.N[self.F[tri]] * bar[..., None]).sum(1)), tri, bar

    def weights(self, P):
        _, _, _, t, b = self.closest(P)
        return (self.W[self.F[t]] * b[..., None]).sum(1)

    def cast(self, O, D):
        """Last hit of each ray; rays that miss return the closest point of the skin."""
        O, D = np.atleast_2d(np.asarray(O, float)), unit(np.atleast_2d(np.asarray(D, float)))
        O, D = (np.array(a) for a in np.broadcast_arrays(O, D))
        A, e1, e2 = self.T[:, 0], self.T[:, 1] - self.T[:, 0], self.T[:, 2] - self.T[:, 0]
        hit, nor = O.copy(), np.zeros(O.shape)
        for r in range(len(O)):
            h = np.cross(D[r], e2)
            a = (e1 * h).sum(1)
            f = np.where(np.abs(a) > 1e-14, 1 / np.where(np.abs(a) > 1e-14, a, 1), 0)
            s = O[r] - A
            u = f * (s * h).sum(1)
            q = np.cross(s, e1)
            v = f * (q @ D[r])
            t = f * (e2 * q).sum(1)
            ok = (f != 0) & (u >= -1e-6) & (v >= -1e-6) & (u + v <= 1 + 1e-6) & (t > 1e-6)
            if ok.any():
                i = np.flatnonzero(ok)[np.argmax(t[ok])]
                hit[r] = O[r] + D[r] * t[i]
                b = [1 - u[i] - v[i], u[i], v[i]]
                nor[r] = unit((self.N[self.F[i]] * np.array(b)[:, None]).sum(0))
            else:
                _, x, n, _, _ = self.closest(O[r:r + 1])
                hit[r], nor[r] = x[0], n[0]
        return hit, nor


SAMPLES = np.array([[1, 1, 1], [1, 1, 0], [0, 1, 1], [1, 0, 1], [2, 1, 1], [1, 2, 1], [1, 1, 2]], float)
SAMPLES /= SAMPLES.sum(1, keepdims=True)


def lift(V, F, N, skins, gap, it=6):
    """Push the vertices along N until no triangle comes closer than gap to any of the skins."""
    V = np.array(V, float)
    F = np.asarray(F, int)
    for _ in range(it):
        S = np.einsum('sk,fkd->fsd', SAMPLES, V[F]).reshape(-1, 3)
        need = np.full(len(S), 0.0)
        nv = np.zeros(len(V))
        for s, g in zip(skins, np.broadcast_to(gap, len(skins))):
            need = np.maximum(need, g - s.closest(S)[0])
            nv = np.maximum(nv, g - s.closest(V)[0])
        if max(need.max(), nv.max()) < 1e-5:
            break
        need = need.reshape(len(F), -1).max(1)
        for k in range(3):
            np.maximum.at(nv, F[:, k], need)
        V += N * np.maximum(nv, 0)[:, None]
    return V
