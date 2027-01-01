"""From a Shape to a clean low-poly half mesh: even triangles, finer where the form is tight."""
from math import dist, sqrt
import numpy as np
from .shapes import surface_nets, unit


class Nearest:
    """Nearest neighbour search: scipy where it exists, Blender's own tree otherwise."""
    def __init__(self, P):
        P = np.asarray(P, float)
        try:
            from scipy.spatial import cKDTree
            self.t, self.bl = cKDTree(P), None
        except ImportError:
            from mathutils import kdtree
            self.bl = kdtree.KDTree(len(P))
            for i, p in enumerate(P):
                self.bl.insert(p, i)
            self.bl.balance()

    def query(self, Q, k=1):
        Q = np.asarray(Q, float)
        if self.bl is None:
            return self.t.query(Q, k=k)
        out_d, out_i = [], []
        for q in Q:
            r = self.bl.find_n(q, k)
            out_d.append([x[2] for x in r])
            out_i.append([x[1] for x in r])
        d, i = np.array(out_d), np.array(out_i)
        return (d[:, 0], i[:, 0]) if k == 1 else (d, i)


def edges_of(F):
    E = np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1)
    return np.unique(E, axis=0)


def size_field(V, F, N, chord, lo, hi, extra=None, growth=0.35):
    """Edge length per vertex so that flat triangles stay within `chord` of the round form."""
    E = edges_of(F)
    L = np.linalg.norm(V[E[:, 0]] - V[E[:, 1]], axis=1) + 1e-6
    k = np.linalg.norm(N[E[:, 0]] - N[E[:, 1]], axis=1) / L
    s, w = np.zeros(len(V)), np.zeros(len(V))
    mx = np.zeros(len(V))
    for a in (0, 1):
        np.add.at(s, E[:, a], k)
        np.add.at(w, E[:, a], 1)
        np.maximum.at(mx, E[:, a], k)
    k = 0.4 * s / np.maximum(w, 1) + 0.6 * mx
    for _ in range(2):  # calm the estimate
        s[:] = k
        w[:] = 1
        for a, b in ((0, 1), (1, 0)):
            np.add.at(s, E[:, a], k[E[:, b]])
            np.add.at(w, E[:, a], 1)
        k = s / w
    h = np.clip(np.sqrt(8 * chord / np.maximum(k, 1e-3)), lo, hi)
    if extra is not None:
        h = np.clip(np.minimum(h, extra(V)), lo * 0.6, hi)
    for _ in range(40):
        g = h.copy()
        np.minimum.at(g, E[:, 0], h[E[:, 1]] + growth * L)
        np.minimum.at(g, E[:, 1], h[E[:, 0]] + growth * L)
        if np.allclose(g, h):
            break
        h = g
    return h


def _cross(a, b, c):
    """Normal of a triangle, not unit length (plain numbers are much faster here than arrays)."""
    ux, uy, uz, vx, vy, vz = b[0]-a[0], b[1]-a[1], b[2]-a[2], c[0]-a[0], c[1]-a[1], c[2]-a[2]
    return uy*vz - uz*vy, uz*vx - ux*vz, ux*vy - uy*vx


def _dot(a, b):
    return a[0]*b[0] + a[1]*b[1] + a[2]*b[2]


def _mid(a, b):
    return (a[0]+b[0]) * 0.5, (a[1]+b[1]) * 0.5, (a[2]+b[2]) * 0.5


class _Topo:
    def __init__(self, V, F, plane, pins=()):
        self.pins = pins
        self.V = [tuple(v) for v in np.asarray(V, float).tolist()]
        self.plane = list(plane)
        self.T = {i: tuple(f) for i, f in enumerate(F.tolist())}
        self.nt = len(F)
        self.vt = [set() for _ in V]
        for i, f in self.T.items():
            for v in f:
                self.vt[v].add(i)

    def nbrs(self, v):
        s = set()
        for t in self.vt[v]:
            s.update(self.T[t])
        s.discard(v)
        return s

    def edge_tris(self, a, b):
        return self.vt[a] & self.vt[b]

    def add(self, f):
        i = self.nt
        self.nt += 1
        self.T[i] = f
        for v in f:
            self.vt[v].add(i)

    def rem(self, i):
        for v in self.T[i]:
            self.vt[v].discard(i)
        del self.T[i]

    def edges(self):
        s = set()
        for f in self.T.values():
            for a, b in ((f[0], f[1]), (f[1], f[2]), (f[2], f[0])):
                s.add((a, b) if a < b else (b, a))
        return sorted(s)

    def split(self, a, b):
        ts = self.edge_tris(a, b)
        m = len(self.V)
        self.V.append(_mid(self.V[a], self.V[b]))
        self.plane.append(self.plane[a] and self.plane[b] and len(ts) == 1)
        self.vt.append(set())
        for t in list(ts):
            f = self.T[t]
            self.rem(t)
            self.add(tuple(m if v == b else v for v in f))
            self.add(tuple(m if v == a else v for v in f))
        return m

    def collapse(self, a, b, lim):
        """Merge b into a. False when it would harm the mesh."""
        ts = self.edge_tris(a, b)
        na, nb = self.nbrs(a), self.nbrs(b)
        if len(na & nb) != len(ts):
            return False
        pa, pb = self.plane[a], self.plane[b]
        if pa and pb and len(ts) != 1:
            return False
        if pb and not pa:
            a, b, na, nb, pa, pb = b, a, nb, na, pb, pa
        p = _mid(self.V[a], self.V[b]) if pa == pb else self.V[a]
        if self.pins and (self.V[a] in self.pins or self.V[b] in self.pins):
            if self.V[a] in self.pins and self.V[b] in self.pins or p == self.V[a] and self.V[b] in self.pins:
                return False
            p = self.V[a] if self.V[a] in self.pins else self.V[b]
        if len(na | nb) - 2 < 3:
            return False
        if pa and not pb and any(self.plane[q] for q in nb - na - {a}):
            return False                                 # would close a thin part into a flat sheet on the middle plane
        for q in (na | nb) - {a, b}:
            if dist(self.V[q], p) > lim:
                return False
        for v in (a, b):
            for t in self.vt[v] - ts:
                P = [self.V[i] for i in self.T[t]]
                Q = [p if i in (a, b) else self.V[i] for i in self.T[t]]
                n0, n1 = _cross(*P), _cross(*Q)
                l1 = sqrt(_dot(n1, n1))
                if l1 < 1e-10 or _dot(n0, n1) < 0.35 * sqrt(_dot(n0, n0)) * l1:
                    return False
        for t in list(ts):
            self.rem(t)
        for t in list(self.vt[b]):
            f = self.T[t]
            self.rem(t)
            self.add(tuple(a if v == b else v for v in f))
        self.V[a] = p
        return True

    def flip(self, a, b):
        ts = list(self.edge_tris(a, b))
        if len(ts) != 2:
            return False
        f0, f1 = self.T[ts[0]], self.T[ts[1]]
        c = next(v for v in f0 if v not in (a, b))
        d = next(v for v in f1 if v not in (a, b))
        if c == d or self.edge_tris(c, d) or self.plane[c] and self.plane[d]:
            return False
        i = f0.index(a)
        if f0[(i + 1) % 3] != b:
            a, b = b, a
        val = lambda v: len(self.nbrs(v)) - (4 if self.plane[v] else 6)
        va, vb, vc, vd = val(a), val(b), val(c), val(d)
        before = va*va + vb*vb + vc*vc + vd*vd
        after = (va-1)**2 + (vb-1)**2 + (vc+1)**2 + (vd+1)**2
        if after >= before:
            return False
        V = self.V
        n0, n1 = _cross(V[a], V[b], V[c]), _cross(V[b], V[a], V[d])
        l0, l1 = max(sqrt(_dot(n0, n0)), 1e-12), max(sqrt(_dot(n1, n1)), 1e-12)
        n = (n0[0]/l0 + n1[0]/l1, n0[1]/l0 + n1[1]/l1, n0[2]/l0 + n1[2]/l1)
        ln = sqrt(_dot(n, n))
        if ln < 1e-6:
            return False
        for m in (_cross(V[a], V[d], V[c]), _cross(V[b], V[c], V[d])):
            lm = sqrt(_dot(m, m))
            if lm < 1e-10 or _dot(m, n) < 0.6 * lm * ln:
                return False
        for t in ts:
            self.rem(t)
        self.add((a, d, c))
        self.add((b, c, d))
        return True

    def arrays(self):
        F = np.array([self.T[k] for k in sorted(self.T)], int)
        used = np.unique(F)
        m = np.full(len(self.V), -1)
        m[used] = np.arange(len(used))
        return np.array(self.V)[used], m[F], np.array(self.plane)[used]


def remesh(shape, h0, chord, lo, hi, extra=None, iters=9, grid=None, log=None, pins=(), lines=(), held=()):
    """Half mesh (x >= 0) of a Shape with triangles sized by the curvature of the form.

    pins: ends of thin parts (tail, toes) that must not melt away.
    lines: drawn lines on which the form gets a crisp edge, such as the brow over an eye.
    held: lines on the edge of a thin wall, such as a lip, as rows of places where a corner of the mesh lies from the beginning.
    """
    ax, D = shape.grid(h0) if grid is None else grid
    V, F = surface_nets(ax, D)
    plane = np.abs(V[:, 0]) < 0.51 * h0
    # keep only the big piece(s) and snap the middle line
    b = {}
    E = np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1)
    u, c = np.unique(E, axis=0, return_counts=True)
    rim = np.zeros(len(V), bool)
    rim[u[c == 1].ravel()] = True
    plane &= rim
    V[plane, 0] = 0
    V = shape.project(V, 3, plane)
    pins = {tuple(V[np.argmin(((V - np.asarray(q)) ** 2).sum(1) + (0 if abs(q[0]) > 1e-9 else np.where(plane, 0, 1)))].tolist()) for q in pins}
    for q in (q for row in held for q in row):
        i = np.argmin(((V - np.asarray(q)) ** 2).sum(1) + np.where(plane, 1, 0) * (abs(q[0]) > 1e-9) + np.where(plane, 0, 1) * (abs(q[0]) < 1e-9))
        V[i] = q
        pins.add(tuple(V[i].tolist()))
    N = shape.normal(V)
    hs = size_field(V, F, N, chord, lo, hi, extra)
    near = Nearest(V)
    T = _Topo(V, F, plane, pins)
    H = lambda P: hs[near.query(np.atleast_2d(P))[1]]
    for it in range(iters):
        A = np.array(T.V)
        E = np.array(T.edges())
        L = np.linalg.norm(A[E[:, 0]] - A[E[:, 1]], axis=1)
        h = H((A[E[:, 0]] + A[E[:, 1]]) * 0.5)
        for a, b in E[L > 1.38 * h][np.argsort(-L[L > 1.38 * h], kind='stable')]:
            if T.edge_tris(a, b):
                T.split(a, b)
        for _ in range(3 if it == 0 else 1):
            A = np.array(T.V)
            E = np.array(T.edges())
            L = np.linalg.norm(A[E[:, 0]] - A[E[:, 1]], axis=1)
            h = H((A[E[:, 0]] + A[E[:, 1]]) * 0.5)
            s = L < 0.78 * h
            dead = set()
            for (a, b), hh in zip(E[s][np.argsort(L[s], kind='stable')], h[s][np.argsort(L[s], kind='stable')]):
                if a in dead or b in dead or not T.edge_tris(a, b):
                    continue
                if dist(T.V[a], T.V[b]) >= 0.78 * hh:
                    continue
                if T.collapse(a, b, 1.36 * hh):
                    dead.add(a if not T.vt[a] else b)
        for a, b in T.edges():
            T.flip(a, b)
        V, F, plane = T.arrays()
        V = relax(V, F, plane, shape, H, 3, pins)
        T = _Topo(V, F, plane, pins)
        if log:
            log(f'  remesh {it}: {len(F)} tris')
    V, F, plane = T.arrays()
    F = joined(V, F, held)
    V = relax(V, F, plane, shape, H, 6, pins)
    for line in lines:
        V, chain = follow(V, F, plane, line)
        pins = pins | {tuple(q) for q in V[chain].tolist()}
        V = relax(V, F, plane, shape, H, 4, pins)
    return upright(V, F, plane, shape, pins)


def retubed(mesh, shape, tube, start, step, turns=(90, 30, -30, -90)):
    """The free end of a tail as an even tube: behind `start` (metres along the Loft) the triangles of the remesher, which leave a thin part only three or four
    corners around and so a twisted ribbon, give way to rings of these corners (degrees, of the half with x >= 0) about `step` apart, sewn to the rest."""
    V, F, plane = (np.array(A) for A in mesh)
    place = lambda P: (lambda i, k: tube.arc[i] * (1 - k) + tube.arc[i + 1] * k)(*tube.locate(P))
    t = place(V)
    on = (np.abs(tube.dist(V)) < .03) & (np.linalg.norm(V - tube.C[tube.locate(V)[0]], axis=1) < .12)
    gone = on[F].all(1) & (t[F].mean(1) > start)
    E = np.concatenate([F[~gone][:, [0, 1]], F[~gone][:, [1, 2]], F[~gone][:, [2, 0]]])
    lost = {tuple(sorted(e)) for a in (F[gone][:, [0, 1]], F[gone][:, [1, 2]], F[gone][:, [2, 0]]) for e in a.tolist()}
    nxt = {a: b for a, b in E.tolist() if tuple(sorted((a, b))) in lost}        # the rim, in the direction of the triangles that stay
    rim = [next(v for v in nxt if v not in nxt.values())]
    while rim[-1] in nxt:
        rim.append(nxt[rim[-1]])
    assert len(rim) == len(nxt) + 1 and plane[rim[0]] and plane[rim[-1]], 'the tail is not cut in one clean line'
    ring = lambda A, at: np.stack([np.interp(at, tube.arc, A[:, c]) for c in range(A.shape[1])], 1)
    at0 = np.full(len(rim), t[rim].mean())                           # the rim moves into one cross-section
    for _ in range(4):
        V[rim] += unit(ring(tube.T, t[rim])) * (at0 - t[rim])[:, None]
        V[rim] = shape.project(V[rim], 3, plane[rim])
        t[rim] = place(V[rim])
    n = max(int(round((tube.arc[-1] - at0[0]) / step)), 1)
    at = np.linspace(at0[0], tube.arc[-1], n + 1)[1:]
    C, S, U, R = ring(tube.C, at), unit(ring(tube.S, at)), unit(ring(tube.U, at)), ring(tube.rad, at)
    w = np.radians(np.asarray(turns, float))
    c, s = np.where(np.abs(np.cos(w)) < 1e-9, 0, np.cos(w)), np.sin(w)
    P = C[:, None] + S[:, None] * (R[:, :1] * c)[..., None] + U[:, None] * (np.where(s > 0, R[:, 1:2], R[:, 2:3]) * s)[..., None]
    m, o = len(w), len(V)
    V2 = np.vstack([V, P.reshape(-1, 3), (C[-1] + tube.T[-1] * tube.cap[1])[None]])
    rows = [list(range(o + j * m, o + (j + 1) * m)) for j in range(n)]
    if dist(V2[rim[0]], V2[rows[0][0]]) > dist(V2[rim[0]], V2[rows[0][-1]]):
        rows = [r[::-1] for r in rows]
    new = []
    for A, B in zip([rim] + rows[:-1], rows):                        # from one ring to the next, over the shorter diagonal
        x = y = 0
        while x < len(A) - 1 or y < len(B) - 1:
            da = dist(V2[A[x + 1]], V2[B[y]]) if x < len(A) - 1 else np.inf
            db = dist(V2[A[x]], V2[B[y + 1]]) if y < len(B) - 1 else np.inf
            if da < db:
                new.append((A[x + 1], A[x], B[y]))
                x += 1
            else:
                new.append((A[x], B[y], B[y + 1]))
                y += 1
    new += [(rows[-1][j + 1], rows[-1][j], o + n * m) for j in range(m - 1)]
    F2 = np.vstack([F[~gone], np.array(new)])
    flat = np.concatenate([plane, np.tile(c == 0, n), [True]])
    V2[flat, 0] = 0
    used, inv = np.unique(F2, return_inverse=True)
    return V2[used], inv.reshape(-1, 3), flat[used]


def upright(V, F, plane, shape, pins=(), rounds=40):
    """Where a triangle has folded over and looks into the body, an edge beside it is turned, or, where that doesn't help, two of its corners become one, until all of them look outwards."""
    V, F, plane = V.copy(), F.copy(), plane.copy()
    way = shape.normal(V)
    fixed = np.array([tuple(p) in pins for p in V.tolist()])

    def look(t):
        n = np.cross(V[t[1]] - V[t[0]], V[t[2]] - V[t[0]])
        m = way[list(t)].sum(0)
        return float(n @ m / (np.linalg.norm(n) * np.linalg.norm(m) + 1e-15))

    def turn(i, k):
        best = None
        for c in range(3):
            a, b, p = (int(F[i][(c + j) % 3]) for j in range(3))                    # the edge a-b and the corner opposite to it
            j = [j for j in np.flatnonzero((F == a).any(1) & (F == b).any(1)) if j != i]
            q = int(next(v for v in F[j[0]] if v not in (a, b))) if len(j) == 1 else p
            if q == p or ((F == p).any(1) & (F == q).any(1)).any():
                continue
            new = (a, q, p), (q, b, p)
            gain = min(look(t) for t in new) - min(k[i], k[j[0]])
            if gain > .05 and (best is None or gain > best[0]):
                best = gain, j[0], new
        if best:
            F[i], F[best[1]] = best[2]
        return best

    def merge(i, k):
        """The corner of an edge that may go, and its place on the other one."""
        best = None
        for c in range(3):
            for a, b in ((F[i][c], F[i][(c + 1) % 3]), (F[i][(c + 1) % 3], F[i][c])):               # a goes, b stays
                A, B = (F == a).any(1), (F == b).any(1)
                if plane[a] and not plane[b] or len(np.intersect1d(F[A], F[B])) != 2 + (A & B).sum():
                    continue
                new = np.where(F[A & ~B] == a, b, F[A & ~B])
                low = min(look(t) for t in new) if len(new) else -1
                if low > max(.1, k[i] + .05) and (best is None or (not fixed[a], low) > best[:2]):
                    best = not fixed[a], low, a, b, A & B
        if best:
            F[F == best[2]] = best[3]
            return ~best[4]
    for _ in range(rounds):
        k = np.array([look(t) for t in F])
        bad = [i for i in np.argsort(k) if k[i] < .1]
        if any(turn(i, k) for i in bad):
            continue
        stay = next((m for m in (merge(i, k) for i in bad) if m is not None), None)
        if stay is None:
            break
        F = F[stay]
    used = np.unique(F)
    at = np.full(len(V), -1)
    at[used] = np.arange(len(used))
    return V[used], at[F], plane[used]


def joined(V, F, rows):
    """Where two neighbours of a row are not joined by an edge of the mesh, the edge that crosses between them is turned: otherwise the thin wall has a notch there."""
    F = F.copy()
    for row in rows:
        at = [int(np.argmin(((V - np.asarray(q)) ** 2).sum(1))) for q in row]
        for a, b in zip(at[:-1], at[1:]):
            A, B = [np.flatnonzero((F == v).any(1)) for v in (a, b)]
            if len(np.intersect1d(A, B)):
                continue
            for i in A:
                k = F[i].tolist().index(a)
                p, q = F[i][(k + 1) % 3], F[i][(k + 2) % 3]
                j = [j for j in B if p in F[j] and q in F[j]]
                if j:
                    F[i], F[j[0]] = (a, p, b), (a, b, q)
                    break
    return F


def follow(V, F, plane, line, reach=.030):
    """Lays a chain of the mesh's own edges on a drawn line, so that the form gets a crisp edge there without more triangles.

    The chain is the shortest way through the mesh that stays close to the line. Returns the moved vertices and their numbers.
    """
    import heapq
    P = np.asarray(line, float)
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
    s = np.linspace(0, run[-1], max(int(run[-1] / .001), 2))
    fine = np.stack([np.interp(s, run, P[:, k]) for k in range(3)], 1)
    d, at = Nearest(fine).query(V)
    E = edges_of(F)
    E = E[(d[E] < reach).all(1) & ~plane[E].any(1)]
    cost = np.linalg.norm(V[E[:, 0]] - V[E[:, 1]], axis=1) * (1 + (d[E].mean(1) / .004) ** 2)
    ways = {}
    for (a, b), c in zip(E.tolist(), cost):
        ways.setdefault(a, []).append((b, c)), ways.setdefault(b, []).append((a, c))
    near = np.array(sorted(ways))
    first = int(near[np.argmin(((V[near] - P[0]) ** 2).sum(1))])
    best, came, heap = {first: 0.0}, {}, [(0.0, first)]
    while heap:
        c, a = heapq.heappop(heap)
        if c > best[a]:
            continue
        for b, w in ways[a]:
            if c + w < best.get(b, 1e9):
                best[b], came[b] = c + w, a
                heapq.heappush(heap, (c + w, b))
    ends = np.array(sorted(best))                                   # what can be reached from the beginning
    chain = [int(ends[np.argmin(((V[ends] - P[-1]) ** 2).sum(1))])]
    while chain[-1] != first:
        chain.append(came[chain[-1]])
    chain = np.array(chain[::-1])
    u = np.maximum.accumulate(s[at[chain]])
    u[0], u[-1] = 0, run[-1]
    for _ in range(20):                                             # no two of them at one place
        u[1:-1] = u[1:-1] * .7 + .15 * (u[:-2] + u[2:])
    V = V.copy()
    V[chain] = np.stack([np.interp(u, run, P[:, k]) for k in range(3)], 1)
    return V, chain


def relax(V, F, plane, shape, H, it, pins=()):
    E = edges_of(F)
    hold = np.array([tuple(v) in pins for v in V.tolist()])
    V0 = V.copy()
    for _ in range(it):
        hv = H(V)
        w = 1.0 / np.maximum(0.5 * (hv[E[:, 0]] + hv[E[:, 1]]), 1e-4)
        L = np.linalg.norm(V[E[:, 0]] - V[E[:, 1]], axis=1)
        w = np.where(plane[E].any(1), w * np.minimum(hv[E[:, 0]], hv[E[:, 1]]), w * np.clip(L, 1e-5, None))
        s, sw = np.zeros_like(V), np.zeros(len(V))
        for a, b in ((0, 1), (1, 0)):
            m = np.ones(len(E), bool)
            m[plane[E[:, a]] & ~plane[E[:, b]]] = False  # the middle line only slides along itself
            np.add.at(s, E[m, a], V[E[m, b]] * w[m, None])
            np.add.at(sw, E[m, a], w[m])
        T = s / np.maximum(sw, 1e-9)[:, None]
        N = shape.normal(V)
        d = T - V
        d -= (d * N).sum(1, keepdims=True) * N
        d[sw < 1e-9] = 0
        V = V + 0.6 * d
        V[plane, 0] = 0
        V = shape.project(V, 2, plane)
        V[hold] = V0[hold]
    return V


def mirror(V, F, plane):
    """Full body from the +X half. Returns vertices, faces and the index of each vertex's twin."""
    n = len(V)
    idx = np.arange(n)
    rest = np.flatnonzero(~plane)
    tw = idx.copy()
    tw[rest] = n + np.arange(len(rest))
    W = np.vstack([V, V[rest] * [-1, 1, 1]])
    G = np.vstack([F, tw[F][:, ::-1]])
    back = np.concatenate([tw, rest])
    return W, G, back
