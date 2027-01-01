"""The skin behind the arm of a bat wing, stretched anew in every frame between arm, last finger and flank.

Its two free edges keep the bow that they have in the spread wing, however near their ends come to each other, and between
arm, finger, flank and edges the skin lies like a net. Hidden bones carry it there: in every frame they get the turn, place and
stretch, and once for all frames the skin gets the weights, with which it comes nearest to that. Each free edge has a bone
of its own, which carries it exactly: an edge that only comes near its bow shows steps.
"""
import numpy as np
from .shapes import unit

MIRROR = np.array([-1.0, 1, 1])


class Web:
    def __init__(self, rear, rig, elbow, normal, bones, keen=2.0, least=.2, most=1.5):
        """rear: what BatWing.build() knows of the skin behind the arm, in pairs of an upper and a lower point; elbow: where the free edges
        are hollow towards; normal: upper side of the spread wing; bones: the hidden bones of the +X side. keen: how much more the free edges count
        than the middle of the skin; least, most: how far a bone may shrink and stretch it."""
        self.rig, self.bones, self.ez, self.elbow = rig, list(bones), np.asarray(normal, float), np.asarray(elbow, float)
        self.keen, self.least, self.most = keen, least, most
        P, W = rear['P'], rear['W']
        self.pairs = np.array(sorted({tuple(c) for col in rear['cols'] for c in col} | {(i, i) for n in ('hole', 'foot', 'arc') for i in rear[n]}))
        at = {i: k for k, q in enumerate(self.pairs) for i in q}
        self.P = P[self.pairs].mean(1)
        self.F = np.array([[at[i] for i in f] for f in rear['F'][rear['upper']] if all(i in at for i in f)])
        foot = {at[i] for i in rear['foot']}
        self.edges = [[at[i] for i in rear[n]] for n in ('hole', 'arc')]
        rim = {i for q in self.edges for i in q[1:-1]}
        arm = {at[i] for col in rear['cols'] for i in col[0]} | {at[i] for c in (rear['cols'][0], rear['cols'][-1]) for q in c for i in q}
        self.fixed, self.rim = np.array(sorted((arm | foot) - rim)), np.array(sorted(rim))
        self.inner = np.array(sorted(set(range(len(self.P))) - arm - foot - rim))
        self.free, self.held = np.sort(np.concatenate([self.rim, self.inner])), np.concatenate([self.fixed, self.rim])
        # the bones that hold it
        w = W[self.pairs[:, 0]][self.fixed]
        used = np.flatnonzero(w.max(0) > 1e-6)
        self.holders, self.grip = [rig.names[rig.joints[j]] for j in used], w[:, used]
        # the net: every place hangs between its neighbours
        n, e = len(self.P), self.P[self.F]
        self.net = np.zeros((n, n))
        for a, b, c in ((0, 1, 2), (1, 2, 0), (2, 0, 1)):
            u, v = e[:, a] - e[:, c], e[:, b] - e[:, c]
            k = np.clip((u * v).sum(1) / np.maximum(np.linalg.norm(np.cross(u, v), axis=1), 1e-9), .05, 6)
            np.add.at(self.net, (self.F[:, a], self.F[:, b]), k)
            np.add.at(self.net, (self.F[:, b], self.F[:, a]), k)
        self.hangs = self.between(self.inner, self.held)
        self.fan = np.zeros((n, len(self.F)))                # which faces meet at a place, with the upper side to the front
        for k in range(3):
            self.fan[self.F[:, k], np.arange(len(self.F))] = 1
        self.fan *= np.sign((np.cross(e[:, 1] - e[:, 0], e[:, 2] - e[:, 0]) @ self.ez).sum())
        self.camber = ((self.P[self.inner] - self.hangs @ self.P[self.held]) * self.normals(self.P[None])[0, self.inner]).sum(1)
        self.belly = np.zeros(n)                             # how far the wind lifts it: not at arm, finger and flank, most in the middle of the free edge
        k = np.diag(self.net[self.free].sum(1)) - self.net[np.ix_(self.free, self.free)]
        self.belly[self.free] = np.linalg.solve(k, np.ones(len(self.free)))
        self.belly /= self.belly.max()
        # the bones of the two edges: the one behind it carries the rear edge, the foremost of the others the one before the flank
        d = [[np.linalg.norm(self.P[q[1:-1]].mean(0) - rig.pos(n)) for n in self.bones] for q in self.edges]
        arc = int(np.argmin(d[1]))
        self.ruled = [min((c for c in range(len(self.bones)) if c != arc), key=lambda c: d[0][c]), arc]
        self.top = [max(q[1:-1], key=lambda i: np.linalg.norm(np.cross(self.P[i] - self.P[q[0]], self.P[q[-1]] - self.P[q[0]]))) for q in self.edges]

    def edged(self, X):
        """Maps of the two bones that carry the free edges to their places X: (frames, 3, 4) each."""
        out = []
        for q, i in zip(self.edges, self.top):
            A0, l0 = self.bow(self.P[q[0]], self.P[q[-1]], self.P[i])
            A1, l1 = self.bow(X[:, q[0]], X[:, q[-1]], X[:, i])
            A = (l1 / l0)[..., None] * A1 @ A0.T             # the same stretch in all directions: any other would need a bone that lies in the plane of the edge
            out.append(np.concatenate([A, (X[:, q[0]] - A @ self.P[q[0]])[..., None]], -1))
        return out

    def between(self, places, held):
        """Shares with which places hang on the held ones."""
        k = np.diag(self.net[places].sum(1)) - self.net[np.ix_(places, places)]
        return np.linalg.solve(k, self.net[np.ix_(places, held)])

    def normals(self, X):
        """Normals of the upper side, for places (frames, n, 3)."""
        f = np.cross(X[:, self.F[:, 1]] - X[:, self.F[:, 0]], X[:, self.F[:, 2]] - X[:, self.F[:, 0]])
        return unit(np.einsum('vf,tfi->tvi', self.fan, f, optimize=True) + 1e-12)

    @staticmethod
    def bow(a, b, to):
        """Axes of an edge from a to b that is hollow towards `to`: along it, into the hollow, across; and its length."""
        d = b - a
        l = np.linalg.norm(d, axis=-1, keepdims=True)
        n = to - .5 * (a + b)
        n = unit(n - (n * d).sum(-1, keepdims=True) * d / l ** 2)
        return np.stack([d / l, n, np.cross(d / l, n)], -1), l

    # ------------------------------------------------------------ one motion, always seen as on the +X side
    @staticmethod
    def name(n, side):
        return n if side > 0 else n[:-1] + 'L' if n.endswith('_R') else n

    def bound(self, m, side=1):
        """The bones that hold the skin in every frame, as maps p -> A p + t: (frames, bones, 3, 4)."""
        out, M = [], np.diag([side, 1.0, 1])
        for n in self.holders:
            n = self.name(n, side)
            A, t = m.acc(n), m.pos(n, np.zeros(3))
            out.append(np.concatenate([M @ A @ M, (t @ M)[..., None]], -1))
        return np.stack(out, 1)

    def places(self, m, B, side=1):
        """Where the skin should lie in every frame: places (frames, n, 3) and normals."""
        X = np.zeros((m.n,) + self.P.shape)
        X[:, self.fixed] = hung(self.grip, B, self.P[self.fixed])
        E = m.pos(self.name('WingElbow_R', side)) * [side, 1, 1]
        for q in self.edges:
            A0, l0 = self.bow(self.P[q[0]], self.P[q[-1]], self.elbow)
            A1, l1 = self.bow(X[:, q[0]], X[:, q[-1]], E)
            X[:, q[1:-1]] = X[:, q[:1]] + np.einsum('tab,vb->tva', A1, (self.P[q[1:-1]] - self.P[q[0]]) @ A0 / l0) * l1[:, None]
        X[:, self.inner] = np.einsum('ij,tjk->tik', self.hangs, X[:, self.held])
        N = self.normals(X)
        X[:, self.inner] += N[:, self.inner] * self.camber[:, None]
        lift = np.tan(np.radians(getattr(m, 'lift', np.zeros(m.n)))) * .5 * np.linalg.norm(self.P[self.edges[1][0]] - self.P[self.edges[1][-1]])
        return X + N * self.belly[:, None] * lift[:, None, None], N

    # ------------------------------------------------------------ bones and weights
    def learn(self, motions, step=8, rounds=24, calm=.03, fold=0.0):
        """Weights with which the hidden bones carry the skin best through all these motions. calm: how much every place follows its neighbours; fold: how much more a folded wing counts than a spread one."""
        seen = [(self.bound(m), m) for m in motions]
        seen = [(B[::step], *(x[::step] for x in self.places(m, B))) for B, m in seen]
        B, X, N = (np.concatenate(q) for q in zip(*seen))
        big = np.linalg.norm(X[:, self.edges[1][0]] - X[:, self.edges[1][-1]], axis=1) ** -float(fold)      # a folded wing is small, but seen from near
        big = np.repeat(big / np.sqrt((big ** 2).sum()), 3)
        b, h = len(self.holders), len(self.bones)
        # to begin with every bone rules at its own place, and for good on its edge
        w = np.zeros((len(self.P), b + h))
        w[self.fixed, :b] = self.grip
        own = []
        for c, n in enumerate(self.bones):
            if c in self.ruled:
                at = self.edges[self.ruled.index(c)][1:-1]
            else:
                free = np.setdiff1d(self.inner, own)
                at = [int(free[np.linalg.norm(self.P[free] - self.rig.pos(n), axis=1).argmin()])]
            w[at] = np.eye(b + h)[b + c]
            own += at
        rest = np.setdiff1d(self.free, own)
        w[rest] = self.between(rest, [*self.fixed, *own]) @ w[[*self.fixed, *own]]
        self.w = few(w)
        T, near = self.fit(B, X, N), self.net / self.net.sum(1, keepdims=True)
        for _ in range(rounds):
            A, w, mean = np.concatenate([B, T], 1), self.w.copy(), near @ self.w
            G = (np.einsum('tbij,vj->vtib', A[..., :3], self.P[self.inner], optimize=True) + np.einsum('tbi->tib', A[..., 3])).reshape(len(self.inner), -1, b + h) * big[:, None]
            for g, v in zip(G, self.inner):
                y = X[:, v].ravel() * big
                o = np.argsort(shares(g, y, calm, mean[v]))[-4:]
                w[v] = 0
                w[v, o] = shares(g[:, o], y, calm, mean[v, o])
            self.w = few(w)
            T = self.fit(B, X, N, T, 6)

    def weights(self, W):
        """The weights W of all points of the wing, with those of this skin."""
        W, J = W.copy(), [self.rig.jidx[n] for n in self.holders + self.bones]
        for v in self.free:
            W[np.ix_(self.pairs[v], range(W.shape[1]))] = 0
            for q in self.pairs[v]:
                W[q, J] = self.w[v]
        return W

    def fit(self, B, X, N, T=None, rounds=14, eps=.03):
        """Maps of the hidden bones (frames, bones, 3, 4) that bring the skin nearest to X: turn, place and stretch along the bone's axes. eps: how much the turn follows the normals."""
        b, h, P, w = len(self.holders), len(self.bones), self.P[self.free], self.w[self.free]
        v2 = np.where(np.isin(self.free, self.rim), self.keen, 1.0) ** 2
        left = X[:, self.free] - hung(w[:, :b], B, P)
        T = np.repeat(B[:, [self.holders.index('WingShoulder_R')]], h, 1) if T is None else T.copy()
        for c, A in zip(self.ruled, self.edged(X)):
            T[:, c] = A
        part = [hung(w[:, [b + c]], T[:, [c]], P) for c in range(h)]
        axes = [self.rig.R[self.rig.idx[n]] for n in self.bones]
        for _ in range(rounds):
            for c, Q in enumerate(axes):
                if c in self.ruled:
                    continue
                q = w[:, b + c]
                qv = q * v2
                s2 = (q * qv).sum()
                Y = left - sum(part[o] for o in range(h) if o != c)
                ps, ys = (q * qv) @ P / s2, np.einsum('v,tvi->ti', qv, Y) / s2
                p, z = (P - ps) @ Q, self.ez @ Q
                M = np.einsum('vi,tvj->tij', qv[:, None] * p, Y - q[None, :, None] * ys[:, None]) + eps ** 2 * np.einsum('v,i,tvj->tij', q * qv, z, N[:, self.free])
                C = (q * qv) @ p ** 2 + eps ** 2 * s2 * z ** 2
                s = np.ones((len(M), 3))
                for _ in range(8):                           # turn and stretch in turns
                    U, S, V = np.linalg.svd(s[..., None] * M)
                    S[:, :2], S[:, 2] = 1, np.sign(np.linalg.det(U @ V))
                    R = np.einsum('tji,tj,tkj->tik', V, S, U)
                    s = np.clip(np.einsum('tij,tji->ti', M, R) / C, self.least, self.most)
                    s[:, 2] = 1
                A = np.einsum('tij,tj,kj->tik', R, s, Q)
                T[:, c] = np.concatenate([A, (ys - np.einsum('tij,j->ti', A, ps))[..., None]], -1)
                part[c] = hung(w[:, [b + c]], T[:, [c]], P)
        return T

    def carry(self, m):
        """Turns, places and stretches the hidden bones of both sides in every frame of the motion m."""
        r = self.rig
        for side in (1, -1):
            B, M = self.bound(m, side), np.diag([side, 1.0, 1])
            T = self.fit(B, *self.places(m, B, side))
            for c, n in enumerate(self.bones):
                i, j = r.idx[self.name(n, side)], r.par[r.idx[self.name(n, side)]]
                Q = r.R[r.idx[n]]
                A = T[:, c, :, :3] @ Q
                s = np.linalg.norm(A, axis=1)
                D = M @ (A / s[:, None]) @ Q.T @ M
                place = np.einsum('tij,j->ti', T[:, c, :, :3], r.p[r.idx[n]]) + T[:, c, :, 3]
                up, at = m.acc(r.names[j]), m.pos(r.names[j])
                m.D[:, i], m.size[:, i] = up.transpose(0, 2, 1) @ D, s
                m.move[:, i] = np.einsum('tji,tj->ti', up, place @ M - at) - (r.p[i] - r.p[j])


def hung(w, B, P):
    """Places P carried by the maps B (frames, bones, 3, 4) with the weights w (n, bones)."""
    return np.einsum('vb,tbij,vj->tvi', w, B[..., :3], P, optimize=True) + np.einsum('vb,tbi->tvi', w, B[..., 3])


def few(w, most=4, least=.012):
    """At most four bones for every place."""
    w = w.copy()
    np.put_along_axis(w, np.argsort(w, 1)[:, :-most], 0, 1)
    w[w < least] = 0
    return w / w.sum(1, keepdims=True)


def shares(G, y, calm, near):
    """Weights >= 0 with the sum 1 for which G x comes nearest to y, and not far from `near`."""
    k = G.shape[1]
    M, z, on = np.vstack([G, np.full(k, 3.0), calm * np.eye(k)]), np.concatenate([y, [3.0], calm * near]), list(range(k))
    while True:
        x = np.zeros(k)
        x[on] = np.linalg.lstsq(M[:, on], z, rcond=None)[0]
        low = [a for a in on if x[a] < 0]
        if not low:
            return x
        on.remove(min(low, key=lambda a: x[a]))
