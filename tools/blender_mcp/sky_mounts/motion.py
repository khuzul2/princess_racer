"""Animation: turns per bone in the axes of the resting mount, wing strokes, folded wings, planted feet.

Axes as in Blender: x right, y forward, z up. A turn about +x lifts the nose or swings a leg forward,
about +y leans to the right, about +z looks to the left. Angles are degrees, one value per frame.
"""
import numpy as np
from .shapes import unit

X, Y, Z = np.eye(3)
M = np.diag([-1.0, 1, 1])


def about(axis, deg):
    """Rotation matrices around one axis (or one axis per frame)."""
    d = np.atleast_1d(np.radians(np.asarray(deg, float)))
    a = np.broadcast_to(unit(np.asarray(axis, float)), d.shape + (3,))
    c, s = np.cos(d), np.sin(d)
    K = np.zeros(d.shape + (3, 3))
    K[..., 0, 1], K[..., 0, 2], K[..., 1, 0] = -a[..., 2], a[..., 1], a[..., 2]
    K[..., 1, 2], K[..., 2, 0], K[..., 2, 1] = -a[..., 0], -a[..., 1], a[..., 0]
    return np.eye(3) + s[..., None, None] * K + (1 - c)[..., None, None] * (K @ K)


def to_quat(R):
    R = np.asarray(R, float)
    m = R.reshape(-1, 3, 3)
    q = np.empty((len(m), 4))
    t = np.stack([1 + m[:, 0, 0] - m[:, 1, 1] - m[:, 2, 2], 1 - m[:, 0, 0] + m[:, 1, 1] - m[:, 2, 2], 1 - m[:, 0, 0] - m[:, 1, 1] + m[:, 2, 2], 1 + m[:, 0, 0] + m[:, 1, 1] + m[:, 2, 2]], 1)
    k = t.argmax(1)
    for c in range(4):
        i = k == c
        if not i.any():
            continue
        n, u = m[i], .5 / np.sqrt(t[i, c])
        if c == 0:
            v = [t[i, 0], n[:, 0, 1] + n[:, 1, 0], n[:, 0, 2] + n[:, 2, 0], n[:, 2, 1] - n[:, 1, 2]]
        elif c == 1:
            v = [n[:, 0, 1] + n[:, 1, 0], t[i, 1], n[:, 1, 2] + n[:, 2, 1], n[:, 0, 2] - n[:, 2, 0]]
        elif c == 2:
            v = [n[:, 0, 2] + n[:, 2, 0], n[:, 1, 2] + n[:, 2, 1], t[i, 2], n[:, 1, 0] - n[:, 0, 1]]
        else:
            v = [n[:, 2, 1] - n[:, 1, 2], n[:, 0, 2] - n[:, 2, 0], n[:, 1, 0] - n[:, 0, 1], t[i, 3]]
        q[i] = np.stack(v, 1) * u[:, None]
    return q.reshape(R.shape[:-2] + (4,))


def from_quat(q):
    x, y, z, w = np.moveaxis(q / np.linalg.norm(q, axis=-1, keepdims=True), -1, 0)
    return np.stack([1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), 2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w),
                     2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)], -1).reshape(q.shape[:-1] + (3, 3))


def slerp(A, B, k):
    """Between rotations A and B, k = 0..1 per frame."""
    a, b = np.broadcast_arrays(to_quat(A), to_quat(B))
    k = np.broadcast_to(np.asarray(k, float), a.shape[:-1])[..., None]
    c = (a * b).sum(-1, keepdims=True)
    b, c = np.where(c < 0, -b, b), np.clip(np.abs(c), 0, 1)
    h = np.arccos(c)
    s = np.sin(h)
    far = s > 1e-5
    u = np.where(far, np.sin((1 - k) * h) / np.where(far, s, 1), 1 - k)
    v = np.where(far, np.sin(k * h) / np.where(far, s, 1), k)
    return from_quat(u * a + v * b)


def basis(d, n):
    """Frame from a direction and a rough normal."""
    d = unit(np.asarray(d, float))
    n = np.asarray(n, float)
    n = unit(n - (n * d).sum(-1, keepdims=True) * d)
    return np.stack([d, np.cross(n, d), n], -1)


class Curve:
    """Smooth curve through keys. Loops when `length` is given."""
    def __init__(self, t, v, length=None, soft=0.0):
        self.t, self.v, self.L, self.soft = np.asarray(t, float), np.asarray(v, float), length, soft

    def __call__(self, x):
        x = np.asarray(x, float)
        t, v = self.t, self.v
        if self.L:
            t = np.concatenate([t[-2:] - self.L, t, t[:2] + self.L])
            v = np.concatenate([v[-2:], v, v[:2]])
            x = np.mod(x - self.t[0], self.L) + self.t[0]
        h = np.diff(t)
        s = np.diff(v) / h
        m = np.zeros(len(t))
        m[1:-1] = (s[:-1] * h[1:] + s[1:] * h[:-1]) / (h[1:] + h[:-1])
        # no overshoot past a key that is a turning point
        m[1:-1] = np.where(s[:-1] * s[1:] <= 0, m[1:-1] * .25, m[1:-1])
        i = np.clip(np.searchsorted(t, x, side='right') - 1, 0, len(h) - 1)
        u = np.clip((x - t[i]) / h[i], 0, 1)
        return ((1 + 2 * u) * (1 - u) ** 2 * v[i] + u * (1 - u) ** 2 * h[i] * m[i] + u * u * (3 - 2 * u) * v[i + 1] + u * u * (u - 1) * h[i] * m[i + 1])


def soften(a, sigma, loop=True):
    """Gaussian smoothing over frames; the last frame of a loop repeats the first."""
    n = int(np.ceil(sigma * 3))
    k = np.exp(-.5 * (np.arange(-n, n + 1) / sigma) ** 2)
    k /= k.sum()
    if loop:
        b = a[:-1]
        c = sum(w * np.roll(b, j, 0) for w, j in zip(k, range(-n, n + 1)))
        return np.concatenate([c, c[:1]])
    p = np.concatenate([np.repeat(a[:1], n, 0), a, np.repeat(a[-1:], n, 0)])
    return sum(w * p[n + j:len(p) - n + j] for w, j in zip(k, range(-n, n + 1)))


class Motion:
    def __init__(self, rig, seconds, fps=60):
        self.rig, self.fps, self.L = rig, fps, float(seconds)
        self.n = int(round(seconds * fps)) + 1
        self.t = np.arange(self.n) / fps
        self.D = np.tile(np.eye(3), (self.n, len(rig.names), 1, 1))
        self.move = np.zeros((self.n, len(rig.names), 3))
        self.size = np.ones((self.n, len(rig.names), 3))     # stretch along the three axes of a bone (the second runs along it), only for bones without children

    def keys(self, t, v, lag=0.0, soft=2.0):
        """Looping curve through keys at the times t (seconds)."""
        return soften(Curve(t, v, self.L)(self.t - lag), soft)

    def wave(self, amp, phase=0.0, k=1):
        return amp * np.sin(2 * np.pi * (k * self.t / self.L - phase))

    def turn(self, bone, x=0.0, y=0.0, z=0.0):
        i = self.rig.idx[bone]
        for a, d in ((X, x), (Y, y), (Z, z)):
            if np.any(np.asarray(d) != 0):
                self.D[:, i] = self.D[:, i] @ about(a, np.broadcast_to(d, (self.n,)))

    def both(self, name, x=0.0, y=0.0, z=0.0, lag=0.0):
        """Same turn on both sides, mirrored; the left side may lag by some seconds."""
        s = int(round(lag * self.fps))
        late = lambda a: np.broadcast_to(a, (self.n,)) if not s else np.concatenate([np.roll(np.broadcast_to(a, (self.n,))[:-1], s), np.roll(np.broadcast_to(a, (self.n,))[:-1], s)[:1]])
        put = lambda k: name.replace('*', k) if '*' in name else name + '_' + k
        self.turn(put('R'), x, y, z)
        self.turn(put('L'), late(x), -late(y), -late(z))

    def set(self, bone, D):
        self.D[:, self.rig.idx[bone]] = D

    def chain(self, bone):
        i, c = self.rig.idx[bone], []
        while i >= 0:
            c.append(i)
            i = self.rig.par[i]
        return c[::-1]

    def acc(self, bone):
        """Turn of the bone against its rest pose, in the axes of the mount."""
        A = np.tile(np.eye(3), (self.n, 1, 1))
        for i in self.chain(bone):
            A = A @ self.D[:, i]
        return A

    def pos(self, bone, off=None):
        """Place of the bone (or of a point that is fixed to it)."""
        r = self.rig
        A, p, q = np.tile(np.eye(3), (self.n, 1, 1)), np.zeros((self.n, 3)), np.zeros(3)
        for i in self.chain(bone):
            p = p + np.einsum('tij,tj->ti', A, r.p[i] - q + self.move[:, i])
            A, q = A @ self.D[:, i], r.p[i]
        return p if off is None else p + np.einsum('tij,j->ti', A, np.asarray(off, float) - q)

    # ------------------------------------------------------------ legs and tail
    def plant(self, upper, lower, foot, goal=None):
        """Two-bone solve: the joint `foot` stays at goal (default: its rest place), the foot keeps its angle."""
        r = self.rig
        a0, b0, c0 = (r.p[r.idx[k]] for k in (upper, lower, foot))
        goal = np.tile(c0, (self.n, 1)) if goal is None else np.broadcast_to(goal, (self.n, 3))
        A = self.acc(r.names[r.par[r.idx[upper]]])
        a = self.pos(upper)
        l1, l2 = np.linalg.norm(b0 - a0), np.linalg.norm(c0 - b0)
        d = goal - a
        L = np.clip(np.linalg.norm(d, axis=1), abs(l1 - l2) + 1e-4, l1 + l2 - 1e-5)
        e = unit(d)
        pole = np.einsum('tij,j->ti', A, (b0 - a0) - ((b0 - a0) @ unit(c0 - a0)) * unit(c0 - a0))
        pole = unit(pole - (pole * e).sum(1, keepdims=True) * e)
        c = np.clip((l1 ** 2 + L ** 2 - l2 ** 2) / (2 * l1 * L), -1, 1)
        knee = a + (e * c[:, None] + pole * np.sqrt(1 - c ** 2)[:, None]) * l1
        side = np.cross(unit(b0 - a0), unit(c0 - b0))
        side = side if np.linalg.norm(side) > 1e-3 else X
        s1 = np.cross(knee - a, goal - knee)
        s1 = np.where(np.linalg.norm(s1, axis=1, keepdims=True) > 1e-5, s1, np.einsum('tij,j->ti', A, side))
        W1 = basis(knee - a, s1) @ basis(b0 - a0, side).T
        W2 = basis(goal - knee, s1) @ basis(c0 - b0, side).T
        self.set(upper, A.transpose(0, 2, 1) @ W1)
        self.set(lower, W1.transpose(0, 2, 1) @ W2)
        self.set(foot, W2.transpose(0, 2, 1))

    def aim(self, names, end, pitch, yaw=0.0, against=None):
        """Point the links of a chain: pitch = degrees above the horizontal (towards the back), yaw = to the left.

        pitch and yaw are frames x links. Turns are measured in the axes of the bone `against`.
        """
        r = self.rig
        P = [r.p[r.idx[k]] for k in names] + [np.asarray(end, float)]
        ref = self.acc(against) if against else np.tile(np.eye(3), (self.n, 1, 1))
        A = self.acc(r.names[r.par[r.idx[names[0]]]])
        pitch, yaw = np.broadcast_to(pitch, (self.n, len(names))), np.broadcast_to(yaw, (self.n, len(names)))
        for k, b in enumerate(names):
            d0 = unit(P[k + 1] - P[k])
            a, y = np.radians(pitch[:, k]), np.radians(yaw[:, k])
            d = np.stack([-np.cos(a) * np.sin(y), -np.cos(a) * np.cos(y), np.sin(a)], 1)
            W = ref @ basis(d, np.tile(Z, (self.n, 1)) + 1e-6) @ basis(d0, Z).T
            self.set(b, A.transpose(0, 2, 1) @ W)
            A = W

    # ------------------------------------------------------------ result
    def clip(self):
        """Local turns, places and stretch for the exporter: (frames, joints, 3, 3), (frames, joints, 3) and (frames, joints, 3)."""
        r = self.rig
        J = r.joints
        R = np.empty((self.n, len(J), 3, 3))
        p = np.empty((self.n, len(J), 3))
        for k, i in enumerate(J):
            Rp, pp = (np.eye(3), np.zeros(3)) if r.par[i] < 0 else (r.R[r.par[i]], r.p[r.par[i]])
            R[:, k] = Rp.T @ self.D[:, i] @ r.R[i]
            p[:, k] = (r.p[i] - pp + self.move[:, i]) @ Rp
        R[-1], p[-1] = R[0], p[0]
        s = self.size[:, J].copy()
        s[-1] = s[0]
        return R, p, s

    def skin(self, frames=None):
        """Skinning matrices (frames, joints, 3, 4) from rest to pose, for previews and measurements."""
        r = self.rig
        f = np.arange(self.n) if frames is None else np.asarray(frames)
        A, q = {}, {}
        for i in range(len(r.names)):
            D = self.D[f, i]
            if r.par[i] < 0:
                A[i], q[i] = D, r.p[i] + self.move[f, i]
            else:
                a = r.par[i]
                A[i] = A[a] @ D
                q[i] = q[a] + np.einsum('tij,tj->ti', A[a], r.p[i] - r.p[a] + self.move[f, i])
        for i in np.flatnonzero((self.size[f] != 1).any((0, 2))):
            A[i] = A[i] @ r.R[i] @ (self.size[f, i][:, :, None] * r.R[i].T)
        return np.stack([np.concatenate([A[i], (q[i] - A[i] @ r.p[i])[..., None]], -1) for i in r.joints], 1)


def deform(V, W, S):
    """Skinned places of the vertices for skinning matrices S (frames, joints, 3, 4)."""
    B = np.einsum('vj,tjab->tvab', W, S)
    return np.einsum('tvab,vb->tva', B[..., :3], V) + B[..., 3]


# ---------------------------------------------------------------- feathered wings
class Flap:
    """Pose of both feathered wings from a few curves (degrees, one value per frame, right wing)."""
    def __init__(self, m, wing):
        self.m, self.w = m, wing
        self.n0 = wing.ez
        self.dih = np.degrees(np.arctan2(wing.ex[2], wing.ex[0]))
        r = m.rig
        self.feathers = []
        for name, par, s in wing.fan:
            a = wing.direction(s)[0]
            self.feathers.append((name, par, s, a, np.cos(np.radians(a)) * wing.ex - np.sin(np.radians(a)) * wing.ey))

    def pose(self, up=0.0, back=0.0, twist=0.0, elbow=0.0, wrist=0.0, bend=0.0, hand=0.0, close=0.0, flex=0.0, slot=0.0, wash=0.0, straight=90.0):
        """up: lift of the arm; back: sweep; twist: leading edge up; elbow, wrist: folding in the plane;
        bend, hand: lift of forearm and hand against the arm; close: 0 = fan open, 1 = feathers straight back;
        flex: feather tips bent up; slot: outer halves of the hand's feathers turned like a blind; wash: rear edge lifted."""
        w, n, m = self.w, self.n0, self.m
        up, back, twist, elbow, wrist, bend, hand, close, flex, slot, wash = (np.broadcast_to(np.asarray(k, float), (m.n,)) for k in (up, back, twist, elbow, wrist, bend, hand, close, flex, slot, wash))
        ex, ey = w.ex, w.ey
        B = about(Y, -up) @ about(Z, -back) @ about(X, twist)
        D = {'WingShoulder': B @ about(Y, np.full(m.n, self.dih))}
        D['WingElbow'] = about(n, elbow) @ about(ey, -bend)
        D['WingWrist'] = about(n, -wrist) @ about(ey, -hand)
        for name, par, s, a, d in self.feathers:
            rho = {'WingShoulder': 0 * elbow, 'WingElbow': elbow}.get(par, elbow - wrist)
            goal = (1 - close) * (a + back * .35) + close * straight
            g = a + back - rho - goal
            pr = 'Primary' in name
            k = int(name[-1])
            f = flex * (.25 if pr else .12)
            D[name] = about(n, g) @ about(np.cross(d, n), f + (0 if pr else wash))
            if pr:                                           # only the outer half turns: under the coverts it would cut through them
                D[name.replace('Primary', 'PrimaryTip')] = about(np.cross(d, n), flex * (.55 + .12 * k)) @ about(d, slot)
        return D

    def folded(self, E, W, hand, fan, arm_n=(.8, 0, .6), fore_n=(.96, 0, .28), hand_n=(.985, 0, .17), feather_n=(.98, 0, .2), bend=0.0, trim=None):
        """Wing at rest, given by the places of elbow and wrist. fan: rows (s, direction x, y, z) of the feathers
        along the wing; *_n: where the upper side of each part looks; trim: for every feather bone how far it is turned about
        its shaft and how far its point is lifted (degrees), so that all feathers lie on each other like shingles and none cuts
        through its neighbour or the coverts. Same keys as `pose`, without frames."""
        w = self.w
        S, E0, W0, H0 = w.at(*w.S), w.at(*w.E), w.at(*w.W), w.at(*w.H)
        n = self.n0
        h = unit(np.asarray(E, float) - S)
        e = S + h * np.linalg.norm(E0 - S)
        f = unit(np.asarray(W, float) - e)
        A = {'WingShoulder': basis(h, arm_n) @ basis(E0 - S, n).T, 'WingElbow': basis(f, fore_n) @ basis(W0 - E0, n).T, 'WingWrist': basis(hand, hand_n) @ basis(H0 - W0, n).T}
        D = {'WingShoulder': A['WingShoulder'], 'WingElbow': A['WingShoulder'].T @ A['WingElbow'], 'WingWrist': A['WingElbow'].T @ A['WingWrist']}
        fan, fn = np.asarray(fan, float), np.asarray((0, 0, 0) if feather_n is None else feather_n, float)
        # the arm as it lies now: without `feather_n` every feather lies flat beside its neighbours, along the line of their roots
        knee = [0, w.E[0] * .5, .5 * (w.E[0] + w.W[0]), .5 * (w.W[0] + w.H[0]), w.H[0]]
        ways = np.array([h, h, f, unit(np.asarray(hand, float)), unit(np.asarray(hand, float))])
        sides = np.array([A['WingShoulder'] @ n, A['WingShoulder'] @ n, A['WingElbow'] @ n, A['WingWrist'] @ n, A['WingWrist'] @ n])
        for i, (name, par, s, a, d) in enumerate(self.feathers):
            g = unit(np.array([np.interp(s, fan[:, 0], fan[:, k]) for k in (1, 2, 3)]))
            q = fn if fn.ndim == 1 else np.array([np.interp(s, fan[:, 0], fn[:, k]) for k in range(3)])
            if feather_n is None:
                way, q = (unit(np.array([np.interp(s, knee, X[:, k]) for k in range(3)])) for X in (ways, sides))
                c = np.cross(way, g)
                k = np.linalg.norm(c)                        # feathers that go on in the line of the hand have its upper side
                t = np.clip((k - .12) / .45, 0, 1)
                q = unit(c / max(k, 1e-6) * np.sign(c @ q) * t + q * (1 - t))
            if trim is not None:
                r, l = np.radians(trim[i])
                q = unit(q - g * (q @ g))
                g, q = g * np.cos(l) + q * np.sin(l), q * np.cos(l) - g * np.sin(l)
                q = q * np.cos(r) + np.cross(g, q) * np.sin(r)
            D[name] = A[par].T @ basis(g, q) @ basis(d, n).T
            if 'Primary' in name and bend:
                D[name.replace('Primary', 'PrimaryTip')] = about(np.cross(d, n), bend)
        return D

    def quiver(self, a):
        """Free feather tips tremble in the wind, out of step with each other; a = strength per frame."""
        m = self.m
        for k in range(1, 6):
            d = next(f[4] for f in self.feathers if f[0] == 'WingPrimary%d' % k)
            x = np.cross(d, self.n0)
            for s, sg in (('R', 1), ('L', -1)):
                i = m.rig.idx['WingPrimaryTip%d_%s' % (k, s)]
                m.D[:, i] = m.D[:, i] @ about(x if sg > 0 else x * [1, -1, -1], a * 1.6 * np.sin(2 * np.pi * (5 * m.t - .17 * k - (.3 if sg < 0 else 0))))

    def apply(self, D, fold=None, k=0.0, chest='Chest'):
        """Write the pose to both wings, blended towards the folded one by k (0..1)."""
        m = self.m
        for name in D if fold is None else set(D) | set(fold):
            q = D.get(name, np.eye(3)) if D is not None else np.eye(3)
            if fold is not None:
                q = slerp(q, fold.get(name, np.eye(3)), k)
            q = np.broadcast_to(q, (m.n, 3, 3))
            m.set(name + '_R', q)
            m.set(name + '_L', M @ q @ M)
