"""Skeleton, sockets and skin weights."""
import numpy as np
from .shapes import unit, spline


def frame(y, x=None, z=None):
    """Bone axes as columns: Y along the bone, X or Z as close as possible to the hint."""
    y = unit(y)
    if z is not None:
        z = unit(np.asarray(z, float) - (np.asarray(z, float) @ y) * y)
        return np.stack([np.cross(y, z), y, z], 1)
    x = np.array([1.0, 0, 0]) if x is None else np.asarray(x, float)
    x = unit(x - (x @ y) * y)
    return np.stack([x, y, np.cross(x, y)], 1)


MIR = np.diag([-1.0, 1, 1])


class Rig:
    def __init__(self):
        self.names, self.par, self.R, self.p, self.socket = [], [], [], [], []

    def _add(self, name, parent, p, R, socket):
        self.names.append(name)
        self.par.append(-1 if parent is None else self.names.index(parent))
        self.R.append(R)
        self.p.append(np.asarray(p, float))
        self.socket.append(socket)

    def bone(self, name, parent, p, d=(0, 1, 0), x=None, z=None, socket=False):
        self._add(name, parent, p, frame(d, x, z), socket)

    def pair(self, name, parent, p, d=(0, 1, 0), x=None, z=None, socket=False):
        """Right side as given (+X), left side mirrored. A star in the name marks where L or R goes."""
        R = frame(d, x, z)
        put = lambda n, s: n.replace('*', s) if '*' in n else n + '_' + s
        for s in 'LR':
            par = put(parent, s) if put(parent, s) in self.names else parent
            if s == 'R':
                self._add(put(name, s), par, p, R, socket)
            else:
                M = MIR @ R
                M[:, 0] *= -1
                self._add(put(name, s), par, MIR @ np.asarray(p, float), M, socket)

    def chain(self, names, parent, pts, end, x=None, z=None, pair=False):
        """Bones from point to point; the last one looks towards `end`."""
        pts = [np.asarray(q, float) for q in pts] + [np.asarray(end, float)]
        for i, n in enumerate(names):
            (self.pair if pair else self.bone)(n, parent, pts[i], pts[i + 1] - pts[i], x, z)
            parent = n

    def finish(self):
        """Depth-first order, as the exporter and the engine expect it."""
        kids = {i: [j for j, q in enumerate(self.par) if q == i] for i in range(-1, len(self.names))}
        order = []

        def go(i):
            order.append(i)
            for k in kids[i]:
                go(k)
        for r in kids[-1]:
            go(r)
        pos = {o: n for n, o in enumerate(order)}
        self.names = [self.names[o] for o in order]
        self.par = [-1 if self.par[o] < 0 else pos[self.par[o]] for o in order]
        self.R = [self.R[o] for o in order]
        self.p = [self.p[o] for o in order]
        self.socket = [self.socket[o] for o in order]
        self.idx = {n: i for i, n in enumerate(self.names)}
        self.joints = [i for i in range(len(self.names)) if not self.socket[i]]
        self.jidx = {self.names[i]: k for k, i in enumerate(self.joints)}
        swap = {'L': 'R', 'R': 'L'}
        tw = lambda n: '_'.join(swap.get(w, w) for w in n.split('_'))
        self.twin = np.array([self.jidx[tw(self.names[i])] for i in self.joints])
        self.G = np.tile(np.eye(4), (len(self.names), 1, 1))
        for i in range(len(self.names)):
            self.G[i, :3, :3], self.G[i, :3, 3] = self.R[i], self.p[i]
        return self

    def pos(self, n):
        return self.p[self.idx[n]]

    def one(self, name, n):
        W = np.zeros((n, len(self.joints)))
        W[:, self.jidx[name]] = 1
        return W

    def along(self, P, names, soft=0.45, end=None, ends=None):
        """Weights that pass from bone to bone along a chain, blended around each joint."""
        C = np.array([self.pos(n) for n in names] + ([] if end is None else [np.asarray(end, float)]))
        W = np.zeros((len(P), len(self.joints)))
        if len(C) == 1:
            W[:, self.jidx[names[0]]] = 1
            return W
        A, B = C[:-1], C[1:]
        D = B - A
        L = np.linalg.norm(D, axis=1)
        T = D / L[:, None]
        # signed distance past every joint, measured on the bisecting plane
        m = len(names)
        rest = np.ones(len(P))
        for j in range(m - 1, 0, -1):
            n = unit(T[j - 1] + T[min(j, len(T) - 1)])
            r = soft * min(L[j - 1], L[min(j, len(L) - 1)])
            t = np.clip(((P - C[j]) @ n) / (2 * r) + 0.5, 0, 1)
            t = t * t * (3 - 2 * t)
            W[:, self.jidx[names[j]]] += rest * t
            rest = rest * (1 - t)
        W[:, self.jidx[names[0]]] += rest
        return W


def limit(W, k=4, eps=0.004):
    """Keep the strongest k influences per vertex."""
    W = np.where(W < eps, 0, W)
    if W.shape[1] > k:
        cut = np.sort(W, 1)[:, -k][:, None]
        W = np.where(W < cut, 0, W)
        over = (W > 0).sum(1) > k
        for i in np.flatnonzero(over):
            o = np.argsort(-W[i], kind='stable')
            W[i, o[k:]] = 0
    return W / np.maximum(W.sum(1, keepdims=True), 1e-9)


def smooth(W, E, n, it=3, a=0.5):
    for _ in range(it):
        S, c = W.copy(), np.ones(n)
        for x, y in ((0, 1), (1, 0)):
            np.add.at(S, E[:, x], W[E[:, y]])
            np.add.at(c, E[:, x], 1)
        W = (1 - a) * W + a * S / c[:, None]
    return W
