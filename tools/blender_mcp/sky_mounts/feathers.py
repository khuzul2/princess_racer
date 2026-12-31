"""Bird wings: one smooth feathered arm and single flight feathers that fan and fold.

Everything is laid out in the plane of the spread wing: s runs from the shoulder outwards,
f runs forward, h is the height above the plane. The +X wing is described, the other one mirrored.
Both sides are painted feather by feather in the same plane, so that every feather keeps its shape.
"""
import numpy as np
from .shapes import unit
from .parts import Part, split_by_crease
from .uvpaint import smoothstep, hash01

# half outline of a feather: place along it, half width
PRIMARY = ((0, .42), (.22, .80), (.50, 1.0), (.79, .72), (.94, .36), (1, 0))
SECONDARY = ((0, .55), (.30, .95), (.68, 1.0), (.89, .77), (.97, .42), (1, 0))
# long points that stand apart like fingers, and broad ones that end in a point
LANCE = ((0, .48), (.34, .97), (.62, .96), (.80, .69), (.92, .35), (1, 0))
LEAF = ((0, .62), (.45, 1.0), (.76, .86), (.91, .48), (1, 0))
ROUND = ((0, .56), (.28, .88), (.52, 1.0), (.68, .92), (.80, .73), (.90, .47), (.97, .19), (1, 0))


def mix(a, b, c=0.0):
    """Shares of the three wing colours."""
    return a, b, c


def row(at, w, l, base, tip, hint, phase, lean=0, **st):
    """One drawn row of coverts for `Wing.paint`."""
    return dict(at=at, width=w, length=l, base=base, tip=tip, hint=hint, phase=phase, lean=lean, turn=20, stray=.30, style=dict(dict(tone=.84, vary=.08, dark=.34, splits=1), **st))


class Wing:
    def __init__(self, root, dihedral, S, E, W, H, panel, flight, roll=(4.5, 8.0), thick=.0016, gap=.0118, stack=.0115, lift=.035, scallop=.036, res=2048, nose=None, slim=99, droop=.010, shapes=(PRIMARY, SECONDARY), end=None, arch=None, sweep=(10, 4, 4), thumb=(), cuff=None):
        """panel: columns from the body to the hand: place on the arm, front edge (s, f), direction of the coverts,
        their length behind the arm, thickness above and below the arm, and how far the column lies in front of the arm.
        The flight feathers grow between the upper and the lower sheet of the arm, which is open at its rear edge;
        `gap` is the distance of both sheets from the plane there, `stack` how far the outer feathers lie below the inner ones.
        flight: (kind, s, direction, length, width) from the tip inwards; direction 0 = outwards, 90 = backwards.
        nose: table (s, half thickness) of a round front edge; slim: how many of the outer primaries have a narrow tip of their own,
        the others are as broad as the secondaries; droop: how far the inner feathers bend down towards their ends; shapes: outlines of both kinds;
        sweep: by how many degrees the feathers curve back towards their points: first and last primary, all others; thumb: small feathers that lie on the
        hand and stand off the front edge at the wrist: (s, direction, length, width, how far behind the front edge they begin).
        cuff: (s, s): up to the first place the arm is a round sleeve over the shoulder, open towards the body, from the second one on it has its own shape."""
        self.plan = dict(S=S, E=E, W=W, H=H, panel=panel, flight=flight, thick=thick, gap=gap, stack=stack, lift=lift, scallop=scallop, droop=droop, nose=nose, end=end, arch=arch, sweep=sweep, thumb=thumb, cuff=cuff)
        self.end, self.arch, self.sweep, self.thumb, self.cuff = end, arch, sweep, thumb, cuff
        self.nose, self.slim, self.droop, self.shapes = None if nose is None else np.array(nose, float).T, slim, droop, dict(primary=shapes[0], secondary=shapes[1])
        self.seat, self.size = None, 1.0
        self.o = np.asarray(root, float)
        d = np.radians(dihedral)
        self.ex, self.ey, self.ez = np.array([np.cos(d), 0, np.sin(d)]), np.array([0, 1.0, 0]), np.array([-np.sin(d), 0, np.cos(d)])
        self.S, self.E, self.W, self.H = [np.asarray(p, float) for p in (S, E, W, H)]
        self.col = np.array([tuple(p) + (0.0,) * (8 - len(p)) for p in panel])
        self.fl = [dict(kind=k, s=s, a=a, l=l, w=w) for k, s, a, l, w in flight]
        for k in ('primary', 'secondary', 'tertial'):
            for i, q in enumerate([q for q in self.fl if q['kind'] == k]):
                q['i'] = i
        self.roll, self.thick, self.gap, self.stack, self.lift, self.scallop, self.res = roll, thick, gap, stack, lift, scallop, res
        c = self.col
        self.A = np.stack([c[:, 0], self.axis(c[:, 0]) + c[:, 7]], 1)
        self.L = c[:, 1:3]
        self.d = self.dir2(c[:, 3])
        self.V = self.A + self.d * c[:, 4:5]
        self.layout()

    def larger(self, k, root, dihedral, primary=1.0, front=None):
        """The same wing `k` times as large on another root; `primary` makes the feathers of the hand longer still. front: other places of the front
        edge for single columns of the panel, before the change of size."""
        q = dict(self.plan, panel=[tuple((front or {}).get(j, x) if i == 2 else x for i, x in enumerate(c)) for j, c in enumerate(self.plan['panel'])])
        plan = {n: q[n] * k for n in ('thick', 'gap', 'stack', 'lift', 'scallop', 'droop')}
        plan['sweep'], plan['thumb'] = q['sweep'], [(s * k, a, l * k, w * k, x * k) for s, a, l, w, x in q['thumb']]
        plan['end'], plan['arch'] = q['end'] and q['end'] * k, q['arch'] and tuple(x * k for x in q['arch'])
        plan['cuff'] = q['cuff'] and tuple(x * k for x in q['cuff'])
        plan['nose'] = None if q['nose'] is None else [(s * k, h * k) for s, h in q['nose']]
        plan.update({n: tuple(x * k for x in q[n]) for n in 'SEWH'})
        plan['panel'] = [tuple(x if i == 3 else x * k for i, x in enumerate(c)) for c in q['panel']]      # only the angles stay
        plan['flight'] = [(kind, s * k, a, l * k * (primary if kind == 'primary' else 1), w * k) for kind, s, a, l, w in q['flight']]
        w = Wing(root, dihedral, roll=self.roll, res=self.res, slim=self.slim, shapes=(self.shapes['primary'], self.shapes['secondary']), **plan)
        w.size = k
        return w

    # ------------------------------------------------------------ places
    def at(self, s, f, h=0.0):
        s, f, h = np.broadcast_arrays(np.asarray(s, float), np.asarray(f, float), np.asarray(h, float))
        return self.o + s[..., None] * self.ex + f[..., None] * self.ey + h[..., None] * self.ez

    def curve(self, s, f):
        """Height of the arched surface that arm and feathers follow. `arch`: how far it falls at which distance behind the bones, and how far it
        rises at which distance outside the wrist. As all feathers lie on the same surface, neighbours do not cross."""
        if not self.arch:
            return 0.0 * np.asarray(s, float)
        fall, back, rise, out = self.arch
        return rise * (np.maximum(np.asarray(s, float) - self.W[0], 0) / out) ** 2 - fall * (np.maximum(self.axis(s) - np.asarray(f, float), 0) / back) ** 2

    def axis(self, s):
        """Line of the bones in the plane of the wing."""
        J = np.array([self.S, self.E, self.W, self.H])
        return np.interp(s, J[:, 0], J[:, 1])

    @staticmethod
    def dir2(a):
        a = np.radians(np.asarray(a, float))
        return np.stack([np.cos(a), -np.sin(a)], -1)

    def direction(self, s):
        """Angle of the flight feathers (0 = outwards, 90 = backwards) and their length at s."""
        k = np.array([(q['s'], q['a'], q['l']) for q in self.fl])
        k = k[np.argsort(k[:, 0])]
        return np.interp(s, k[:, 0], k[:, 1]), np.interp(s, k[:, 0], k[:, 2])

    # ------------------------------------------------------------ bones
    def add_bones(self, r, chest='Chest', count=dict(tertial=2, secondary=4, primary=5)):
        z = (0, -1, 0)
        P = [self.at(*p) for p in (self.S, self.E, self.W, self.H)]
        r.pair('WingShoulder', chest, P[0], P[1] - P[0], z=z)
        r.pair('WingElbow', 'WingShoulder', P[1], P[2] - P[1], z=z)
        r.pair('WingWrist', 'WingElbow', P[2], P[3] - P[2], z=z)
        self.fan = []
        for kind, par in (('tertial', 'WingShoulder'), ('secondary', 'WingElbow'), ('primary', 'WingWrist')):
            s = [q['s'] for q in self.fl if q['kind'] == kind]
            for k, x in enumerate(np.linspace(min(s), max(s), count[kind])):
                self.fan.append(('Wing%s%d' % (kind.capitalize(), k + 1), par, x))
        for n, par, s in self.fan:
            a, l = self.direction(s)
            e = self.dir2(a)
            p = self.at(s, self.axis(s) - .015)
            d = e[0] * self.ex + e[1] * self.ey
            r.pair(n, par, p, d, z=self.ez)
            if 'Primary' in n:
                r.pair(n.replace('Primary', 'PrimaryTip'), n, p + d * l * .5, d, z=self.ez)
        # the visible tip of the wing, for wind trails and the camera
        q = max(self.fl, key=lambda q: q['s'] + q['l'] * np.cos(np.radians(q['a'])))
        e = self.dir2(q['a'])
        d = e[0] * self.ex + e[1] * self.ey
        k = min((abs(s - q['s']), n) for n, _, s in self.fan if 'Primary' in n)[1]
        r.pair('WingTip', k.replace('Primary', 'PrimaryTip'), self.at(q['s'], self.axis(q['s'])) + d * q['l'] * .97, d, z=self.ez)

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
    def layout(self):
        """Places in the texture: both sides of the arm as flat maps, beside them the images of the flight feathers."""
        P = np.vstack([self.L, self.V + self.d * self.scallop * 1.4])
        m = .012
        self.s0, self.f1 = P[:, 0].min() - m, P[:, 1].max() + m
        ds, df = P[:, 0].max() + m - self.s0, self.f1 - P[:, 1].min() + m
        self.k = min(.99 / ds, .335 / df)                    # texture units per metre
        self.top, self.low = (.005, .005), (.010 + df * self.k, .005)
        x0 = self.low[0] + df * self.k + .006
        n = 5
        w = (.995 - x0) / n - .004
        box = lambda i, y0, h: (x0 + i * (w + .004), y0, x0 + i * (w + .004) + w, y0 + h)
        self.box = {}
        for kind, y0, h, a in (('primary', .005, .585, 3), ('secondary', .596, .396, 3)):
            self.box[kind, 0] = [box(i, y0, h) for i in range(a)]
            self.box[kind, 1] = [box(i, y0, h) for i in range(a, n)]
        self.box['tertial', 0], self.box['tertial', 1] = self.box['secondary', 0], self.box['secondary', 1]

    def flat_uv(self, p, side):
        """Texture place of points of the arm (s, f); side 0 = top, 1 = underside."""
        u, v = (self.top, self.low)[side]
        p = np.asarray(p, float)
        return np.stack([u + (self.f1 - p[..., 1]) * self.k, v + (p[..., 0] - self.s0) * self.k], -1)

    def scallops(self):
        """Rounded ends of the great coverts between the columns: two shoulders and a tip."""
        a, b = self.V[:-1], self.V[1:]
        w = np.linalg.norm(b - a, axis=1)
        near = smoothstep(.02, .22, .5 * (self.col[1:, 0] + self.col[:-1, 0]))      # no loose points where the wing comes out of the shoulder
        if self.end:
            near[-1] = 0.0                                                          # and the outermost one ends in a point along the first feather
        e = unit(self.d[:-1] + self.d[1:]) * (self.scallop * np.clip(w / .10, .45, 1.25) * (.15 + .85 * near))[:, None]
        tip = .5 * (a + b) + e
        return a * .76 + b * .24 + e * .60, tip, a * .24 + b * .76 + e * .60

    def arm_part(self, rig, chest='Chest'):
        """Smooth body of the wing: bones, front edge and coverts as a shell with a scalloped rear edge, open for the feathers."""
        A, L, V, g = self.A, self.L, self.V, self.gap
        up, dn, s = self.col[:, 5], self.col[:, 6], self.col[:, 0]
        k = np.array([(q['s'], self.below(q)) for q in self.fl])
        k = k[np.argsort(k[:, 0])]
        gl = g + np.interp(s, k[:, 0], k[:, 1])                      # room for the feathers that lie lower
        dn = np.maximum(dn, gl + .002 * (gl > g + 1e-6))
        n = len(A)
        lerp = lambda a, b, k: a + (b - a) * k
        nose = np.minimum(.30 * (up + dn) * .5, .011) if self.nose is None else np.interp(s, *self.nose)
        g, mid = np.full(n, g), np.zeros(n)
        if self.end:                                                 # the arm closes around the outermost feather
            mid[-1], g[-1], gl[-1], up, dn = -self.stack, self.end, self.end, np.append(up[:-1], self.end * 1.2), np.append(dn[:-1], self.end * 1.2)
        r1 = np.full(n, .66)
        if self.cuff:                                                # a sleeve: full cross-section, closed behind
            q = smoothstep(self.cuff[1], self.cuff[0], s)
            shut = 1 - smoothstep(self.cuff[1] + .06, self.cuff[1], s)
            r1, g, gl = .66 - .52 * q, g * shut, gl * shut
        F0, L = L, L if self.nose is None else L + unit(A - L) * (nose * .8)[:, None]
        rows = [(L, nose, 0, 0), (lerp(L, A, .34), lerp(nose, up, .80), 0, 0), (A, up, 0, 0), (lerp(A, V, .46), lerp(up, g, r1), 0, .42), (V, g, 0, .92),
                (L, -nose * .8, 1, 0), (A, -dn, 1, 0), (lerp(A, V, .46), -lerp(dn, gl, r1), 1, .42), (V, -gl, 1, .92)]
        P, H, SD, K, S = [], [], [], [], []
        for p, h, sd, k in rows:
            P.append(p); H.append(h + mid); SD.append(np.full(n, sd)); K.append(np.full(n, float(k))); S.append(s)
        sm = .5 * (s[1:] + s[:-1])
        ds = np.diff(s)
        for sd, sg, e in ((0, 1, g), (1, -1, gl)):
            for p, h, x in zip(self.scallops(), (1, .90, 1), (.24, .5, .76)):
                P.append(p); H.append(sg * h * (e[:-1] * (1 - x) + e[1:] * x) + mid[:-1] * (1 - x) + mid[1:] * x); SD.append(np.full(n - 1, sd)); K.append(np.ones(n - 1)); S.append(sm + ds * (x - .5) * 1.15)
        if self.nose is not None:
            tip0 = sum(map(len, P))
            P.append(F0); H.append(mid + nose * .1); SD.append(np.zeros(n)); K.append(np.zeros(n)); S.append(s)
        P2, H, SD, K, S = np.vstack(P), np.concatenate(H), np.concatenate(SD), np.concatenate(K), np.concatenate(S)
        H = H + self.curve(P2[:, 0], P2[:, 1])
        F, want, uvside = [], [], []
        r = lambda row, j: row * n + j
        back = lambda j: unit(np.append(V[j] - A[j], 0)) if np.linalg.norm(V[j] - A[j]) > 0 else np.array([0, -1.0, 0])

        def quad(a, b, c, d, w, side):
            F.extend([[a, b, c], [a, c, d]])
            want.extend([w, w])
            uvside.extend([side, side])
        for j in range(n - 1):
            for a, b in ((0, 1), (1, 2), (2, 3), (3, 4)):
                quad(r(a, j), r(a, j + 1), r(b, j + 1), r(b, j), (0, 0, 1), 0)
            for a, b in ((5, 6), (6, 7), (7, 8)):
                quad(r(a, j), r(a, j + 1), r(b, j + 1), r(b, j), (0, 0, -1), 1)
            if self.nose is None:
                quad(r(0, j), r(0, j + 1), r(5, j + 1), r(5, j), -back(j), 2)
            else:                                            # over a line in front of both sheets
                quad(r(0, j), r(0, j + 1), tip0 + j + 1, tip0 + j, -back(j), 2)
                quad(tip0 + j, tip0 + j + 1, r(5, j + 1), r(5, j), -back(j), 2)
            for sd, row, o in ((0, 4, 9 * n), (1, 8, 9 * n + 3 * (n - 1))):
                a, m, b = o + j, o + (n - 1) + j, o + 2 * (n - 1) + j
                w = (0, 0, 1 - 2 * sd)
                for t in ([r(row, j), a, b], [r(row, j), b, r(row, j + 1)], [a, m, b]):
                    F.append(t); want.append(w); uvside.append(sd)
        for j, w in ((0, (-1, 0, 0)), (n - 1, (self.d[-1][1] * -1, self.d[-1][0], 0)))[bool(self.cuff):]:   # both ends; the outer one lies along the first feather
            quad(r(0, j), r(1, j), r(6, j), r(5, j), w, 0)
            if self.nose is not None:
                F.append([tip0 + j, r(0, j), r(5, j)]); want.append(w); uvside.append(0)
            quad(r(1, j), r(2, j), r(2, j), r(6, j), w, 0)
            quad(r(2, j), r(3, j), r(7, j), r(6, j), w, 0)
            quad(r(3, j), r(4, j), r(8, j), r(7, j), w, 0)
        if self.cuff:                                        # the head of the arm bone, which sits in the shoulder joint under the sleeve
            m, turn = len(P2), 2 * np.pi * np.arange(8) / 8
            head = np.array([(0, .046 * np.cos(x), .034 * np.sin(x)) for x in turn] + [(-.035, 0, 0), (.135, 0, 0)])
            P2, H, SD, K, S = np.vstack([P2, head[:, :2]]), np.append(H, head[:, 2]), np.append(SD, np.zeros(10)), np.append(K, np.zeros(10)), np.append(S, head[:, 0])
            for j in range(8):
                out = np.array([0, head[j, 1] + head[(j + 1) % 8, 1], head[j, 2] + head[(j + 1) % 8, 2]])
                for tip in (8, 9):
                    F.append([m + j, m + (j + 1) % 8, m + tip]); want.append(out); uvside.append(0)
        F, want, uvside = np.array(F), np.array(want, float), np.array(uvside)
        ok = (F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2])
        F, want, uvside = F[ok], want[ok], uvside[ok]
        X = np.column_stack([P2, H])
        fn = np.cross(X[F[:, 1]] - X[F[:, 0]], X[F[:, 2]] - X[F[:, 0]])
        flip = (fn * want).sum(1) < 0
        F[flip] = F[flip][:, ::-1]
        Q = self.at(P2[:, 0], P2[:, 1], H)
        uv = np.stack([self.flat_uv(P2[F], 0), self.flat_uv(P2[F], 1)])[np.minimum(uvside, 1) * (uvside == 1), np.arange(len(F))]
        # the rounded front takes a narrow strip in front of the upper side
        front = uvside == 2
        off = np.where(H[F] > 0, .001, .009)
        uv[front] = self.flat_uv(P2[F] + np.stack([0 * off, off], -1), 0)[front]
        # weights: every column follows the arm at its place, the rear half follows the feathers under it
        arm = rig.along(self.at(S, self.axis(np.maximum(S, 0))), ['WingShoulder_R', 'WingElbow_R', 'WingWrist_R'], .26)
        k = smoothstep(.10, -.05, P2[:, 0] if self.cuff else S)[:, None]      # as the skin of the shoulder under it
        arm = arm * (1 - k)
        arm[:, rig.jidx[chest]] += k[:, 0]
        f0 = self.fan[0][2]
        q = (K * smoothstep(f0 - .15, f0 + .03, S))[:, None]
        W = arm * (1 - q) + self.fan_weights(rig, S) * q
        if self.seat:                                        # lays the sleeve on the skin of the shoulder
            Q, W = self.seat(rig, self, Q, F, W)
        return corner_part('wings', Q, F, uv, W, 78, 'arm')

    def below(self, q):
        """How far a feather lies below the plane at its root: the outer primaries lie under the inner ones."""
        if q['kind'] != 'primary':
            return 0.0
        n = sum(k['kind'] == 'primary' for k in self.fl)
        return self.stack * (1 - q['i'] / max(n - 1, 1))

    def look(self, q):
        """Which outline and picture a feather has: only the outer primaries have those of the primaries."""
        return 'primary' if q['kind'] == 'primary' and q['i'] < self.slim else 'secondary'

    def leaf(self, rig, q, image, h0=0.0, up=0.0, bend=0.0, lead=.40):
        """One flight feather: two thin sheets, each with its own painting, that meet at the root and at the point."""
        o = np.asarray(self.shapes[self.look(q)], float)
        t, hw = o[:, 0], o[:, 1] * q['w']
        dt = np.diff(t, prepend=0) * q['l']
        th = np.radians(q['a'] + bend * t)
        tm = np.radians(q['a'] + bend * (t - np.diff(t, prepend=0) * .5))
        cs = q['s'] + np.cumsum(dt * np.cos(tm))
        cf = q.get('f', self.axis(q['s']) - .012 * self.size) - np.cumsum(dt * np.sin(tm))
        h = h0 + up * t * t
        ro = np.sin(np.radians(self.roll[0] + (self.roll[1] - self.roll[0]) * np.clip(t * 1.6, 0, 1)))
        n = len(t) - 1
        P, uv, T, side, xs = [], [], [], [], []
        for sd, sg in ((0, 1), (1, -1)):
            u0, v0, u1, v1 = image[sd]
            for k in range(n):
                for x in (-(1 - lead) * hw[k], lead * hw[k]):
                    e = 0 if k == 0 else sg * self.thick * .5
                    at = cs[k] + np.sin(th[k]) * x, cf[k] + np.cos(th[k]) * x
                    P.append([*at, h[k] + ro[k] * x + e + self.curve(*at)])
                    uv.append([u0 + (u1 - u0) * (x / q['w'] + (1 - lead)), v0 + (v1 - v0) * t[k]])
                    T.append(t[k]); side.append(sg); xs.append(np.sign(x))
            P.append([cs[-1], cf[-1], h[-1] + self.curve(cs[-1], cf[-1])])
            uv.append([u0 + (u1 - u0) * (1 - lead), v1])
            T.append(1.0); side.append(sg); xs.append(0)
        F = []
        for sd in (0, 1):
            b = sd * (2 * n + 1)
            for k in range(n - 1):
                i = b + 2 * k
                F += [[i, i + 1, i + 3], [i, i + 3, i + 2]]
            F += [[b + 2 * n - 2, b + 2 * n - 1, b + 2 * n]]
        P, F, T, side, xs = np.array(P), np.array(F), np.array(T), np.array(side), np.array(xs)
        fn = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
        flip = fn[:, 2] * side[F[:, 0]] < 0
        F[flip] = F[flip][:, ::-1]
        # calm shading: the plane of the wing, a little rounded across the feather
        a = np.interp(T, t, th)
        across = np.sin(a)[:, None] * self.ex + np.cos(a)[:, None] * self.ey
        N = unit(self.ez * side[:, None] + across * (xs * .20 - side * np.interp(T, t, ro) * .8)[:, None])
        W = self.fan_weights(rig, np.full(len(P), q['s']), T)
        return Part('wings', self.at(P[:, 0], P[:, 1], P[:, 2]), F, N, np.array(uv), W, tag=q['kind'])

    def build(self, rig):
        """All parts of the +X wing."""
        out = [self.arm_part(rig)]
        np_ = sum(q['kind'] == 'primary' for q in self.fl)
        for q in self.fl:
            pr = q['kind'] == 'primary'
            i = q['i']
            own = self.look(q)
            img = [self.box[own, sd][(i * 2 + (q['kind'] == 'tertial')) % len(self.box[own, sd])] for sd in (0, 1)]
            x = i / max(np_ - 1, 1)
            up = self.lift * min(1 - x, .75) if pr else -self.droop
            if pr and self.droop > .011:                     # the bend of the inner feathers goes over into the lift of the outer ones
                up = self.lift * min(1 - x, .75) * smoothstep(1, .55, x) - self.droop * smoothstep(.35, 1, x)
            if self.arch:
                up = 0.0
            out.append(self.leaf(rig, q, img, h0=-self.below(q), up=up, bend=self.sweep[0] + (self.sweep[1] - self.sweep[0]) * x if pr else self.sweep[2], lead=.36 + .06 * x if own == 'primary' else .44))
        for i, (s, a, l, w, inset) in enumerate(self.thumb):  # they lie on the upper side of the hand, and only their points reach over the front edge
            f = np.interp(s, self.L[:, 0], self.L[:, 1]) - inset
            q = dict(kind='thumb', s=s, a=a, l=l, w=w, i=99, f=f)
            p = self.leaf(rig, q, [self.box['secondary', sd][i % len(self.box['secondary', sd])] for sd in (0, 1)], h0=np.interp(s, self.col[:, 0], self.col[:, 5]) + .005 + .005 * i, bend=self.sweep[2], lead=.44)
            p.W = np.repeat(rig.along(self.at(np.array([s]), self.axis(np.array([s]))), ['WingShoulder_R', 'WingElbow_R', 'WingWrist_R'], .26), len(p.V), 0)
            out.append(p)
        return out

    def flap(self, m):
        from .motion import Flap
        return Flap(m, self)

    # ------------------------------------------------------------ painting
    def rows(self, dense=8):
        """Smooth columns between front edge, arm and rear edge, for placing painted feathers."""
        from .shapes import spline
        n = len(self.A)
        q = np.linspace(0, n - 1, (n - 1) * dense + 1)
        f = lambda X: np.stack([np.interp(q, np.arange(n), X[:, k]) for k in range(2)], 1)
        s = lambda X: spline(X, dense) if len(X) > 2 else f(X)
        L, A, V = s(self.L), s(self.A), s(self.V)
        return L, A, V

    def paint(self, look):
        """Colour weights (R, G, B of the three wing colours, A light through the feather) and a tone map."""
        r = self.res
        C = Sheet(r)
        L, A, V = self.rows()
        for side, key in ((0, 'top'), (1, 'low')):
            sp = look[key]
            u, v = (self.top, self.low)[side]
            m = C.field(u, v, self.k, self.s0, self.f1, (u - .003, 0, (self.low[0] - .003, self.low[0] + self.low[0] - self.top[0])[side], 1))
            m.fill(sp['ground'], sp.get('ground_tone', .60))
            # great coverts end exactly at the scallops
            a, tip, b = self.scallops()
            g = sp['great']
            for j in reversed(range(len(tip))):              # inner feathers lie over the outer ones
                w = np.linalg.norm(self.V[j + 1] - self.V[j])
                e = unit(self.d[j] + self.d[j + 1])
                ln = min(np.linalg.norm(tip[j] - .5 * (self.A[j] + self.A[j + 1])) * .92, .34)
                x = np.linalg.norm(tip[j] - .5 * (self.V[j] + self.V[j + 1])) / ln
                o = [(0, .72), (.5 * (1 - x), .95), (1 - x, 1.0), (1 - .72 * x, .82), (1 - .40 * x, .53), (1 - .13 * x, .24), (1, 0)]
                m.feather(tip[j] - e * ln, e, ln, w * 1.02, o, g['base'], g['tip'], seed=100 * side + j, **g.get('style', {}))
            for i, row in enumerate(sp['rows']):
                self.paint_row(m, L, A, V, row, seed=1000 * side + 37 * i)
            if 'root' in look:                               # one colour where the wing comes out of the shoulder
                col, s0, s1 = look['root']
                x0, y0, x1, y1 = m.lim
                k = smoothstep(s1, s0, (np.arange(y0, y1) + .5) / r / self.k - v / self.k + self.s0)[:, None, None]
                C.C[y0:y1, x0:x1, :3] = C.C[y0:y1, x0:x1, :3] * (1 - k) + np.asarray(col, float) * k
        for kind, o in self.shapes.items():
            w = np.mean([q['w'] for q in self.fl if self.look(q) == kind and q['kind'] != 'tertial'])
            l = np.mean([q['l'] for q in self.fl if self.look(q) == kind and q['kind'] != 'tertial'])
            for side in (0, 1):
                for i, b in enumerate(self.box[kind, side]):
                    C.image(b, w, l, o, .39 if kind == 'primary' else .44, look['flight', kind, side], seed=i + 10 * side + (50 if kind == 'secondary' else 0))
        return C.maps()

    def paint_row(self, m, L, A, V, row, seed):
        """One row of coverts. at = place of the points between front edge (0) and rear edge (1)."""
        at, wide = row['at'], row['width']
        d1, d2 = np.linalg.norm(A - L, axis=1), np.linalg.norm(V - A, axis=1)
        c = at * (d1 + d2)
        k1, k2 = np.clip(c / d1, 0, 1)[:, None], np.clip((c - d1) / np.maximum(d2, 1e-6), 0, 1)[:, None]
        P = L + (A - L) * k1 + (V - A) * k2
        full = np.max(d1 + d2)
        size = np.clip((d1 + d2) / full, .42, 1.0) ** .8
        # places along the row, closer where the feathers are smaller
        step = np.linalg.norm(np.diff(P, axis=0), axis=1)
        dens = np.concatenate([[0], np.cumsum(step / (wide * .72 * .5 * (size[1:] + size[:-1])))])
        n = int(np.floor(dens[-1]))
        stray = row.get('stray', .1)                          # how far a feather may leave its place in the row
        seat = (np.arange(n + 1) + row.get('phase', .5) + (hash01(np.arange(n + 1), seed, 8) - .5) * 1.2 * stray) * dens[-1] / (n + .5)
        idx = np.interp(seat, dens, np.arange(len(P)))
        g = lambda X: np.stack([np.interp(idx, np.arange(len(P)), X[:, k]) for k in range(X.shape[1])], 1)
        e = g(unit(V - A))
        ang = np.degrees(np.arctan2(-e[:, 1], e[:, 0])) - row.get('lean', 0)
        Q, z = g(P), g(size[:, None])[:, 0]
        for i in reversed(range(len(Q))):
            r1, r2, r3 = hash01(i, seed, 1), hash01(i, seed, 2), hash01(i, seed, 3)
            a = ang[i] + (r1 - .5) * row.get('turn', 12)
            ln = row['length'] * z[i] * (1 + (r2 - .5) * (.15 + stray))
            w = wide * z[i] * (1 + (r3 - .5) * (.08 + .6 * stray))
            e2 = self.dir2(a)
            tip = Q[i] + e2 * (hash01(i, seed, 4) - .5) * 1.1 * stray * ln
            st = dict(row.get('style', {}))
            if hash01(i, seed, 6) < row.get('hint', .3):          # some feathers are only hinted at
                st.update(fade=.65, dark=st.get('dark', .45) * .45)
            m.feather(tip - e2 * ln, e2, ln, w, ROUND, row['base'], row['tip'], seed=seed * 7 + i, **st)


def corner_part(mat, V, F, uv, W, crease, tag, ol=None):
    """Part from a welded mesh with texture places per corner; vertices are doubled only where light, texture or
    outline break. ol: width of the outline per triangle or per corner."""
    V2, F2, N2, src = split_by_crease(V, F, crease)
    ol = np.ones(F.shape) if ol is None else np.asarray(ol, float)
    ol = (ol if ol.ndim == 2 else np.repeat(ol[:, None], 3, 1)).ravel()
    key = np.column_stack([F2.ravel(), np.round(uv.reshape(-1, 2) * 1e5), ol * 100]).astype(np.int64)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    v = F2.ravel()[first]
    return Part(mat, V2[v], inv.ravel().reshape(-1, 3), N2[v], uv.reshape(-1, 2)[first], W[src[v]], ol=ol[first], crease=crease, tag=tag)


# ---------------------------------------------------------------- painting
INK = np.array([.36, .27, .25])          # tone of a drawn line on a feather
SHADE = np.array([.66, .56, .56])        # tone of a cast shadow


class Sheet:
    """Painted wing: weights of the three colours, light through the feather, and a tone that multiplies the colour."""
    def __init__(self, res):
        self.res = res
        self.C = np.zeros((res, res, 4), np.float32)
        self.T = np.ones((res, res, 3), np.float32)
        self.C[..., 0] = 1

    def field(self, u, v, k, s0, f1, box):
        return Field(self, u, v, k, s0, f1, box)

    def image(self, box, w, l, outline, lead, look, seed):
        """One flight feather, seen from above or below, root at the top of the image."""
        r = self.res
        x0, y0, x1, y1 = box
        c0, c1, r0, r1 = max(int(x0 * r) - 3, 0), min(int(np.ceil(x1 * r)) + 3, r), max(int(y0 * r) - 3, 0), min(int(np.ceil(y1 * r)) + 3, r)
        Y, X = np.mgrid[r0:r1, c0:c1] + .5
        t = (Y / r - y0) / (y1 - y0)
        a = (X / r - x0) / (x1 - x0) - (1 - lead)        # -(1-lead) .. lead, 0 = shaft
        o = np.asarray(outline, float)
        hw = np.interp(t, o[:, 0], o[:, 1])
        lim = np.maximum(np.where(a >= 0, lead, 1 - lead) * hw, 1e-3)
        q = np.abs(a) / lim
        d = np.minimum((lim - np.abs(a)) * w, (1 - t) * l * .45)       # metres to the rim
        rng = np.random.default_rng(seed + 5)
        # colour along the feather, a little ragged across
        keys = np.asarray(look['colours'], float)
        tt = t + .035 * q * q + .012 * np.sin(q * 9 + seed)
        col = np.stack([np.interp(tt, keys[:, 0], keys[:, j]) for j in (1, 2, 3)], -1)
        body = look.get('tone', .86)
        T = np.full(t.shape, body)
        T *= 1 - .10 * smoothstep(0, .8, q) * (a < 0)                   # the covered half is darker
        T *= 1 - look.get('root', .36) * smoothstep(look.get('covered', .46), .10, t)
        # barbs run from the shaft to the rim
        g = t * l - np.abs(a) * w * 1.15
        T *= 1 + .011 * np.sin(g * 2 * np.pi / .0125 + 2.2 * np.sin(g * 41 + seed)) + .012 * np.sin(g * 2 * np.pi / .031 + seed)
        # light along the free edge and beside the shaft
        T += .11 * smoothstep(.020, .005, d) * smoothstep(.15, .5, t) * (.55 + .45 * (a > 0))
        T += .09 * smoothstep(.012, .004, np.abs(a * w - .007)) * smoothstep(1, .7, t)
        T = np.clip(T, 0, 1)[..., None] * np.ones(3)
        ink = smoothstep(.0030, .0012, d)
        ink = np.maximum(ink, .75 * smoothstep(.0022, .0009, np.abs(a) * w) * smoothstep(1.0, .80, t))
        for _ in range(look.get('splits', 3)):                          # small gaps where the vane has come apart
            t0, sg, ln = rng.uniform(.45, .93), rng.choice([-1, 1]), rng.uniform(.35, .75)
            cut = (g - (t0 * l - w * .5))
            ink = np.maximum(ink, .9 * smoothstep(.0030, .0008, np.abs(cut)) * (np.sign(a) == sg) * smoothstep(1 - ln, 1, q))
        self.put(slice(r0, r1), slice(c0, c1), np.ones(t.shape, bool), col, T, ink, look.get('glow', .35) * smoothstep(0, .02, d), look.get('ink', INK))

    def put(self, ys, xs, on, col, T, ink, glow, inkc=INK):
        ink = np.clip(ink, 0, 1)[..., None]
        T = T * (1 - ink) + np.asarray(inkc) * ink
        self.C[ys, xs, :3] = np.where(on[..., None], col, self.C[ys, xs, :3])
        self.C[ys, xs, 3] = np.where(on, glow, self.C[ys, xs, 3])
        self.T[ys, xs] = np.where(on[..., None], T, self.T[ys, xs])

    def maps(self):
        """Weights at half the size, tone at full size."""
        r = self.res
        C = self.C.reshape(r // 2, 2, r // 2, 2, 4).mean((1, 3))
        C[..., :3] /= np.maximum(C[..., :3].sum(-1, keepdims=True), 1e-6)
        b = lambda A: np.round(np.clip(A, 0, 1) * 255).astype(np.uint8)
        return b(C), np.dstack([b(self.T), np.full((r, r, 1), 255, np.uint8)])


class Field:
    """Flat part of the sheet where feathers are placed in metres (s, f)."""
    def __init__(self, sheet, u, v, k, s0, f1, box):
        self.S, self.u, self.v, self.k, self.s0, self.f1 = sheet, u, v, k, s0, f1
        r = sheet.res
        self.lim = [int(np.clip(b, 0, 1) * r) for b in box]          # x0, y0, x1, y1 in texels

    def fill(self, weights, tone):
        x0, y0, x1, y1 = self.lim
        self.S.C[y0:y1, x0:x1, :3] = weights
        self.S.T[y0:y1, x0:x1] = np.asarray(tone) * np.ones(3)

    def feather(self, root, e, l, w, outline, base, tip, seed=0, line=.0021, ink=INK, shadow=.011, dark=.45, tone=.84, rim=.13, root_dark=.34, vary=.10, barbs=.028, shaft=.26,
                splits=1, blend=(.35, .95), glow=0.0, fade=0.0, warm=.05, shade=SHADE):
        """Paint one feather over what is there: soft shadow around it, gradient, light rim, drawn line."""
        r = self.S.res
        root, e = np.asarray(root, float), np.asarray(e, float)
        n = np.array([-e[1], e[0]])                       # towards the front edge
        c = np.array([root + n * w, root - n * w, root + e * l + n * w, root + e * l - n * w])
        c = np.vstack([c, c + e * shadow * 1.5])
        x = (self.u + (self.f1 - c[:, 1]) * self.k) * r
        y = (self.v + (c[:, 0] - self.s0) * self.k) * r
        x0, x1 = max(int(x.min()) - 2, self.lim[0]), min(int(x.max()) + 3, self.lim[2])
        y0, y1 = max(int(y.min()) - 2, self.lim[1]), min(int(y.max()) + 3, self.lim[3])
        if x1 <= x0 or y1 <= y0:
            return
        Y, X = np.mgrid[y0:y1, x0:x1] + .5
        s, f = (Y / r - self.v) / self.k + self.s0, self.f1 - (X / r - self.u) / self.k
        ds, df = s - root[0], f - root[1]
        t, a = (ds * e[0] + df * e[1]) / l, ds * n[0] + df * n[1]
        rnd = [hash01(seed, 3, j) for j in range(8)]
        a = a + (rnd[0] - .5) * .10 * w * np.clip(t, 0, 1.2) ** 2          # slightly bent
        o = np.asarray(outline, float)
        hw = np.interp(t, o[:, 0], o[:, 1]) * w * .5
        # distance to the rim: sideways, shortened where the outline runs towards the point
        slope = np.interp(t, .5 * (o[1:, 0] + o[:-1, 0]), np.diff(o[:, 1]) * w * .5 / np.maximum(np.diff(o[:, 0]) * l, 1e-6))
        d = (hw - np.abs(a)) / np.sqrt(1 + slope ** 2)
        inside = (t >= 0) & (t <= 1) & (d >= 0)
        out = np.where(t > 1, np.hypot(np.maximum(np.abs(a) - 0, 0), (t - 1) * l), -d)
        S = self.S
        ys, xs = slice(y0, y1), slice(x0, x1)
        # shadow on the feathers below
        k = (smoothstep(shadow, 0, out) * smoothstep(.25, .6, t) * ~inside * dark)[..., None]
        S.T[ys, xs] *= 1 - k * (1 - np.asarray(shade, float))
        q = np.abs(a) / np.maximum(hw, 1e-4)
        tt = smoothstep(blend[0], blend[1], t + .06 * q * q + .05 * (rnd[1] - .5))[..., None]
        col = np.asarray(base, float) * (1 - tt) + np.asarray(tip, float) * tt
        T = tone * (1 + vary * (rnd[2] - .5) * 2)
        T = T * (1 - root_dark * smoothstep(.72, .22, t))
        T = T + rim * smoothstep(.55, 1.0, t) + .5 * rim * smoothstep(.0085, .0032, d) * smoothstep(.4, .8, t)
        T = T * (1 - .07 * smoothstep(.1, .9, q) * (a < 0))
        g = t * l - np.abs(a) * .8
        b_ = t * l - np.abs(a) * 1.3                     # fine, uneven barbs instead of a few regular ones, which look like the veins of a leaf
        T = T * (1 + barbs * (.45 * np.sin(b_ * 1130 + 2.6 * np.sin(b_ * 71 + seed)) + .35 * np.sin(b_ * 613 + 3 * np.sin(b_ * 47 + 2 * seed)) + .30 * np.sin(np.abs(a) / w * 21 + 4 * t + seed)))
        T = np.clip(T, 0, 1)[..., None] * (1 + warm * (rnd[3] - .5) * np.array([.3, -.5, -1.3]))      # a little warmer or cooler
        i = smoothstep(line, line * .35, d) * (smoothstep(.10, .60, t) * (1 - fade))
        i = np.maximum(i, shaft * smoothstep(line * .7, line * .2, np.abs(a)) * smoothstep(.25, .5, t) * smoothstep(.90, .62, t))
        for j in range(splits):
            t0, sg, ln = .55 + .4 * hash01(seed, j, 11), np.sign(hash01(seed, j, 12) - .5), .35 + .4 * hash01(seed, j, 13)
            i = np.maximum(i, .85 * smoothstep(line, line * .3, np.abs(g - (t0 * l - w * .3))) * (np.sign(a) == sg) * smoothstep(1 - ln, 1, q) * (hash01(seed, j, 14) > .35))
        S.put(ys, xs, inside, col, np.clip(T, 0, 1), i, np.full(t.shape, glow), ink)


def lay_sleeve(wing, C, T, Ws, P, F, W, gap=.010, edge=.007, reach=(-.02, .07), low=.135, fillet=()):
    """Lays the round root of a wing on the skin of the shoulder (points C, triangles T, weights Ws): `edge` above it at its rim, `gap` elsewhere. It
    moves with the skin under it. fillet: points of a second ring, which bends the sleeve out of the skin. Returns the places and weights of the points P of the
    arm, whose triangles are F."""
    import bpy  # noqa: F401 (brings mathutils along)
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons([tuple(c) for c in C], T.tolist())

    def clear(p):
        q, n, i, _ = tree.find_nearest(Vector(p))
        q, n = np.array(q, float), np.array(n, float)
        d = p - q
        return float(np.sign(d @ n) * np.linalg.norm(d)), i, q, n
    E = np.stack([wing.ex, wing.ey, wing.ez], 1)
    a = (P - wing.o) @ E
    at = lambda a: wing.o + E @ a
    rim = np.flatnonzero(a[:, 0] < a[:, 0].min() + 1e-4)
    root = np.flatnonzero((a[:, 0] < reach[1]) & (np.hypot(a[:, 1], a[:, 2]) > .055))      # not the head of the bone inside the shoulder
    for i in root:
        for _ in range(6):                                      # to the nearest place outside the skin
            d, _, q, n = clear(at(a[i]))
            if d >= gap - 1e-5:
                break
            a[i] = E.T @ (q + n * gap * 1.02 - wing.o)
    for i in rim:                                               # the rim goes on along the arm until it lies on the body; below it leaves room for the strap
        while a[i, 0] > -.19 + low * smoothstep(.02, -.06, a[i, 2]) and clear(at(a[i] - (.002, 0, 0)))[0] > edge:
            a[i, 0] -= .002
    for i in rim if fillet else ():                             # where the body curves away from it, the rim comes to the skin
        _, _, q, n = clear(at(a[i]))
        a[i] = E.T @ (q + n * edge - wing.o)
    for i, j in zip(fillet, rim):                               # a second ring close over the skin: from there the sleeve rises in a hollow curve
        while a[i, 0] > a[j, 0] + .012 and clear(at(a[i] - (.002, 0, 0)))[0] > .015:
            a[i, 0] -= .002
    near = [f for f in F if (a[f, 0] < reach[1]).any() and np.isin(f, root).any()]
    for _ in range(8):                                          # nor may the skin come through between the points
        worst = 0
        for f in near:
            for b in ((.5, .5, 0), (0, .5, .5), (.5, 0, .5), (1 / 3, 1 / 3, 1 / 3)):
                d, _, _, n = clear(at(np.array(b) @ a[f]))
                if d < .004:
                    worst += 1
                    a[f] += E.T @ n * (.0045 - d) * .8
        if not worst:
            break
    P, W = np.array([at(x) for x in a]), W.copy()
    for i in root:                                              # as the skin under it
        _, j, q, _ = clear(P[i])
        A = np.column_stack([C[T[j]], np.ones(3)]).T
        b = np.clip(np.linalg.lstsq(A, np.array([*q, 1.0]), rcond=None)[0], 0, 1)
        k = float(smoothstep(reach[1], reach[0], a[i, 0]))
        W[i] = W[i] * (1 - k) + (b / b.sum()) @ Ws[T[j]] * k
    wing.seam = P[rim], np.array([clear(P[i])[3] for i in rim])         # where it ends on the skin, and the way out of the skin there
    return P, W
