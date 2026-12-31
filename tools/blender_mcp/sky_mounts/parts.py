"""Mesh pieces: closed tubes (beaks, claws, horns, teeth), eyes and lids, and joining them up."""
import numpy as np
from .shapes import unit, spline, rot


class Part:
    """One piece of the model. Everything is described for the +X side or for the middle."""
    def __init__(self, mat, V, F, N=None, uv=None, W=None, ol=1.0, crease=50.0, uv2=None, tag=''):
        self.mat, self.V, self.F = mat, np.asarray(V, float), np.asarray(F, int)
        self.crease, self.tag = crease, tag
        self.uv = np.full((len(self.V), 2), 0.5) if uv is None else np.asarray(uv, float)
        self.uv2 = uv2
        self.W = W  # vertices x bones
        self.ol = np.broadcast_to(np.asarray(ol, float), (len(self.V),)).copy()
        self.N = N
        if N is None:
            self.split_normals()

    def split_normals(self):
        self.V, self.F, self.N, src = split_by_crease(self.V, self.F, self.crease)
        self.uv, self.ol = self.uv[src], self.ol[src]
        if self.uv2 is not None:
            self.uv2 = self.uv2[src]
        if self.W is not None:
            self.W = self.W[src]

    def copy(self):
        p = Part.__new__(Part)
        p.__dict__ = {k: (v.copy() if isinstance(v, np.ndarray) else v) for k, v in self.__dict__.items()}
        return p

    def mirrored(self, twin):
        """The same piece on the other side; `twin` maps each bone to its left/right partner."""
        p = self.copy()
        p.V[:, 0] *= -1
        p.N[:, 0] *= -1
        p.F = p.F[:, ::-1].copy()
        p.uv[:, 0] = 1 - p.uv[:, 0]
        if p.W is not None:
            p.W = p.W[:, twin]
        return p


def join(parts):
    o, V, F, N, uv, W, ol, u2 = 0, [], [], [], [], [], [], []
    for p in parts:
        V.append(p.V); F.append(p.F + o); N.append(p.N); uv.append(p.uv); W.append(p.W); ol.append(p.ol)
        u2.append(p.uv2 if p.uv2 is not None else np.full((len(p.V), 2), 0.5))
        o += len(p.V)
    q = Part.__new__(Part)
    q.mat, q.crease, q.tag = parts[0].mat, 50.0, ''
    q.V, q.F, q.N, q.uv, q.uv2 = np.vstack(V), np.vstack(F), np.vstack(N), np.vstack(uv), np.vstack(u2)
    q.W = None if any(w is None for w in W) else np.vstack(W)
    q.ol = np.concatenate(ol)
    return q


def split_by_crease(V, F, deg):
    """Smooth normals inside a crease angle; vertices are doubled along sharp edges."""
    fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    fu = unit(fn)
    cosc = np.cos(np.radians(deg))
    vt = [[] for _ in V]
    for t, f in enumerate(F):
        for k in range(3):
            vt[f[k]].append((t, k))
    G = F.copy()
    NV, NN, src = [], [], []
    for v, lst in enumerate(vt):
        groups = []
        left = list(lst)
        # triangles around v that share an edge and stay within the crease belong together
        while left:
            grp = [left.pop(0)]
            grew = True
            while grew:
                grew = False
                for c in list(left):
                    for g in grp:
                        shared = len(set(F[c[0]]) & set(F[g[0]])) >= 2
                        if shared and fu[c[0]] @ fu[g[0]] > cosc:
                            grp.append(c)
                            left.remove(c)
                            grew = True
                            break
            groups.append(grp)
        for grp in groups:
            n = np.zeros(3)
            for t, k in grp:
                a, b, c = V[F[t][k]], V[F[t][(k+1) % 3]], V[F[t][(k+2) % 3]]
                e0, e1 = b - a, c - a
                l0, l1 = np.linalg.norm(e0), np.linalg.norm(e1)
                ang = np.arccos(np.clip(e0 @ e1 / max(l0 * l1, 1e-12), -1, 1))
                n += fu[t] * ang
                G[t][k] = len(NV)
            NV.append(V[v]); NN.append(n); src.append(v)
    return np.array(NV), G, unit(np.array(NN)), np.array(src, int)


def ring(n, power=2.0, start=0.0):
    a = start + 2 * np.pi * np.arange(n) / n
    c, s = np.cos(a), np.sin(a)
    if power != 2.0:
        c = np.sign(c) * np.abs(c) ** (2 / power)
        s = np.sign(s) * np.abs(s) ** (2 / power)
    return np.stack([c, s], 1)


def frames(C, side):
    T = unit(np.gradient(C, axis=0))
    s = np.asarray(side, float) * np.ones((len(C), 3))
    s = unit(s - (s * T).sum(1, keepdims=True) * T)
    return T, s, np.cross(s, T)


def tube(mat, rows, segs=8, side=(1, 0, 0), section=None, n=1, tip=True, base=True, uvbox=(0, 0, 1, 1), crease=50.0, ol=1.0, shape=None, tag=''):
    """Closed tube along rows of x, y, z, half width, above, below. The last row can be a point.

    `section` holds the outline as unit pairs (side, up), counter-clockwise seen from the end.
    `shape(i, t, sec)` may bend the outline per ring.
    """
    rows = np.asarray(rows, float)
    if rows.shape[1] == 4:
        rows = np.hstack([rows, rows[:, 3:4], rows[:, 3:4]])
    elif rows.shape[1] == 5:
        rows = np.hstack([rows, rows[:, 4:5]])
    S = spline(rows, n) if n > 1 else rows
    C, R = S[:, :3], np.maximum(S[:, 3:], 0)
    T, sd, up = frames(C, side)
    sec = ring(segs) if section is None else np.asarray(section, float)
    segs = len(sec)
    arc = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(C, axis=0), axis=1))])
    arc /= max(arc[-1], 1e-9)
    V, uv = [], []
    F = []
    point = R[-1].max() < 1e-4
    m = len(C) - 1 if point else len(C)
    u0, v0, u1, v1 = uvbox
    for i in range(m):
        q = sec if shape is None else shape(i, arc[i], sec.copy())
        h = np.where(q[:, 1] >= 0, R[i, 1], R[i, 2])
        P = C[i] + q[:, :1] * R[i, 0] * sd[i] + (q[:, 1] * h)[:, None] * up[i]
        V.append(P)
        uv.append(np.stack([u0 + (u1 - u0) * np.abs(np.linspace(-1, 1, segs, endpoint=False)), np.full(segs, v0 + (v1 - v0) * arc[i])], 1))
    V = list(np.vstack(V))
    uv = list(np.vstack(uv))
    for i in range(m - 1):
        for j in range(segs):
            a, b = i * segs + j, i * segs + (j + 1) % segs
            c, d = a + segs, b + segs
            F += [[a, b, d], [a, d, c]]
    F = [[x, z, y] for x, y, z in F]
    if point:
        k = len(V)
        V.append(C[-1])
        uv.append([(u0 + u1) / 2, v1])
        o = (m - 1) * segs
        F += [[o + j, k, o + (j + 1) % segs] for j in range(segs)]
    elif tip:
        k = len(V)
        V.append(C[-1])
        uv.append([(u0 + u1) / 2, v1])
        o = (m - 1) * segs
        F += [[o + j, k, o + (j + 1) % segs] for j in range(segs)]
    if base:
        k = len(V)
        V.append(C[0])
        uv.append([(u0 + u1) / 2, v0])
        F += [[k, j, (j + 1) % segs] for j in range(segs)]
    p = Part(mat, np.array(V), np.array(F), uv=np.array(uv), ol=ol, crease=crease, tag=tag)
    return outward(p)


def outward(p):
    """Make a closed piece face outwards."""
    a, b, c = p.V[p.F[:, 0]], p.V[p.F[:, 1]], p.V[p.F[:, 2]]
    if (np.cross(a, b) * c).sum() < 0:
        p.F = p.F[:, ::-1].copy()
        p.N = -p.N
    return p


def facing(V, F, c):
    """Turn open pieces so that they look away from the point c."""
    fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    return F[:, ::-1] if ((V[F].mean(1) - c) * fn).sum() < 0 else F


def claw(mat, base, direction, length, r, curve=0.5, down=(0, 0, -1), segs=6, rings=4, uvbox=(0, 0, 1, 1), flat=1.0, tag='claw'):
    """A curved claw, horn tip or tooth that starts inside the skin."""
    d = unit(direction)
    dn = unit(np.asarray(down, float) - (np.asarray(down, float) @ d) * d)
    t = np.linspace(0, 1, rings + 1)
    C = np.asarray(base, float) + d * (t * length)[:, None] + dn * (curve * length * t ** 2)[:, None]
    rr = r * (1 - t ** 1.6)
    rr[-1] = 0
    sd = np.cross(d, dn)
    return tube(mat, np.column_stack([C, rr * flat, rr, rr]), segs, side=sd, uvbox=uvbox, crease=70, tag=tag)


def sphere_patch(c, r, gaze, up, half_u, half_v, nu, nv, dome=0.0):
    """Part of a ball around the gaze direction: angles in degrees left/right and up/down."""
    g = unit(gaze)
    s = unit(np.cross(g, up))
    w = np.cross(s, g)
    a = np.radians(np.linspace(-half_u, half_u, nu + 1))
    b = np.radians(np.linspace(-half_v, half_v, nv + 1))
    V = []
    for bb in b:
        for aa in a:
            V.append(np.asarray(c) + r * (np.cos(bb) * (np.cos(aa) * g + np.sin(aa) * s) + np.sin(bb) * w))
    F = []
    for j in range(nv):
        for i in range(nu):
            p, q = j * (nu + 1) + i, j * (nu + 1) + i + 1
            F += [[p, q, q + nu + 1], [p, q + nu + 1, p + nu + 1]]
    return np.array(V), facing(np.array(V), np.array(F), np.asarray(c, float)), s, w


def disc_cap(c, r, gaze, up, ang, rings, segs, squash=1.0):
    """Round cap of a ball, for the iris. Returns vertices, faces and flat coordinates (-1..1)."""
    g = unit(gaze)
    s = unit(np.cross(g, up))
    w = np.cross(s, g)
    V, q = [np.asarray(c) + r * g], [[0, 0]]
    for i in range(1, rings + 1):
        a = np.radians(ang) * i / rings
        for j in range(segs):
            t = 2 * np.pi * j / segs
            V.append(np.asarray(c) + r * (np.cos(a) * g + np.sin(a) * (np.cos(t) * s + np.sin(t) * w * squash)))
            q.append([i / rings * np.cos(t), i / rings * np.sin(t)])
    F = [[0, 1 + j, 1 + (j + 1) % segs] for j in range(segs)]
    for i in range(1, rings):
        o, p = 1 + (i - 1) * segs, 1 + i * segs
        for j in range(segs):
            k = (j + 1) % segs
            F += [[o + j, p + j, p + k], [o + j, p + k, o + k]]
    return np.array(V), facing(np.array(V), np.array(F), np.asarray(c, float)), np.array(q)


def lid(mat, c, r, gaze, up, edge, back, half, nu=8, nv=3, thick=0.0025, sign=1, uv=None, tag='lid', at=None, sink=0.15):
    """Eyelid: a gore of a ball that turns around the eye.

    `edge(a)` gives the height of the free rim in degrees over the angle a (degrees, + is outward),
    `back` is where the lid disappears into the head (a height or a function of the angle), `half` how far it reaches to
    both sides. `at` names the angles of its stations instead, `sink` says which part of its thickness it loses towards its back.
    """
    g = unit(gaze)
    s = unit(np.cross(g, up))
    w = np.cross(s, g)
    a = np.linspace(-half, half, nu + 1) if at is None else np.asarray(at, float)
    nu, run = len(a) - 1, (a - a[0]) / (a[-1] - a[0])
    n = nv + 2                                  # rim inside, rim outside, then up to where it disappears
    end = back if callable(back) else lambda aa: back

    def at(aa, k):
        e, f = edge(aa), max(k - 1, 0) / nv
        psi, rr = (e, r - thick * 1.2) if k == 0 else (e + (end(aa) - e) * f, r + thick * (1.0 - sink * f))
        ar, pr = np.radians(aa), np.radians(psi)
        return np.asarray(c) + rr * (np.cos(ar) * (np.cos(pr) * g + np.sin(pr) * w) + np.sin(ar) * s)
    # closed: a ring per station and a point at both corners of the eye
    V = [at(a[0], 1)] + [at(aa, k) for aa in a[1:-1] for k in range(n)] + [at(a[-1], 1)]
    q = [[0, .3]] + [[run[i + 1], (0, .3, 1)[k] if nv == 1 else k / (nv + 1)] for i in range(nu - 1) for k in range(n)] + [[1, .3]]
    e = len(V) - 1
    o = 1 + (nu - 2) * n
    F = [[0, 1 + k, 1 + (k + 1) % n] for k in range(n)] + [[e, o + (k + 1) % n, o + k] for k in range(n)]
    for i in range(nu - 2):
        for k in range(n):
            x, y = 1 + i * n + k, 1 + i * n + (k + 1) % n
            F += [[x, x + n, y + n], [x, y + n, y]]
    F, V = np.array(F), np.array(V)
    fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    if ((V[F].mean(1) - V.mean(0)) * fn).sum() < 0:
        F = F[:, ::-1]
    return Part(mat, V, F, uv=np.array(q), crease=60, tag=tag)


def lash(c, r, gaze, up, edge, half, nu=8, width=9.0, lift=0.004, sign=1, wing=0.0, tag='lash'):
    """Dark line that follows the rim of the upper lid."""
    g = unit(gaze)
    s = unit(np.cross(g, up))
    w = np.cross(s, g)
    a = np.linspace(-half, half, nu + 1)
    V = []
    for k in range(3):
        for i, aa in enumerate(a):
            t = (i / nu) * 2 - 1
            taper = np.sqrt(max(0.0, 1 - abs(t) ** 3)) * 0.9 + 0.1
            e = edge(aa)
            psi = e + (-1.0 if k == 0 else (width * taper * 0.55 if k == 1 else width * taper))
            rr = r + (0.0 if k == 0 else (lift if k == 1 else lift * 0.3))
            ar, pr = np.radians(aa + wing * max(0, t) ** 3), np.radians(psi)
            V.append(np.asarray(c) + rr * (np.cos(ar) * (np.cos(pr) * g + np.sin(pr) * w) + np.sin(ar) * s))
    F, n = [], nu + 1
    for k in range(2):
        for i in range(nu):
            p, q = k * n + i, k * n + i + 1
            F += [[p, q, q + n], [p, q + n, p + n]]
    F, V = np.array(F), np.array(V)
    fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    if ((V[F].mean(1) - c) * fn).sum() < 0:
        F = F[:, ::-1]
    return Part('eyelash', V, F, crease=80, tag=tag)
