"""Turns the smooth body into a skinned, textured mesh: zones, weights, texture layout."""
import numpy as np
from . import surface, unfold, uvpaint, rig as rigs
from .shapes import unit
from .parts import Part


class Zone:
    """A stretch of the body: its shapes, the bones along it and its patch in the texture."""
    def __init__(self, name, prims, bones=(), end=None, soft=0.03, joint=0.45, size=1.0, line=None, bias=0.0):
        self.name, self.prims, self.bones, self.end = name, list(prims), list(bones), end
        self.soft, self.joint, self.size, self.line, self.bias = soft, joint, size, line if line is not None else prims[0], bias

    def dist(self, P):
        return np.min([p.dist(P) for p in self.prims], 0)

    def chart(self, P):
        """Texture coordinates in metres; the third value is the width that wraps around, or 0."""
        raise NotImplementedError


class HalfTube(Zone):
    """Middle parts: unrolled from the back (u = 0) to the belly. dome: so much of the front end is unrolled around a point on the line, for a blunt end with a spur."""
    def __init__(self, *a, width=0.7, dome=0.0, **k):
        super().__init__(*a, **k)
        self.width, self.dome = width, dome

    def chart(self, P):
        a, b, c, R, arc, _ = self.line.local(P)
        B = np.where(b >= 0, R[:, 1], R[:, 2])
        f = np.arctan2(np.abs(a) / R[:, 0], b / B) / np.pi
        y = arc + np.where((arc <= 1e-9) | (arc >= self.line.arc[-1] - 1e-9), c, 0)
        if self.dome:
            y0 = self.line.arc[-1] - self.dome
            y = np.where(y > y0, y0 + self.line.rad[-1].mean() * np.arctan2(y - y0, np.maximum(np.hypot(a, b), 1e-4)), y)
        return np.stack([f * self.width, y], 1), 0.0


class Tube(Zone):
    """Limbs: unrolled once around, with the seam on the hidden side."""
    def __init__(self, *a, width=0.4, seam=180.0, **k):
        super().__init__(*a, **k)
        self.width, self.seam = width, np.radians(seam)

    def chart(self, P):
        a, b, c, R, arc, _ = self.line.local(P)
        B = np.where(b >= 0, R[:, 1], R[:, 2])
        f = np.mod(np.arctan2(a / R[:, 0], b / B) - self.seam, 2 * np.pi) / (2 * np.pi)
        return np.stack([f * self.width, arc + np.where((arc <= 1e-9) | (arc >= self.line.arc[-1] - 1e-9), c, 0)], 1), self.width


class Dome(Zone):
    """Heads and paws: flattened outwards from a pole. half=True keeps only the +X side."""
    def __init__(self, *a, centre=(0, 0, 0), axis=(0, 1, 0), up=(0, 0, 1), radius=0.15, half=True, **k):
        super().__init__(*a, **k)
        self.centre, self.axis = np.asarray(centre, float), unit(axis)
        self.up = unit(np.asarray(up, float) - (np.asarray(up, float) @ self.axis) * self.axis)
        self.side = np.cross(self.axis, self.up)
        if self.side[0] < 0:
            self.side = -self.side
        self.radius, self.half = radius, half

    def chart(self, P):
        q = unit(P - self.centre)
        t = np.arccos(np.clip(q @ self.axis, -1, 1))
        s, u = q @ self.side, q @ self.up
        if self.half:
            # as a rectangle: around the axis x away from the pole
            f = np.arctan2(np.abs(s), u)
            return np.stack([f * self.radius, t * self.radius], 1), 0.0
        n = np.maximum(np.hypot(s, u), 1e-9)
        return np.stack([s / n * t, u / n * t], 1) * self.radius, 0.0


class Front(Zone):
    """The blunt end of a loft (snout, chin), seen from ahead: everything beyond `origin` along `axis`."""
    def __init__(self, *a, origin=(0, 0, 0), axis=(0, 1, 0), up=(0, 0, 1), **k):
        super().__init__(*a, **k)
        self.origin, self.axis = np.asarray(origin, float), unit(axis)
        self.up = unit(np.asarray(up, float) - (np.asarray(up, float) @ self.axis) * self.axis)
        self.sd = np.cross(self.axis, self.up)

    def dist(self, P):
        d, a = super().dist(P), (P - self.origin) @ self.axis
        return np.where(a > 0, d - 1e-3, d + 1e-3 + np.maximum(-a, 0))

    def chart(self, P):
        q = P - self.origin
        return np.stack([np.abs(q @ self.sd), -(q @ self.up)], 1), 0.0


class Hollow(Zone):
    """The hollow of an eye with the underside of its brow, seen from below. The patch around it would fold over there and paint both on one place."""
    def __init__(self, name, socket, brow, centre, axis=(1, .15, -.55), reach=.064, **k):
        super().__init__(name, [socket], **k)
        self.brow, self.centre, self.reach, self.axis = brow, np.asarray(centre, float), reach, unit(axis)
        self.sd = unit(np.cross(self.axis, [0, 0, 1.0]))
        self.up = np.cross(self.sd, self.axis)

    def dist(self, P):
        return np.full(len(P), 1e3)                          # takes its triangles itself and gives no weights

    def takes(self, c, n):
        near = (np.linalg.norm(c - self.centre, axis=1) < self.reach) & (n @ self.axis > .22)
        return near & ((np.abs(self.prims[0].dist(c)) < .0075) | ((self.brow.dist(c) < .012) & (n[:, 2] < -.28)))

    def chart(self, P):
        q = P - self.centre
        return np.stack([q @ self.sd, -(q @ self.up)], 1), 0.0


class Cavity(HalfTube):
    """The inside of a mouth: the wall that is left where a loft was cut out, unrolled around that loft."""
    def dist(self, P):
        return np.full(len(P), 1e3)                          # takes its triangles itself and gives no weights

    def takes(self, c, n, h=.002):
        s = self.prims[0]
        return (np.abs(s.dist(c)) < .009) & (s.dist(c + n * h) < s.dist(c - n * h) - .7 * h)


def labels(V, F, zones, plane=None):
    """Zone of every triangle, free of small islands."""
    c = V[F].mean(1)
    D = np.stack([z.dist(c) + z.bias for z in zones], 1)
    lab = np.argmin(D, 1)
    n = unit(np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]))
    for i, z in enumerate(zones):
        if hasattr(z, 'takes'):
            lab[z.takes(c, n)] = i
    # neighbours over edges
    E = {}
    for t, f in enumerate(F):
        for a, b in ((f[0], f[1]), (f[1], f[2]), (f[2], f[0])):
            E.setdefault((min(a, b), max(a, b)), []).append(t)
    nb = [[] for _ in F]
    for ts in E.values():
        if len(ts) == 2:
            nb[ts[0]].append(ts[1])
            nb[ts[1]].append(ts[0])
    for _ in range(6):
        ch = 0
        for t in range(len(F)):
            l = [lab[n] for n in nb[t]]
            if l and l.count(lab[t]) <= 1 and len(l) >= 2:
                m = max(set(l), key=l.count)
                if m != lab[t] and l.count(m) >= 2:
                    lab[t] = m
                    ch += 1
        if not ch:
            break
    # only the largest patch of every zone stays, the rest joins its neighbour
    for _ in range(4):
        comp = np.full(len(F), -1)
        k = 0
        for s in range(len(F)):
            if comp[s] >= 0:
                continue
            st = [s]
            comp[s] = k
            while st:
                t = st.pop()
                for n in nb[t]:
                    if comp[n] < 0 and lab[n] == lab[t]:
                        comp[n] = k
                        st.append(n)
            k += 1
        size = np.bincount(comp)
        big = {}
        for i in range(k):
            l = lab[np.argmax(comp == i)]
            if l not in big or size[i] > size[big[l]]:
                big[l] = i
        ch = 0
        for i in range(k):
            m = comp == i
            l = lab[np.argmax(m)]
            if big[l] == i:
                continue
            o = [lab[n] for t in np.flatnonzero(m) for n in nb[t] if comp[n] != i]
            if o:
                lab[m] = max(set(o), key=o.count)
                ch += 1
        if not ch:
            break
    return lab


def _join_seam(F, q, w, small=10):
    """Few triangles that a seam cuts off from their chart move over to its other side. q: chart places of the corners, w: width of one turn."""
    E = {}
    for t, f in enumerate(F):
        for a, b in ((0, 1), (1, 2), (2, 0)):
            E.setdefault((min(f[a], f[b]), max(f[a], f[b])), []).append((t, a if f[a] < f[b] else b))
    pairs = [(x[0], x[1]) for x in E.values() if len(x) == 2]
    turns = lambda x, y: int(np.round((q[y[0], y[1], 0] - q[x[0], x[1], 0]) / w))      # by how many turns x must move to lie beside y
    for _ in range(4):
        g = np.arange(len(F))

        def root(i):
            while g[i] != i:
                g[i] = g[g[i]]
                i = g[i]
            return i
        for x, y in pairs:
            if not turns(x, y):
                g[root(x[0])] = root(y[0])
        g = np.array([root(i) for i in range(len(F))])
        n, moves = np.bincount(g, minlength=len(F)), {}
        for x, y in pairs + [p[::-1] for p in pairs]:
            i, j = g[x[0]], g[y[0]]
            if i != j and n[i] <= small and n[j] > n[i]:
                v = moves.setdefault(i, {})
                k = turns(x, y)
                v[k] = v.get(k, 0) + 1
        for i, v in moves.items():
            q[g == i, :, 0] += max(v, key=v.get) * w
        if not moves:
            break


def unwrap(V, F, lab, zones):
    """Corner coordinates per triangle, then vertices split along the patch borders."""
    P3 = V[F]
    c = P3.mean(1)
    uv = np.zeros((len(F), 3, 2))
    for i, z in enumerate(zones):
        m = lab == i
        if not m.any():
            continue
        q, w = z.chart(P3[m].reshape(-1, 3))
        q = q.reshape(-1, 3, 2)
        if w > 0:
            qc, _ = z.chart(c[m])
            q[:, :, 0] += np.round((qc[:, None, 0] - q[:, :, 0]) / w) * w
            _join_seam(F[m], q, w)
        uv[m] = q * z.size
    key = np.column_stack([F.ravel(), np.repeat(lab, 3), np.round(uv.reshape(-1, 2) * 4000).astype(int)])
    u, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    inv = inv.ravel()
    return u[:, 0].astype(int), uv.reshape(-1, 2)[first], u[:, 1].astype(int), inv.reshape(-1, 3)


def pack_charts(uv, lab, n, extra=(), W=0.472, H=0.968, pad=0.008):
    """Place all patches on the right half of the texture. `extra` holds further (w, h) boxes."""
    lo = np.array([uv[lab == i].min(0) if (lab == i).any() else [0, 0] for i in range(n)])
    hi = np.array([uv[lab == i].max(0) if (lab == i).any() else [0, 0] for i in range(n)])
    boxes = np.vstack([hi - lo] + [np.asarray(extra, float).reshape(-1, 2)])
    s, pos = uvpaint.pack(boxes, W, H, pad)
    out = np.empty_like(uv)
    for i in range(n):
        m = lab == i
        out[m] = (uv[m] - lo[i]) * s + pos[i] + [0.5 + 0.014, 0.016]
    ex = [(np.array(pos[n + k]) + [0.5 + 0.014, 0.016], np.array(extra[k]) * s) for k in range(len(extra))]
    return out, ex, s


def weights(V, F, zones, rig, special=None, it=3):
    """Zones blend by distance to their shapes, bones blend along each zone."""
    D = np.stack([z.dist(V) for z in zones], 1)
    D = D - D.min(1, keepdims=True)
    S = np.array([z.soft for z in zones])
    g = np.exp(-D / S)
    g[g < 0.02] = 0
    g /= g.sum(1, keepdims=True)
    W = np.zeros((len(V), len(rig.joints)))
    for i, z in enumerate(zones):
        if z.bones:
            W += g[:, i:i+1] * rig.along(V, z.bones, z.joint, z.end)
    W = rigs.smooth(W, surface.edges_of(F), len(V), it)
    if special is not None:
        W = special(V, W, g)
    return W / W.sum(1, keepdims=True)


def body_uv2(V, lo, hi):
    d = hi - lo
    ax = np.abs(V[:, 0]) / max(abs(lo[0]), abs(hi[0]), 1e-6)
    u = (V[:, 1] - lo[1]) / d[1]
    v = (V[:, 2] - lo[2]) / d[2] * 0.88 + 0.10 * (1 - np.minimum(1, ax))
    return np.clip(np.stack([u, v], 1), 0.02, 0.98)


def build(shape, zones, rig, mesh, extra_boxes=(), special=None):
    """Body part for both sides. Returns the part, the layout of the +X side and extra boxes."""
    V, F, plane = mesh
    N = shape.normal(V)
    N[plane, 0] = 0
    N = unit(N)
    W = weights(V, F, zones, rig, special)
    W[plane] = 0.5 * (W[plane] + W[plane][:, rig.twin])
    W = rigs.limit(W)
    W[plane] = 0.5 * (W[plane] + W[plane][:, rig.twin])
    lab = labels(V, F, zones)
    src, uv, vl, G = unwrap(V, F, lab, zones)
    uv = unfold.even_all(V[src], G, uv, vl)
    uv, ex, s = pack_charts(uv, vl, len(zones), extra_boxes)
    half = Part('body', V[src], G, N[src], uv, W[src], tag='body')
    left = half.mirrored(rig.twin)
    return half, left, ex, s
