"""Bird wings: a closed arm, single flight feathers and rows of coverts that can fan and fold.

Everything is laid out in the plane of the spread wing: s runs from the shoulder outwards,
f runs forward, h is the height above the plane. The +X wing is described, the other one mirrored.
"""
import numpy as np
from .shapes import unit, spline
from .parts import Part, tube
from .uvpaint import smoothstep, shingles, hash01

PRIMARY = ((0, .36), (.14, .80), (.38, 1.0), (.66, .78), (.90, .47), (1, 0))
SECONDARY = ((0, .52), (.34, .98), (.72, .96), (.93, .52), (1, 0))
COVERT = ((0, .66), (.46, 1.0), (.86, .66), (1, 0))


class Wing:
    def __init__(self, root, dihedral, S, E, W, H, arm, primaries, secondaries, coverts, roll=6.0, fold=.003, lift=.035, arch=0.0):
        """arm: rows (s, front, rear, thickness above the plane, thickness below it)."""
        self.o = np.asarray(root, float)
        d = np.radians(dihedral)
        self.ex, self.ey, self.ez = np.array([np.cos(d), 0, np.sin(d)]), np.array([0, 1.0, 0]), np.array([-np.sin(d), 0, np.cos(d)])
        self.S, self.E, self.W, self.H = [np.asarray(p, float) for p in (S, E, W, H)]
        self.arm = np.array([r if len(r) == 5 else (*r, r[3] * .85) for r in arm], float)
        self.pr, self.se, self.cov = primaries, secondaries, coverts
        self.roll, self.crease, self.lift, self.arch = np.radians(roll), fold, lift, arch

    def at(self, s, f, h=0.0):
        s, f, h = np.broadcast_arrays(np.asarray(s, float), np.asarray(f, float), np.asarray(h, float))
        h = h - self.arch * s * s
        return self.o + s[..., None] * self.ex + f[..., None] * self.ey + h[..., None] * self.ez

    def rear(self, s):
        return np.interp(s, self.arm[:, 0], self.arm[:, 2])

    def root(self, s, half, a):
        """Where a flight feather can start without cutting into the rear edge of the arm."""
        x = s + np.linspace(-1, 1, 9) * half * np.sin(np.radians(a))
        y = np.linspace(-1, 1, 9) * half * np.cos(np.radians(a))
        return (self.rear(x) - y).min() - .003

    def front(self, s):
        return np.interp(s, self.arm[:, 0], self.arm[:, 1])

    def direction(self, s):
        """Angle of the flight feathers (0 = outwards, 90 = backwards) and their length at s."""
        k = np.array([(q['s'], q['a'], q['l']) for q in self.flight()])
        k = k[np.argsort(k[:, 0])]
        return np.interp(s, k[:, 0], k[:, 1]), np.interp(s, k[:, 0], k[:, 2])

    def flight(self):
        """All flight feathers from the tip to the body."""
        out = []
        for kind, rows in (('primary', self.pr), ('secondary', self.se)):
            for i, (s, a, l, w) in enumerate(rows):
                out.append(dict(kind=kind, i=i, s=s, a=a, l=l, w=w))
        return out

    # ------------------------------------------------------------ bones
    def pivots(self):
        """Where the bones of the feather fan sit along the arm."""
        n = self.fan
        return n

    def add_bones(self, r, chest='Chest', n_primary=5, n_secondary=4):
        z = (0, -1, 0)
        P = [self.at(*p) for p in (self.S, self.E, self.W, self.H)]
        r.pair('WingShoulder', chest, P[0], P[1] - P[0], z=z)
        r.pair('WingElbow', 'WingShoulder', P[1], P[2] - P[1], z=z)
        r.pair('WingWrist', 'WingElbow', P[2], P[3] - P[2], z=z)
        self.fan = []
        s1 = [q[0] for q in self.pr]
        s2 = [q[0] for q in self.se]
        for k, s in enumerate(np.linspace(min(s2), max(s2), n_secondary)):
            self.fan.append(('WingSecondary%d' % (k + 1), 'WingElbow', s))
        for k, s in enumerate(np.linspace(min(s1), max(s1), n_primary)):
            self.fan.append(('WingPrimary%d' % (k + 1), 'WingWrist', s))
        for n, par, s in self.fan:
            a, l = self.direction(s)
            a = np.radians(a)
            p = self.at(s, self.rear(s) + .02)
            d = np.cos(a) * self.ex - np.sin(a) * self.ey
            r.pair(n, par, p, d, z=self.ez)
            if 'Primary' in n:
                r.pair(n.replace('Primary', 'PrimaryTip'), n, p + d * l * .5, d, z=self.ez)
        for k, s in enumerate((.25 * self.E[0] + .75 * self.W[0], .75 * self.E[0] + .25 * self.W[0])):
            r.pair('WingCovert%d' % (2 - k), 'WingElbow', self.at(s, self.rear(s) + .05, .02), -self.ey, z=self.ez)
        # the visible tip of the wing, for wind trails and the camera
        q = max(self.flight(), key=lambda q: q['s'] + q['l'] * np.cos(np.radians(q['a'])))
        a = np.radians(q['a'])
        d = np.cos(a) * self.ex - np.sin(a) * self.ey
        k = min((abs(s - q['s']), n) for n, _, s in self.fan if 'Primary' in n)[1]
        r.pair('WingTip', k.replace('Primary', 'PrimaryTip'), self.at(q['s'], self.rear(q['s']) + .02) + d * q['l'] * .97, d, z=self.ez)

    def fan_weights(self, rig, s, t=None):
        """Weights of points that belong to a feather rooted at s; t = place along a flight feather."""
        s = np.atleast_1d(np.asarray(s, float))
        W = np.zeros((len(s), len(rig.joints)))
        S = np.array([k[2] for k in self.fan])
        i = np.clip(np.searchsorted(S, s) - 1, 0, len(S) - 2)
        f = np.clip((s - S[i]) / (S[i + 1] - S[i]), 0, 1)
        f = f * f * (3 - 2 * f)
        for side, w in ((0, 1 - f), (1, f)):
            for n in np.unique(i + side):
                m = i + side == n
                name = self.fan[n][0]
                tip = np.zeros(m.sum())
                if t is not None and 'Primary' in name:
                    tip = smoothstep(.30, .80, t[m])
                    W[m, rig.jidx[name.replace('Primary', 'PrimaryTip') + '_R']] += w[m] * tip
                W[m, rig.jidx[name + '_R']] += w[m] * (1 - tip)
        return W

    # ------------------------------------------------------------ geometry
    def feather(self, rig, s, a, l, w, outline, h0=0.0, h1=0.0, bend=0.0, up=0.0, lead=.42, f=None, box=(0, 0, 1, 1), roll=None, stiff=False, tag=''):
        """One feather. a = direction, bend = extra turn towards the tip, h0/h1 = height of root and tip."""
        o = np.asarray(outline, float)
        t, hw = o[:, 0], o[:, 1] * w
        th = np.radians(a + bend * t)
        dt = np.diff(t, prepend=0) * l
        th_m = np.radians(a + bend * (t - np.diff(t, prepend=0) * .5))
        cs = s + np.cumsum(dt * np.cos(th_m))
        cf = (self.root(s, o[0, 1] * w, a) if f is None else f) - np.cumsum(dt * np.sin(th_m))
        h = h0 + (h1 - h0) * t + up * t * t
        # across: + towards the leading edge
        ns, nf = np.sin(th), np.cos(th)
        rl = self.roll if roll is None else np.radians(roll)
        V, uv, T = [], [], []
        u0, v0, u1, v1 = box
        for k in range(len(t) - 1):
            for x in (-(1 - lead) * hw[k], 0.0, lead * hw[k]):
                c = self.crease * (1 if x == 0 else 0)
                V.append(self.at(cs[k] + ns[k] * x, cf[k] + nf[k] * x, h[k] - np.sin(rl) * x + c))
                uv.append([u0 + (u1 - u0) * (x / w + (1 - lead)), v0 + (v1 - v0) * t[k]])
                T.append(t[k])
        V.append(self.at(cs[-1], cf[-1], h[-1]))
        uv.append([u0 + (u1 - u0) * (1 - lead), v1])
        T.append(1.0)
        F = []
        for k in range(len(t) - 2):
            i = 3 * k
            F += [[i, i + 3, i + 4], [i, i + 4, i + 1], [i + 1, i + 4, i + 5], [i + 1, i + 5, i + 2]]
        i, e = 3 * (len(t) - 2), len(V) - 1
        F += [[i, e, i + 1], [i + 1, e, i + 2]]
        V, F, T = np.array(V), np.array(F), np.array(T)
        fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        if (fn @ self.ez).sum() < 0:
            F = F[:, ::-1]
        # calm shading: mostly the plane of the wing, a little of the feather itself
        up_ = self.ez
        N = np.tile(up_, (len(V), 1))
        for k in range(len(V) - 1):
            x = (-1, 0, 1)[k % 3]
            j = k // 3
            side = np.sin(th[j]) * self.ex + np.cos(th[j]) * self.ey
            N[k] = unit(up_ + side * (x * .16 + np.sin(rl) * .8))
        W = self.fan_weights(rig, np.full(len(V), s), None if stiff else T)
        p = Part('wings', V, F, N, np.array(uv), W, tag=tag)
        return p

    def arm_part(self, rig, box, segs=10, chest='Chest'):
        """Closed arm with a round leading edge that runs out thin towards the feathers."""
        A = self.arm
        rows = []
        for s, fr, re, b, c in A:
            rows.append([*self.at(s, .5 * (fr + re)), .5 * (fr - re), b, c])
        e = A[-1]
        rows.append([*self.at(e[0] + .05, .5 * (e[1] + e[2]) - .02), 0, 0, 0])
        a = 2 * np.pi * np.arange(segs) / segs
        c, z = np.cos(a), np.sin(a)
        sec = np.stack([c, z * np.interp(c, [-1, -.5, .4, 1], [.35, .62, 1.0, .9])], 1)
        p = tube('wings', np.array(rows), section=sec, side=(0, 1, 0), crease=80, tag='arm')
        # place around the arm (0 front .. 1 rear, + on top) and along it
        q = p.V - self.o
        s, f, h = q @ self.ex, q @ self.ey, q @ self.ez
        x = np.clip((self.front(s) - f) / np.maximum(self.front(s) - self.rear(s), .03), 0, 1)
        top = (p.N @ self.ez) >= -.05
        u0, v0, u1, v1 = box
        # leading edge in the middle of the patch, top to the right, underside to the left
        p.uv = np.stack([u0 + (u1 - u0) * (.5 + .5 * np.where(top, x, -x)), v0 + (v1 - v0) * np.clip((s - A[0, 0]) / (e[0] + .05 - A[0, 0]), 0, 1)], 1)
        W = rig.along(p.V, ['WingShoulder_R', 'WingElbow_R', 'WingWrist_R'], .30)
        k = smoothstep(.10, -.05, s)
        W *= (1 - k)[:, None]
        W[:, rig.jidx[chest]] += k
        # the rear edge follows the feathers that grow out of it
        r = smoothstep(.55, 1.0, x) * smoothstep(self.fan[0][2] - .05, self.fan[0][2] + .10, s) * .5
        p.W = W * (1 - r)[:, None] + self.fan_weights(rig, s) * r[:, None]
        return p

    def build(self, rig, atlas):
        """All parts of the +X wing."""
        out = [self.arm_part(rig, atlas['arm'])]
        for q in self.flight():
            pr = q['kind'] == 'primary'
            n = len(self.pr) if pr else len(self.se)
            box = atlas[q['kind']][(q['i'] * 2 + (0 if pr else 1)) % len(atlas[q['kind']])]
            x = q['i'] / max(n - 1, 1)
            out.append(self.feather(rig, q['s'], q['a'], q['l'], q['w'], PRIMARY if pr else SECONDARY, box=box, bend=(9 - 5 * x) if pr else 4, h0=.010 - .0034 * min(q['i'], 4) - .0018 * max(q['i'] - 4, 0) if pr else -.013,
                                    up=self.lift * (1 - x) if pr else -.012, lead=.36 + .08 * x if pr else .45, tag=q['kind']))
        for c in self.cov:
            for i, s in enumerate(np.linspace(c['s1'], c['s0'], c['n'])):
                a, l = self.direction(s)
                boxes = atlas[c['paint']]
                dh = c.get('step', 0) * i + (c.get('first', 0) if i == 0 else 0)   # keeps the layers apart
                if c.get('still'):
                    a, l = 88.0, .56
                ln = c['l'] * l * (1 + .10 * (hash01(i, len(out)) - .5))
                out.append(self.feather(rig, s, a, ln, c['w'], COVERT, h0=c['h0'] + dh, h1=c['h1'] + dh, f=self.rear(s) + c['f'], bend=4, box=boxes[(i * 2 + 1) % len(boxes)], stiff=True, tag=c['paint']))
                if c.get('still'):  # close to the body: moves with the upper arm
                    q = out[-1]
                    q.W = rig.along(q.V, ['WingShoulder_R', 'WingElbow_R'], .30)
                    k = smoothstep(.10, -.05, (q.V - self.o) @ self.ex)[:, None]
                    q.W *= 1 - k
                    q.W[:, rig.jidx['Chest']] += k[:, 0]
        return out


# ---------------------------------------------------------------- texture
def grid_boxes(x0, y0, w, h, n, gap=.006):
    """n patches side by side."""
    k = (w + gap) / n
    return [(x0 + i * k, y0, x0 + i * k + k - gap, y0 + h) for i in range(n)]


def draw(img, box, fn, bleed=3):
    """Fill a patch with fn(x -1..1, t 0..1) -> RGBA."""
    r = img.shape[0]
    x0, y0, x1, y1 = box
    c0, c1, r0, r1 = int(x0 * r) - bleed, int(np.ceil(x1 * r)) + bleed, int(y0 * r) - bleed, int(np.ceil(y1 * r)) + bleed
    c0, r0, c1, r1 = max(c0, r // 2), max(r0, 0), min(c1, r), min(r1, r)
    Y, X = np.mgrid[r0:r1, c0:c1] + .5
    x = np.clip((X / r - x0) / (x1 - x0), 0, 1) * 2 - 1
    t = np.clip((Y / r - y0) / (y1 - y0), 0, 1)
    img[r0:r1, c0:c1] = fn(x, t)


def feather_paint(outline, lead, base, tip, dark=1.0, tip_at=(.45, .8), seed=0, size=(.1, .6), splits=2, edge=.004, light=.25, glow=.35):
    """Colours of one feather: base and tip are (R, G, B) weights of the three wing colours.

    size = (width, length) in metres, so that lines keep their thickness.
    """
    o = np.asarray(outline, float)

    def fn(x, t):
        a = (x + 1) * .5 - (1 - lead)      # -(1-lead) .. lead, 0 = shaft
        hw = np.interp(t, o[:, 0], o[:, 1])
        lim = np.where(a >= 0, lead, 1 - lead) * hw
        d = (lim - np.abs(a)) * size[0]    # metres to the rim
        d = np.minimum(d, (1 - t) * size[1] * .5)
        k = smoothstep(*tip_at, t + .05 * np.abs(a) / np.maximum(lim, .05))[..., None]
        c = np.asarray(base, float) * (1 - k) + np.asarray(tip, float) * k
        # fine barbs that run from the shaft to the rim
        b = np.sin((t * size[1] - np.abs(a) * size[0] * .9) * 2 * np.pi / .017 + seed)
        c = c * (1 + .035 * b)[..., None]
        ink = np.zeros_like(t)
        ink = np.maximum(ink, smoothstep(edge, edge * .3, d) * dark)
        rng = np.random.default_rng(seed + 7)
        for _ in range(splits):            # small gaps where the vane has come apart
            t0, sg, ln = rng.uniform(.35, .9), rng.choice([-1, 1]), rng.uniform(.5, .9)
            v = (t - t0) * size[1] - np.abs(a) * size[0] * .9 + .0
            q = np.abs(a) / np.maximum(lim, .02)
            ink = np.maximum(ink, smoothstep(.0045, .001, np.abs(v)) * (np.sign(a) == sg) * smoothstep(1 - ln, 1, q) * .8)
        shaft = smoothstep(.0035, .0012, np.abs(a) * size[0]) * smoothstep(1, .85, t)
        lit = shaft * light + .10 * smoothstep(.02, .006, np.abs(np.abs(a) * size[0] - .008))
        out = np.zeros(t.shape + (4,))
        out[..., :3] = c
        out[..., 1] += lit
        out[..., :3] /= np.maximum(out[..., :3].sum(-1, keepdims=True), 1e-6)
        ink = np.clip(ink, 0, 1)[..., None]
        out[..., :3] = out[..., :3] * (1 - ink) + np.array([0, 0, 1.0]) * ink
        out[..., 3] = glow * smoothstep(0, .02, d)
        return out
    return fn


def arm_paint(rows_top, rows_low, length, chord, n_top=5, n_low=5, dark=.75, edge=.12):
    """Small coverts on the arm. x < 0 is the underside, 0 the leading edge, x > 0 the top."""
    def fn(x, t):
        q = np.abs(x)
        out = np.zeros(x.shape + (4,))
        for top in (True, False):
            m = (x >= 0) == top
            rows, n = (rows_top, n_top) if top else (rows_low, n_low)
            R, C, T, U, E, S = shingles((q * n).ravel(), (t * length / (chord / n) * .92).ravel(), 1.9, .35, 1.14, .35, 1.7, .62)
            R, C, T, U, E, S = [k.reshape(x.shape) for k in (R, C, T, U, E, S)]
            cell = chord / n
            col = np.asarray(rows, float)[np.clip(R + 1, 0, len(rows) - 1).astype(int)]
            col = col * (1 + .10 * (hash01(R, C, 3) - .5))[..., None]
            col[..., 1] += .16 * smoothstep(.35, .85, T) * smoothstep(.7, .2, np.abs(U))
            col /= col.sum(-1, keepdims=True)
            ink = np.maximum(smoothstep(.0045, .0015, E * cell) * dark, smoothstep(.012, 0, S * cell) * .30)
            if edge > 0:                   # small scales along the leading edge, also where the folded wing stretches it
                k = np.mod(t * length / .026 + (q / edge) ** 2 * .55, 1)
                small = q < edge
                line = np.maximum(smoothstep(.10, .03, np.minimum(k, 1 - k)), smoothstep(.12, .04, np.abs(q / edge - 1)) * .7) * dark * .8
                ink = np.where(small, line, ink)
                col = np.where(small[..., None], np.asarray(rows, float)[0] * (1 - .16 * smoothstep(.9, .3, k))[..., None], col)
            ink = ink[..., None]
            col = col * (1 - ink) + np.array([0, 0, 1.0]) * ink
            out[m, :3] = col[m]
        return out
    return fn
