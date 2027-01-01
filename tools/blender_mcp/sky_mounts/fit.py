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
        # edges at the rim of an open surface, by the corner they lie opposite to
        e = np.sort(key[self.F][:, [[1, 2], [2, 0], [0, 1]]], 2)
        _, i, c = np.unique(e.reshape(-1, 2), axis=0, return_inverse=True, return_counts=True)
        self.rim = (c[i.ravel()] == 1).reshape(-1, 3)
        end = np.zeros(key.max() + 1, bool)
        end[e[self.rim]] = True
        self.end = end[key[self.F]]                      # corners that lie on the rim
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

    def height(self, P):
        """Signed distance; beside the rim of an open surface there is no inside."""
        d, _, _, t, b = self.closest(P)
        b = b < 1e-6
        beside = (self.rim[t] & b).any(1) | (self.end[t] & ~b & (b.sum(1) == 2)[:, None]).any(1)
        return np.where(beside, np.abs(d), d)

    def soon(self, P, far):
        """Like `closest` for points within `far`, by Blender's search tree and many times faster. Returns height, closest point and triangle; the triangle is -1 where the skin is farther away."""
        import bpy                                       # brings mathutils along
        from mathutils.bvhtree import BVHTree
        if not hasattr(self, 'tree'):
            self.tree = BVHTree.FromPolygons(self.V.tolist(), self.F.tolist(), all_triangles=True)
            # the face on the other side of every edge, by the corner the edge lies opposite to
            key = np.unique(np.round(self.V, 5), axis=0, return_inverse=True)[1].ravel()
            e = np.sort(key[self.F][:, [[1, 2], [2, 0], [0, 1]]], 2).reshape(-1, 2)
            i = np.unique(e, axis=0, return_inverse=True)[1].ravel()
            o = np.argsort(i, kind='stable')
            same = np.flatnonzero(i[o][1:] == i[o][:-1])
            self.next = np.arange(len(e)) // 3
            self.next[o[same]], self.next[o[same + 1]] = o[same + 1] // 3, o[same] // 3
            self.next = self.next.reshape(-1, 3)
        P = np.atleast_2d(np.asarray(P, float))
        t = np.array([-1 if j is None else j for _, _, j, _ in map(lambda p: self.tree.find_nearest(p, far), P.tolist())], int)
        m = np.flatnonzero(t >= 0)
        h, X = np.full(len(P), float(far)), P.copy()
        if not len(m):
            return h, X, t
        p, f = P[m], t[m]
        A, B, C = (self.T[f][:, i] for i in range(3))
        e0, e1, w = B - A, C - A, p - A
        d00, d01, d11, d20, d21 = (e0 * e0).sum(-1), (e0 * e1).sum(-1), (e1 * e1).sum(-1), (w * e0).sum(-1), (w * e1).sum(-1)
        q = np.maximum(d00 * d11 - d01 * d01, 1e-24)
        v, u = (d11 * d20 - d01 * d21) / q, (d00 * d21 - d01 * d20) / q
        bar = np.stack([1 - u - v, v, u], -1)
        best = np.where((bar >= 0).all(1), ((p - (bar[..., None] * self.T[f]).sum(1)) ** 2).sum(-1), 1e9)
        for i, j in ((0, 1), (1, 2), (2, 0)):
            a, b = self.T[f][:, i], self.T[f][:, j]
            s = np.clip(((p - a) * (b - a)).sum(-1) / np.maximum(((b - a) ** 2).sum(-1), 1e-24), 0, 1)
            d = ((p - a - (b - a) * s[:, None]) ** 2).sum(-1)
            n = np.zeros(bar.shape)
            n[:, i], n[:, j] = 1 - s, s
            bar, best = np.where((d < best)[:, None], n, bar), np.minimum(best, d)
        x = (bar[..., None] * self.T[f]).sum(1)
        zero = bar < 1e-6
        k = zero.argmax(1)
        side = np.where((zero.sum(1) == 1)[:, None], self.n[f] + self.n[self.next[f, k]], np.where((zero.sum(1) == 2)[:, None], self.N[self.F[f, bar.argmax(1)]], self.n[f]))
        d = np.sqrt(best)
        beside = (self.rim[f] & zero).any(1) | (self.end[f] & ~zero & (zero.sum(1) == 2)[:, None]).any(1)
        h[m], X[m] = np.where(~beside & (((p - x) * side).sum(1) < 0), -d, d), x
        return h, X, t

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


SAMPLES = np.array([[i, j, 6 - i - j] for i in range(7) for j in range(7 - i)], float) / 6


def lift(V, F, N, skins, gap, it=6):
    """Push the vertices along N until no triangle comes closer than gap to any of the skins."""
    V = np.array(V, float)
    F = np.asarray(F, int)
    for _ in range(it):
        S = np.einsum('sk,fkd->fsd', SAMPLES, V[F]).reshape(-1, 3)
        need = np.full(len(S), 0.0)
        nv = np.zeros(len(V))
        for s, g in zip(skins, np.broadcast_to(gap, len(skins))):
            need = np.maximum(need, g - s.height(S))
            nv = np.maximum(nv, g - s.height(V))
        if max(need.max(), nv.max()) < 1e-5:
            break
        need = need.reshape(len(F), -1).max(1)
        for k in range(3):
            np.maximum.at(nv, F[:, k], need)
        V += N * np.maximum(nv, 0)[:, None]
    return V


def settle(parts, V, F, W, poses, gap=.0016, reach=.06, it=6, most=.022, run=map, over=('flap', 'seat', 'leather')):
    """Lift tack until the moving skin stays below it in every pose. Returns the largest lift per part in mm.

    poses: joint matrices (frames, joints, 3, 4) of the clips; V, F, W: the skin at rest. Both sides get the same
    lift. `run` can be the map function of a process pool.
    """
    from .rig import limit
    M = np.array([-1.0, 1, 1])
    W, jobs, i = limit(W), [], 0
    while i < len(parts):
        p = parts[i]
        pair = i + 1 < len(parts) and parts[i + 1].V.shape == p.V.shape and np.allclose(parts[i + 1].V, p.V * M, atol=1e-6)
        jobs.append(parts[i:i + 2] if pair else [p])
        i += 1 + pair
    log = {}
    for both, P in zip(jobs, run(_settle, [(j, V, F, W, poses, gap, reach, it, most) for j in jobs])):
        far = np.linalg.norm(P - both[0].V, axis=1).max() * 1000
        for q, m in zip(both, (1, M)):
            q.V = P * m
        if far > .05:
            log[both[0].tag] = max(log.get(both[0].tag, 0), round(float(far), 1))
    # the cloth stays above the girth, and what lies on the cloth rises with it
    def rise(both, low, name):
        p = both[0]
        P, start = p.V.copy(), p.V.copy()
        _, _, way, _, _ = low.closest(P)
        if len(both) == 1:                               # a piece over the middle rises alike on both sides
            twin = np.linalg.norm(P[:, None] * M - P[None], axis=2).argmin(1)
            way = unit(way + way[twin] * M)
        for _ in range(8):
            h = low.height(np.einsum('sk,fkd->fsd', SAMPLES, P[p.F]).reshape(-1, 3)).reshape(len(p.F), -1).min(1)
            n = np.where(h > -.03, np.maximum(.0008 - h, 0), 0)
            if n.max() < 5e-5:
                break
            need = np.zeros(len(P))
            for k in range(3):
                np.maximum.at(need, p.F[:, k], n)
            if len(both) == 1:
                need = np.maximum(need, need[twin])
            need = (need[None] * np.maximum(1 - np.linalg.norm(P[:, None] - P[None], axis=2) / reach, 0)).max(1)
            P = P + way * need[:, None]
        for q, m in zip(both, (1, M)):
            q.V = P * m
        far = np.linalg.norm(P - start, axis=1).max() * 1000
        if far > .05:
            log[name] = round(float(far), 1)
    cloth = [j for j in jobs if j[0].tag == 'cloth']
    girth = [p for j in jobs for p in j if p.tag == 'girth']
    for both in cloth:
        if girth:
            rise(both, Skin(*pack(girth)), 'cloth on girth')
        low = Skin(*pack(both))
        for q in jobs:
            if q[0].tag in over:
                rise(q, low, q[0].tag + ' on cloth')
    return log


def pack(parts):
    """Places and triangles of several parts together."""
    n = np.cumsum([0] + [len(p.V) for p in parts])
    return np.vstack([p.V for p in parts]), np.vstack([p.F + o for p, o in zip(parts, n)])


def _pieces(P, F):
    """Number of the loose piece that every vertex belongs to (vertices at the same place count as one)."""
    _, at = np.unique(np.round(P, 5), axis=0, return_inverse=True)
    at = at.reshape(-1)
    lot = np.arange(at.max() + 1)
    G = at[F]
    while True:
        low = lot[G].min(1)
        new = lot.copy()
        for k in range(3):
            np.minimum.at(new, G[:, k], low)
        if (new == lot).all():
            return np.unique(lot[at], return_inverse=True)[1].reshape(-1)
        lot = new


def _settle(job):
    from .motion import deform
    from .rig import limit
    both, V, F, W, poses, gap, reach, it, most = job
    p, M = both[0], np.array([-1.0, 1, 1])
    P, w = p.V.copy(), [limit(k.W) for k in both]
    d = np.linalg.norm(P[:, None] * M - P[None], axis=2)
    other = d.argmin(1) if len(both) == 1 and d.min(1).max() < 2e-4 else np.arange(len(P))
    stiff = np.ptp(p.W, 0).max() < 1e-6                  # moves as one piece: lift it as one piece
    skin = Skin(V, F)
    way = skin.closest(P)[2]
    way = unit(way + way[other] * (M if len(both) == 1 else 1))
    lot = _pieces(P, p.F) if stiff else None
    if stiff:                                            # each loose piece goes its own way: rings and jewels keep their shape, a strap gives way only where it has to
        rigid = np.array([np.linalg.norm(np.ptp(P[lot == k], 0)) < .16 for k in range(lot.max() + 1)])[lot]
        way = np.where(rigid[:, None], np.array([unit(way[lot == k].mean(0)) for k in range(lot.max() + 1)])[lot], way)
    near = np.flatnonzero(np.linalg.norm(skin.c[:, None] - P[None, ::2], axis=2).min(1) < .30)
    if len(both) == 2:
        near = np.unique(np.concatenate([near, np.flatnonzero(np.linalg.norm(skin.c[:, None] * M - P[None, ::2], axis=2).min(1) < .30)]))
    F = F[near]
    use, G = np.unique(F, return_inverse=True)
    G = G.reshape(-1, 3)
    body = deform(V[use], W[use], poses)

    def sunk(V, w, k):
        """How far every vertex has to rise in pose k."""
        q = deform(V, w, poses[k:k + 1])[0]
        c = body[k][G].mean(1)
        sel = np.flatnonzero(((c > q.min(0) - .10) & (c < q.max(0) + .10)).all(1))
        if len(sel):
            sel = sel[((c[sel][:, None] - q[None, ::2]) ** 2).sum(-1).min(1) < .0121]
        need = np.zeros(len(q))
        if len(sel) > 3:
            low = Skin(body[k], G[sel])
            h = gap - low.soon(np.einsum('sk,fkd->fsd', SAMPLES, q[p.F]).reshape(-1, 3), .06)[0].reshape(len(p.F), -1).min(1)
            for j in range(3):
                np.maximum.at(need, p.F[:, j], h)
            # the skin has corners between these places: look at the spots of the tack that lie next to them
            b = np.vstack([body[k][np.unique(G[sel])], body[k][G[sel]].mean(1)])
            b = b[((b > q.min(0) - .01) & (b < q.max(0) + .01)).all(1)]
            if len(b):
                top = Skin(q, p.F)
                _, x, t = top.soon(b, .010)
                m = t >= 0
                if m.any():
                    h = gap * .6 - low.soon(x[m], .06)[0]
                    for j in range(3):
                        np.maximum.at(need, top.F[t[m], j], h)
        return need

    todo, start = range(len(poses)), P.copy()
    for _ in range(it):
        need, busy = np.zeros(len(P)), []
        for k in todo:
            n = np.max([sunk(P * m, b, k) for m, b in zip((1, M), w)], 0)
            if n.max() > 1e-4:
                busy.append(k)
                need = np.maximum(need, n)
        if not busy:
            break
        todo, need = busy, np.maximum(need, need[other])
        soft = np.maximum(1 - np.linalg.norm(P[:, None] - P[None], axis=2) / reach, 0)       # a soft bump instead of a step
        if stiff:
            need = np.where(rigid, np.array([need[lot == k].max() for k in range(lot.max() + 1)])[lot], (need[None] * soft * (lot[:, None] == lot[None])).max(1))
        else:
            need = (need[None] * soft).max(1)
        P = P + way * need[:, None]
        far = np.linalg.norm(P - start, axis=1)
        P = np.where((far > most)[:, None], start + way * most, P)
    return P
