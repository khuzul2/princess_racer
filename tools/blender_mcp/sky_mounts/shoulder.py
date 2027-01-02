"""Where a feathered wing grows out of the body: a sleeve that leaves the skin of the shoulder in a hollow curve, like the foot of a tree."""
import numpy as np
from .shapes import unit


class Coat:
    """The skin of the body as a surface to lay things on."""
    def __init__(self, V, F, W):
        import bpy  # noqa: F401 (brings mathutils along)
        from mathutils.bvhtree import BVHTree
        self.V, self.F, self.W = np.asarray(V, float), np.asarray(F), np.asarray(W, float)
        n = np.cross(self.V[self.F[:, 1]] - self.V[self.F[:, 0]], self.V[self.F[:, 2]] - self.V[self.F[:, 0]])
        N = np.zeros_like(self.V)
        for k in range(3):
            np.add.at(N, self.F[:, k], n)
        self.N, self.flat = unit(N), unit(n)
        self.tree = BVHTree.FromPolygons([tuple(v) for v in self.V], self.F.tolist())

    def under(self, p):
        """Place on the skin nearest to p, the smooth way out of the skin there, its weights, and how far p lies above it."""
        from mathutils import Vector
        q, _, j, _ = self.tree.find_nearest(Vector(p))
        q, T = np.array(q, float), self.F[j]
        A = np.column_stack([self.V[T], np.ones(3)]).T
        b = np.clip(np.linalg.lstsq(A, np.array([*q, 1.0]), rcond=None)[0], 0, 1)
        b, d = b / b.sum(), np.asarray(p, float) - q
        return q, unit(b @ self.N[T]), b @ self.W[T], float(np.sign(d @ self.flat[j]) * np.linalg.norm(d))

    def height(self, p):
        return self.under(p)[3]

    def walk(self, q, way, far, step=.004):
        """The place `far` from q over the skin, straight on in the direction `way`."""
        for _ in range(int(round(far / step))):
            n = self.under(q)[1]
            way = unit(way - n * (way @ n))
            q = self.under(q + way * step)[0]
        return q


def ring_between(P):
    """A closed line of points with one more point in the middle of every span, on a smooth curve through them."""
    a, b, c, d = (np.roll(P, k, 0) for k in (1, 0, -1, -2))
    out = np.empty((2 * len(P), P.shape[1]))
    out[::2], out[1::2] = P, (9 * (b + c) - a - d) / 16
    return out


def sleeve(coat, ring, ex, ey, ez, flare, edge=.0025, lift=.007, bend=.46, round_=4):
    """Places of two rings between the first ring of the arm and the skin: the rim, which lies on the skin, and one in the hollow curve between them.
    ring: closed line of points around the arm; flare: how far the rim reaches over the skin in front of the arm, above, behind and below it;
    round_: how often the rim is smoothed, which rounds off the corner behind the arm."""
    X = ring_between(ring)
    c = X.mean(0)
    foot, rim = [], []
    for x in X:
        p, back = x.copy(), 0
        while coat.height(p) > lift and back < .30:            # back along the arm until it meets the skin
            p, back = p - ex * .003, back + .003
        q, n, _, _ = coat.under(p)
        out = x - c
        out = unit(out - ex * (out @ ex))
        f, u = out @ ey, out @ ez
        foot.append(q + n * lift)
        rim.append(coat.walk(q, out, flare[0 if f > 0 else 2] * f * f + flare[1 if u > 0 else 3] * u * u))
    foot, rim = np.array(foot), np.array(rim)
    soft = lambda P: .5 * P + .25 * (np.roll(P, 1, 0) + np.roll(P, -1, 0))
    for _ in range(round_):
        rim = np.array([coat.under(p)[0] for p in soft(rim)])
    N = np.array([coat.under(p)[1] for p in rim])
    rim = rim + N * edge
    mid = soft((1 - bend) ** 2 * rim + 2 * bend * (1 - bend) * foot + bend ** 2 * X)
    for i, p in enumerate(mid):
        q, n, _, d = coat.under(p)
        if d < lift:
            mid[i] = q + n * lift
    return rim, mid, N


def clear(coat, P, F, fixed=(), least=.002, rounds=12):
    """Lifts the points of the triangles F off the skin until it comes through nowhere between them."""
    P = P.copy()
    grid = np.array([(1, 0, 0), (0, 1, 0), (0, 0, 1), (.5, .5, 0), (0, .5, .5), (.5, 0, .5), (.7, .15, .15), (.15, .7, .15), (.15, .15, .7), (1 / 3, 1 / 3, 1 / 3)])
    hold = np.ones(len(P))
    hold[list(fixed)] = 0
    for _ in range(rounds):
        low, move = 0, np.zeros_like(P)
        for f in F:
            for b in grid:
                q, n, _, d = coat.under(b @ P[f])
                if d < least:
                    low += 1
                    for v, w in zip(f, b):
                        push = n * (least * 1.15 - d) * w
                        if push @ push > move[v] @ move[v]:
                            move[v] = push
        if not low:
            break
        P += move * 1.2 * hold[:, None]
    return P


def crossing(A, B):
    """Whether any of the triangles A (n, 3, 3) and B cut each other."""
    near = (A.min(1)[:, None] <= B.max(1)[None]).all(-1) & (A.max(1)[:, None] >= B.min(1)[None]).all(-1)
    A, B = A[near.any(1)], B[near.any(0)]
    for S, T in ((A, B), (B, A)):
        e, g = T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]
        for i in range(3):
            a, d = S[:, i][:, None], (S[:, (i + 1) % 3] - S[:, i])[:, None]
            h = np.cross(d, g[None])
            det = (e[None] * h).sum(-1)
            f = np.where(np.abs(det) > 1e-14, 1 / np.where(det == 0, 1, det), 0)
            r = a - T[None, :, 0]
            q = np.cross(r, e[None])
            u, v, t = f * (r * h).sum(-1), f * (d * q).sum(-1), f * (g[None] * q).sum(-1)
            if ((f != 0) & (u >= 0) & (v >= 0) & (u + v <= 1) & (t >= 0) & (t <= 1)).any():
                return True
    return False


def apart(P, F, others, way, step=.0008, rounds=20):
    """Moves a feather along `way` until it cuts none of the triangles `others`."""
    for _ in range(rounds):
        if not crossing(P[F], others):
            break
        P = P + np.asarray(way) * step
    return P
