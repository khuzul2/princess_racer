"""Bird wings: one smooth feathered arm and single flight feathers that fan and fold.

Everything is laid out in the plane of the spread wing: s runs from the shoulder outwards,
f runs forward, h is the height above the plane. The +X wing is described, the other one mirrored.
Both sides are painted feather by feather in the same plane, so that every feather keeps its shape.
"""
import numpy as np
from .shapes import unit
from .parts import Part, split_by_crease
from .surface import Nearest
from .uvpaint import smoothstep, hash01, raster

# half outline of a feather: place along it, half width
PRIMARY = ((0, .42), (.22, .80), (.50, 1.0), (.79, .72), (.94, .36), (1, 0))
SECONDARY = ((0, .55), (.30, .95), (.68, 1.0), (.89, .77), (.97, .42), (1, 0))
# long points that stand apart like fingers, and broad ones that end in a point
LANCE = ((0, .48), (.34, .96), (.58, .95), (.78, .68), (.91, .33), (1, 0))
LEAF = ((0, .62), (.45, 1.0), (.76, .86), (.91, .48), (1, 0))
ROUND = ((0, .56), (.28, .88), (.52, 1.0), (.68, .92), (.80, .73), (.90, .47), (.97, .19), (1, 0))
OVAL = ((0, .56), (.30, .93), (.52, 1.0), (.70, .87), (.84, .58), (.94, .26), (1, 0))      # a soft point
BROAD = ((0, .62), (.44, 1.0), (.73, .89), (.90, .47), (1, 0))      # broad, with a point
PLUME = ((0, .48), (.34, .94), (.62, 1.0), (.84, .86), (.958, .52), (1, 0))      # with round ends: a long one, a broad one, and a finger whose outer half is narrow
LOBE = ((0, .62), (.46, 1.0), (.79, .94), (.945, .56), (1, 0))
FINGER = ((0, .50), (.32, .97), (.52, .97), (.70, .62), (.945, .44), (1, 0))
GREAT = ((0, .70), (.55, 1.0), (.80, .97), (.90, .78), (.97, .42), (1, 0))
THUMB = ((0, .14), (.16, .62), (.44, 1.0), (.74, .82), (.91, .44), (1, 0))      # small feathers on the hand: narrow where they begin, too, for nothing covers their roots
COVER = ((0, .36), (.43, 1.0), (.79, .74), (1, 0))      # single small ones that lie over a fold
SCALLOP = ((.07, .46), (.27, 1.0), (.50, .50), (.73, 1.0), (.93, .46))      # points of the rear edge for the ends of two great coverts: across it, and how far out

FOLLOW = (.70, 1.0)      # how far the coverts go with the flight feathers below them: half way between the arm and their ends, and at their ends
WRIST = .12              # so far beside the wrist feathers share their joints with those on its other side


def mix(a, b, c=0.0):
    """Shares of the three wing colours."""
    return a, b, c


def row(at, w, l, base, tip, hint, phase, lean=0, shape=ROUND, **st):
    """One drawn row of coverts for `Wing.paint`."""
    return dict(at=at, width=w, length=l, base=base, tip=tip, hint=hint, phase=phase, lean=lean, shape=shape, turn=20, stray=.30, style=dict(dict(tone=.84, vary=.08, dark=.34, splits=1), **st))


class Wing:
    def __init__(self, root, dihedral, S, E, W, H, panel, flight, roll=(4.5, 8.0), thick=.0016, gap=.0118, stack=.0115, lift=.035, scallop=.046, res=2048, nose=None, slim=99, droop=.010, shapes=(PRIMARY, SECONDARY), end=None, arch=None, sweep=(10, 4, 4), thumb=(), cuff=None, flare=(.070, .065, .050, .040), covers=()):
        """panel: columns from the body to the hand: place on the arm, front edge (s, f), direction of the coverts,
        their length behind the arm, thickness above and below the arm, and how far the column lies in front of the arm.
        The flight feathers grow between the upper and the lower sheet of the arm, which is open at its rear edge;
        `gap` is the distance of both sheets from the plane there, `stack` how far the outer feathers lie below the inner ones.
        flight: (kind, s, direction, length, width[, how far above the plane of the arm]) from the tip inwards; direction 0 = outwards, 90 = backwards.
        nose: table (s, half thickness) of a round front edge; slim: how many of the outer primaries have a narrow tip of their own,
        the others are as broad as the secondaries; droop: how far the inner feathers bend down towards their ends; shapes: outlines of both kinds;
        sweep: by how many degrees the feathers curve back towards their points: first and last primary, all others; thumb: small feathers that lie on the
        hand and stand off the front edge at the wrist: (s, direction, length, width, how far behind the front edge they begin).
        cuff: (s, s, column): up to the first place the arm is round and closed, from the second one on it has its own shape; it begins with this column of
        the panel, and a sleeve joins it to the skin of the shoulder. flare: how far this sleeve reaches over the skin before, above, behind and below the arm.
        covers: small feathers under the arm that lie over the fold between arm and skin behind the shoulder: (s, f, direction, length, width)."""
        self.plan = dict(S=S, E=E, W=W, H=H, panel=panel, flight=flight, thick=thick, gap=gap, stack=stack, lift=lift, scallop=scallop, droop=droop, nose=nose, end=end, arch=arch, sweep=sweep, thumb=thumb, cuff=cuff, flare=flare, covers=covers)
        self.end, self.arch, self.sweep, self.thumb, self.cuff, self.flare, self.covers = end, arch, sweep, thumb, cuff, flare, covers
        self.least = .002                                                # how far the sleeve at least stays off the skin
        self.coat = self.skin = self.mantle = self.seam = None           # the skin it grows out of (shoulder.Coat), places and tones of its painting, and the feathers on it
        self.nose, self.slim, self.droop, self.shapes = None if nose is None else np.array(nose, float).T, slim, droop, dict(primary=shapes[0], secondary=shapes[1], **({'thumb': THUMB} if thumb else {}))
        self.size = 1.0
        self.o = np.asarray(root, float)
        d = np.radians(dihedral)
        self.ex, self.ey, self.ez = np.array([np.cos(d), 0, np.sin(d)]), np.array([0, 1.0, 0]), np.array([-np.sin(d), 0, np.cos(d)])
        self.S, self.E, self.W, self.H = [np.asarray(p, float) for p in (S, E, W, H)]
        self.col = np.array([tuple(p) + (0.0,) * (8 - len(p)) for p in panel])
        self.fl = [dict(kind=k, s=s, a=a, l=l, w=w, h=sum(h)) for k, s, a, l, w, *h in flight]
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

    def larger(self, k, root, dihedral, primary=1.0, front=None, shapes=None, inner=(), cuff=None, arch=None, thumb=None, covers=None):
        """The same wing `k` times as large on another root; `primary` makes the feathers of the hand longer still. front: other places of the front
        edge for single columns of the panel, before the change of size; shapes: other outlines of the feathers; inner: other innermost feathers; cuff: from which
        place on the arm has its own shape; arch, thumb: another arch, other feathers on the hand; covers: how many of the small feathers over the fold, from the outermost one."""
        q = dict(self.plan, panel=[tuple((front or {}).get(j, x) if i == 2 else x for i, x in enumerate(c)) for j, c in enumerate(self.plan['panel'])])
        q['flight'] = [*q['flight'][:len(q['flight']) - len(inner)], *(('tertial', *x) for x in inner)]
        q['cuff'] = (q['cuff'][0], cuff, q['cuff'][2]) if cuff else q['cuff']
        q['arch'], q['thumb'] = arch or q['arch'], thumb or q['thumb']
        plan = {n: q[n] * k for n in ('thick', 'gap', 'stack', 'lift', 'scallop', 'droop')}
        plan['sweep'], plan['thumb'] = q['sweep'], [(s * k, a, l * k, w * k, x * k) for s, a, l, w, x in q['thumb']]
        plan['covers'] = [(s * k, f * k, a, l * k, w * k) for s, f, a, l, w in q['covers'][:covers]]
        plan['end'], plan['arch'] = q['end'] and q['end'] * k, q['arch'] and tuple(x * k for x in q['arch'])
        plan['cuff'] = q['cuff'] and (q['cuff'][0] * k, q['cuff'][1] * k, q['cuff'][2])
        plan['flare'] = tuple(x * k for x in q['flare'])
        plan['nose'] = None if q['nose'] is None else [(s * k, h * k) for s, h in q['nose']]
        plan.update({n: tuple(x * k for x in q[n]) for n in 'SEWH'})
        plan['panel'] = [tuple(x if i == 3 else x * k for i, x in enumerate(c)) for c in q['panel']]      # only the angles stay
        plan['flight'] = [(kind, s * k, a, l * k * (primary if kind == 'primary' else 1), w * k, *(x * k for x in h)) for kind, s, a, l, w, *h in q['flight']]
        w = Wing(root, dihedral, roll=self.roll, res=self.res, slim=self.slim, shapes=shapes or (self.shapes['primary'], self.shapes['secondary']), **plan)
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
        """Weights of points that belong to a feather rooted at s; t = place along a flight feather. Around the wrist the feathers of forearm and hand share
        their joints: the hand bends over several of them there, or the first one of the hand rises out of the coverts of the forearm."""
        s = np.atleast_1d(np.asarray(s, float))
        arm, hand = ([x for n, _, x in self.fan if ('Primary' in n) == outer] for outer in (False, True))
        wrist = .5 * (max(arm) + min(hand))
        k = .5 * smoothstep(WRIST * self.size, 0, np.abs(s - wrist))[:, None]
        return self.beside(rig, s, t) * (1 - k) + self.beside(rig, 2 * wrist - s, t) * k

    def beside(self, rig, s, t=None):
        """Weights of the two fan joints beside each s."""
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
        roll = 0 if self.nose is None else (self.L[:, 1] + 1.45 * np.interp(self.col[:, 0], *self.nose)).max() - P[:, 1].max()     # the front edge is rolled out
        self.s0, self.f1 = P[:, 0].min() - m, P[:, 1].max() + max(roll, 0) + m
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
        if self.thumb:                                       # below the end of the hand
            end = max(self.L[:, 0].max(), *(q[:, 0].max() for q in self.scallops()[0]))
            assert self.top[1] + (end - self.s0) * self.k < .872, 'no room for the feathers of the thumb'
            for side, u in ((0, self.top[0]), (1, self.low[0])):
                self.box['thumb', side] = [(u + .012 + .064 * i, .876, u + .064 + .064 * i, .992) for i in range(len(self.thumb))]
        u = self.low[0] + .012 + .064 * len(self.thumb)      # beside them under the lower side
        self.box['cover', 1] = [(u + .064 * i, .876, u + .052 + .064 * i, .992) for i in range(min(len(self.covers), 2))]

    def flat_uv(self, p, side):
        """Texture place of points of the arm (s, f); side 0 = top, 1 = underside."""
        u, v = (self.top, self.low)[side]
        p = np.asarray(p, float)
        return np.stack([u + (self.f1 - p[..., 1]) * self.k, v + (p[..., 0] - self.s0) * self.k], -1)

    def scallops(self):
        """Ends of the great coverts between the columns, two to a column: places of their points, and the way they point."""
        a, b = self.V[:-1], self.V[1:]
        w = np.linalg.norm(b - a, axis=1)
        near = smoothstep(.15, .34, .5 * (self.col[1:, 0] + self.col[:-1, 0]))      # no loose points where the wing comes out of the shoulder
        if self.end:
            near[-1] = 0.0                                                          # and the outermost one ends in a point along the first feather
        e = unit(self.d[:-1] + self.d[1:]) * (self.scallop * np.clip(w / .10, .45, 1.25) * (.15 + .85 * near))[:, None]
        return [a * (1 - x) + b * x + e * y for x, y in SCALLOP], unit(e)

    def arm_part(self, rig, chest='Chest'):
        """Smooth body of the wing: bones, front edge and coverts as a shell with a scalloped rear edge, open for the feathers. A sleeve joins it to
        the skin of the shoulder."""
        o = self.cuff[2] if self.cuff else 0                         # the columns before are only painted, the sleeve takes their place
        A, L, V, g, D = self.A[o:], self.L[o:], self.V[o:], self.gap, self.d[o:]
        up, dn, s = self.col[o:, 5], self.col[o:, 6], self.col[o:, 0]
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
        if self.cuff:                                                # near the shoulder the full cross-section, closed behind
            q = smoothstep(self.cuff[1], self.cuff[0], s)
            shut = 1 - smoothstep(self.cuff[1] + .06, self.cuff[1], s)
            r1, g, gl = .66 - .52 * q, g * shut, gl * shut
        F0, L = L, L if self.nose is None else L + unit(A - L) * (nose * .8)[:, None]
        rows = [(L, nose, 0, 0), (lerp(L, A, .34), lerp(nose, up, .80), 0, 0), (A, up, 0, 0), (lerp(A, V, .46), lerp(up, g, r1), 0, FOLLOW[0]), (V, g, 0, FOLLOW[1]),
                (L, -nose * .8, 1, 0), (A, -dn, 1, 0), (lerp(A, V, .46), -lerp(dn, gl, r1), 1, FOLLOW[0]), (V, -gl, 1, FOLLOW[1])]
        P, H, SD, K, S = [], [], [], [], []
        for p, h, sd, k in rows:
            P.append(p); H.append(h + mid); SD.append(np.full(n, sd)); K.append(np.full(n, float(k))); S.append(s)
        sm = .5 * (s[1:] + s[:-1])
        ds = np.diff(s)
        for sd, sg, e in ((0, 1, g), (1, -1, gl)):
            for p, (x, y) in zip(self.scallops()[0], SCALLOP):
                P.append(p[o:]); H.append(sg * (1 - .28 * y) * (e[:-1] * (1 - x) + e[1:] * x) + mid[:-1] * (1 - x) + mid[1:] * x); SD.append(np.full(n - 1, sd)); K.append(np.ones(n - 1)); S.append(sm + ds * (x - .5) * 1.15)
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
                quad(r(0, j), r(0, j + 1), r(5, j + 1), r(5, j), -back(j), 0)
            else:                                            # over a line in front of both sheets
                quad(r(0, j), r(0, j + 1), tip0 + j + 1, tip0 + j, -back(j), 0)
                quad(tip0 + j, tip0 + j + 1, r(5, j + 1), r(5, j), -back(j), 1)
            for sd, row in ((0, 4), (1, 8)):
                a, b, c, d, e = (9 * n + (len(SCALLOP) * sd + i) * (n - 1) + j for i in range(5))
                w = (0, 0, 1 - 2 * sd)
                for t in ([r(row, j), a, c], [r(row, j), c, r(row, j + 1)], [r(row, j + 1), c, e], [a, b, c], [c, d, e]):
                    F.append(t); want.append(w); uvside.append(sd)
        for j, w in ((0, (-1, 0, 0)), (n - 1, (D[-1][1] * -1, D[-1][0], 0)))[bool(self.cuff):]:   # both ends; the outer one lies along the first feather
            quad(r(0, j), r(1, j), r(6, j), r(5, j), w, 0)
            if self.nose is not None:
                F.append([tip0 + j, r(0, j), r(5, j)]); want.append(w); uvside.append(0)
            quad(r(1, j), r(2, j), r(2, j), r(6, j), w, 0)
            quad(r(2, j), r(3, j), r(7, j), r(6, j), w, 0)
            quad(r(3, j), r(4, j), r(8, j), r(7, j), w, 0)
        if self.cuff:                                        # the head of the arm bone, which sits in the shoulder joint under the sleeve
            m, turn = len(P2), 2 * np.pi * np.arange(8) / 8
            self.head = np.arange(m, m + 10)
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
        # places on the flat maps; the rounded front is rolled out before the front edge, on either side up to its foremost line
        Z = np.stack([P2, P2])
        if self.nose is not None:
            i = np.arange(n)
            for side, row in ((0, 0), (1, 5)):
                Z[side, tip0 + i, 1] = P2[r(row, i), 1] + np.linalg.norm(X[tip0 + i] - X[r(row, i)], axis=1)
        # weights: every column follows the arm at its place, the rear half follows the feathers under it
        arm = rig.along(self.at(S, self.axis(np.maximum(S, 0))), ['WingShoulder_R', 'WingElbow_R', 'WingWrist_R'], .26)
        k = smoothstep(.10, -.05, P2[:, 0] if self.cuff else S)[:, None]      # as the skin of the shoulder under it
        arm = arm * (1 - k)
        arm[:, rig.jidx[chest]] += k[:, 0]
        f0 = self.fan[0][2]
        q = (K * smoothstep(f0 - .15, f0 + .03, S))[:, None]
        W = arm * (1 - q) + self.fan_weights(rig, S) * q
        lit, plain = {}, np.zeros(len(F), bool)
        if self.cuff and self.coat:
            loop = [r(0, 0), r(1, 0), r(2, 0), r(3, 0), r(4, 0), r(7, 0), r(6, 0), r(5, 0), tip0]      # around the first column, from the front edge over the top
            F[F == r(8, 0)] = r(4, 0)                        # which is closed behind
            Q, W, Z, F, uvside, lit = self.root(rig, Q, W, Z, F, uvside, loop)
        uv = np.stack([self.flat_uv(Z[0][F], 0), self.flat_uv(Z[1][F], 1)])[uvside, np.arange(len(F))]
        last = np.isin(F, [r(row, n - 1) for row in range(9)] + ([tip0 + n - 1] if self.nose is not None else [])).all(1)      # the end of the hand shows the feathers beside it, not the bare ground behind them
        uv[last] += self.flat_uv((-.016 * self.size, 0), 0) - self.flat_uv((0, 0), 0)
        p = corner_part('wings', Q, F, uv, W, 78, 'arm')
        for i, m in lit.items():                             # at its rim the sleeve is lit like the skin on which it ends
            p.N[np.linalg.norm(p.V - Q[i], axis=1) < 1e-6] = m
        return p

    def root(self, rig, Q, W, Z, F, uvside, loop, firm=.72):
        """The sleeve between the first column of the arm, whose points are `loop`, and the skin of the shoulder. firm: how far its hollow curve follows the skin."""
        from . import shoulder
        rim, mid, N = shoulder.sleeve(self.coat, Q[loop], self.ex, self.ey, self.ez, self.flare)
        m, a, b = len(rim), len(Q), len(Q) + len(rim)
        T, sd = [], []
        side = [0, 0, 0, 0, 1, 1, 1, 1, 0]                    # upper or lower map, span by span
        for i in range(len(loop)):
            j, k, l = 2 * i, 2 * i + 1, (2 * i + 2) % m
            p, q = loop[i], loop[(i + 1) % len(loop)]
            T += [[p, b + j, b + k], [p, b + k, q], [q, b + k, b + l], [a + j, a + k, b + k], [a + j, b + k, b + j], [a + k, a + l, b + l], [a + k, b + l, b + k]]
            sd += [side[i]] * 7
        T, sd = np.array(T), np.array(sd)
        P = shoulder.clear(self.coat, np.vstack([Q, rim, mid]), T, fixed=range(len(Q)), least=self.least)
        fn = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])      # it looks away from the axis of the arm
        c = P[T].mean(1) - P[a:].mean(0)
        if (fn * (c - np.outer(c @ self.ex, self.ex))).sum() < 0:
            T = T[:, ::-1]
        # flat places: straight on from the arm, a little longer than the way to the skin
        s0 = Z[0][loop][:, 0]
        Y = []
        for sheet in (0, 1):
            f = Z[sheet][loop][:, 1]
            half = lambda x: np.stack([x, .5 * (x + np.roll(x, -1))], 1).ravel()
            Y.append(np.vstack([np.stack([half(s0) - l * self.size, half(f)], 1) for l in (.155, .070)]))
        Z = np.stack([np.vstack([Z[k], Y[k]]) for k in (0, 1)])
        skin = np.array([self.coat.under(p)[2] for p in P[a:]])
        w = shoulder.ring_between(W[loop])
        w = np.clip(w, 0, None)
        w /= w.sum(1, keepdims=True)
        W = np.vstack([W, skin[:m], skin[m:] * firm + w * (1 - firm)])
        self.seam, self.edge = (P[a:b], N), float(Y[0][:m, 0].mean())          # the rim on the skin, and its place along the arm in the painting
        F, uvside = np.vstack([F, T]), np.append(uvside, sd)
        arm = (Z[0][F][..., 0] < .32 * self.size).all(1) & ~np.isin(F, self.head).any(1)
        self.sleeved = F[arm], P, Z, uvside[arm]             # the part of the arm on which the painting of the body runs out
        return P, W, Z, F, uvside, {a + i: N[i] for i in range(m)}

    def below(self, q):
        """How far a feather lies below the plane at its root: the outer primaries lie under the inner ones."""
        if q['kind'] != 'primary':
            return 0.0
        n = sum(k['kind'] == 'primary' for k in self.fl)
        return self.stack * (1 - q['i'] / max(n - 1, 1))

    def look(self, q):
        """Which outline and picture a feather has: only the outer primaries have those of the primaries."""
        return 'thumb' if q['kind'] == 'thumb' else 'primary' if q['kind'] == 'primary' and q['i'] < self.slim else 'secondary'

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

    def over_arm(self, V, gap):
        """How high the corners of a feather have to lie to rest on the upper side of the arm with `gap` between them (V as `leaf` makes them, two for each of its rows)."""
        up, nose = self.col[:, 5], (lambda s: np.interp(s, *self.nose)) if self.nose is not None else (lambda s: np.full(np.shape(s), .011))

        def surface(s, f):
            """Height of the arm's upper side above its curved plane, from the front edge to its bones."""
            a, b = np.interp(s, *np.array(self.L).T), np.interp(s, *np.array(self.A).T)
            k, h0, h1 = np.clip((a - f) / (a - b), 0, 1), nose(s), np.interp(s, self.col[:, 0], up)
            return np.interp(k, [0, .34, 1], [0, .80, 1]) * (h1 - h0) + h0
        s, f = (V - self.o) @ self.ex, (V - self.o) @ self.ey
        H, n = surface(s, f), len(V) // 2
        for i in [b + 2 * k for b in (0, n) for k in range(n // 2)]:
            t = np.linspace(0, 1, 7)
            H[i:i + 2] += max(0.0, (surface(s[i] + (s[i + 1] - s[i]) * t, f[i] + (f[i + 1] - f[i]) * t) - (H[i] + (H[i + 1] - H[i]) * t)).max())      # the arm is rounder than the feather
        return H + gap

    def cover(self, skin, i):
        """One of the small feathers over the fold behind the shoulder, a single sheet below the arm. It is bent like the ground on which it lies, but bridges its folds."""
        from mathutils import Vector
        s, f, a, l, w = self.covers[i]
        o, e = np.asarray(COVER, float), self.dir2(a)
        place = lambda t, x: (s + t * l * e[0] - x * e[1], f + t * l * e[1] + x * e[0])
        bow = lambda t, x: np.stack([np.ones_like(t), t, t * t, x / w, x / w * t], -1)
        t, x = (q.ravel() for q in np.meshgrid(np.linspace(0, 1, 13), np.linspace(-.5, .5, 5)))
        x = x * np.interp(t, *o.T) * w
        h = np.full(len(t), np.nan)
        for k, q in enumerate(zip(*place(t, x))):            # height of the lower side there
            hit = skin.tree.ray_cast(Vector(self.at(*q, -.30)), Vector(self.ez), .60)[0]
            h[k] = np.nan if hit is None else (np.array(hit) - self.o) @ self.ez
        on = h < -.006 * self.size                           # behind the edge of the skin it goes straight on
        M, k = bow(t[on], x[on]), np.exp(-1.5 * t[on])[:, None]
        c = np.linalg.solve((M * k).T @ M + np.diag([0, 0, .5, .2, .2]), (M * k).T @ h[on])
        c[0] -= max((M @ c - h[on]).max(), 0) + .0025 * self.size
        t, x = np.append(np.repeat(o[:-1, 0], 2), 1.0), np.append(np.repeat(o[:-1, 1], 2) * np.tile([-.5, .5], len(o) - 1), 0) * w
        P = self.at(*place(t, x), bow(t, x) @ c)
        F = np.array([[j, j + 1, j + 3] for j in range(0, len(t) - 3, 2)] + [[j, j + 3, j + 2] for j in range(0, len(t) - 3, 2)] + [[len(t) - 3, len(t) - 2, len(t) - 1]])
        N, W = (np.array(q) for q in zip(*[skin.under(p)[1:3] for p in P]))
        N = unit(N + .15 * N.mean(0))                        # the light of the feathers between which it lies
        fn = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
        F[(fn * N[F].mean(1)).sum(1) < 0] = F[(fn * N[F].mean(1)).sum(1) < 0][:, ::-1]
        u0, v0, u1, v1 = self.box['cover', 1][i % len(self.box['cover', 1])]
        return Part('wings', P, F, N, np.stack([u0 + (u1 - u0) * (x / w + .5), v0 + (v1 - v0) * t], 1), W, tag='cover')

    def build(self, rig):
        """All parts of the +X wing."""
        from . import shoulder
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
            out.append(self.leaf(rig, q, img, h0=q['h'] - self.below(q), up=up, bend=self.sweep[0] + (self.sweep[1] - self.sweep[0]) * x if pr else self.sweep[2], lead=.36 + .06 * x if own == 'primary' else .44))
        for i, (s, a, l, w, inset) in enumerate(self.thumb):  # they lie on the upper side of the hand, and only their points reach over the front edge
            f = np.interp(s, self.L[:, 0], self.L[:, 1]) - inset
            q = dict(kind='thumb', s=s, a=a, l=l, w=w, i=99, f=f)
            p = self.leaf(rig, q, [self.box['thumb', sd][i] for sd in (0, 1)], bend=self.sweep[2], lead=.44)
            p.V += self.ez * self.over_arm(p.V, .0030 + .0045 * i)[:, None]
            up, n = shoulder.clear(shoulder.Coat(out[0].V, out[0].F, out[0].W), p.V, p.F, least=(.0020 + .0045 * i) * self.size) - p.V, len(p.V) // 2
            p.V += np.tile(np.where((up[:n] ** 2).sum(1) > (up[n:] ** 2).sum(1), up[:n].T, up[n:].T).T, (2, 1))      # both sheets alike, or they would cross
            p.V = shoulder.apart(p.V, p.F, np.vstack([g.V[g.F] for g in [out[0], *(g for g in out if g.tag == 'thumb')]]), self.ez)
            s = (p.V - self.o) @ self.ex
            p.W = rig.along(self.at(s, self.axis(s)), ['WingShoulder_R', 'WingElbow_R', 'WingWrist_R'], .26)      # it bends with the hand on which it lies
            out.append(p)
        if self.covers and self.coat:
            ground = [out[0], self.coat]
            for i in range(len(self.covers)):                # each lies on the ones before it
                at = np.cumsum([0] + [len(g.V) for g in ground])
                ground.append(self.cover(shoulder.Coat(np.vstack([g.V for g in ground]), np.vstack([g.F + k for g, k in zip(ground, at)]), np.vstack([g.W for g in ground])), i))
                ground[-1].V = shoulder.apart(ground[-1].V, ground[-1].F, np.vstack([g.V[g.F] for g in (ground[0], *ground[2:-1])]), -self.ez)
            out += ground[2:]
        for p in out:                                        # how far the game draws them in front of the flight feathers (`covert_lift` in anime_toon_uber.gdshader), not beside rider and body
            p.ol = smoothstep(.30 * self.size, .42 * self.size, (p.V - self.o) @ self.ex) * (p.tag in ('arm', 'thumb'))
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
        maps = []
        for side, key in ((0, 'top'), (1, 'low')):
            u, v = (self.top, self.low)[side]
            maps.append(C.field(u, v, self.k, self.s0, self.f1, (u - .003, 0, (self.low[0] - .003, self.low[0] + self.low[0] - self.top[0])[side], 1)))
            maps[-1].fill(look[key]['ground'], look[key].get('ground_tone', .60))
            # behind the arm nothing covers the roots of the great coverts: between them the ground is as dark as they are there
            g = look[key]['great']
            st = g.get('style', {})
            maps[-1].behind(L, V, g['base'], st.get('tone', .84) * (1 - st.get('root_dark', .34)), (.40, .58))
        sleeve = self.grow(C, **look['coat']) if self.skin is not None and 'coat' in look else None
        thin = look.get('sparse', (-9, -8))                   # where the first coverts stand on the coat, and from where on they are dense
        small, young_from, young_to = look.get('young', (1, 0, 1))             # size of the first coverts, and between which places on the arm they grow to the full size
        young = lambda s: small + (1 - small) * smoothstep(young_from * self.size, young_to * self.size, s)
        for side, key in ((0, 'top'), (1, 'low')):
            sp, m = look[key], maps[side]
            # great coverts end exactly at the points of the rear edge
            ends, way = self.scallops()
            g = sp['great']
            for j in reversed(range(2 * len(way))):          # inner feathers lie over the outer ones
                j, two = divmod(j, 2)
                if self.col[j + 1, 0] < .5 * (thin[0] + thin[1]) * self.size or young(self.col[j:j + 2, 0].mean()) < .5 * (1 + small):
                    continue
                w, e, tip = np.linalg.norm(self.V[j + 1] - self.V[j]), way[j], ends[3 if two else 1][j]
                ln = min(np.linalg.norm(tip - .5 * (self.A[j] + self.A[j + 1])) * .92, .34)
                m.feather(tip + e * .002 - e * ln, e, ln, w * .60, GREAT, g['base'], g['tip'], seed=100 * side + 2 * j + two, **g.get('style', {}))
            # small feathers in place of the great coverts at the shoulder
            first = [dict(sp['rows'][0], at=a, phase=p, only=(.5 * (young_from + young_to), young_to), stray=.16) for a, p in ((1.0, .3), (.87, .8))] if small < 1 else []
            for i, row in enumerate(first + sp['rows']):
                self.paint_row(m, L, A, V, row, seed=1000 * side + 37 * (i - len(first)) % 1000, thin=thin, young=young, coat=look.get('coat', {}).get('ends', (.03, .16)) if self.skin is not None else None)
            row = sp['rows'][-2 if len(sp['rows']) > 1 else -1]
            for i, (s, f, a, l, w) in enumerate(sp.get('more', ())):        # single coverts on the hand, where the fan of the rows leaves the root of a long feather bare
                m.feather(np.array([s, f]) * self.size, self.dir2(a), l * self.size, w * self.size, row['shape'], row['base'], row['tip'], seed=900 + 50 * side + i, **row['style'])
            if 'root' in look:                               # one colour where the wing comes out of the shoulder, that of the coat at first
                col, s0, s1 = look['root']
                x0, y0, x1, y1 = m.lim
                at = ((np.arange(y0, y1) + .5) / r / self.k - (self.top, self.low)[side][1] / self.k + self.s0)[:, None, None] / self.size
                k, t = smoothstep(s1, s0, at), smoothstep(.02, .16, at)
                C.C[y0:y1, x0:x1, :3] = C.C[y0:y1, x0:x1, :3] * (1 - k) + (np.asarray(look['coat']['mix'], float) * (1 - t) + np.asarray(col, float) * t) * k
        if self.mantle:
            self.mantle.wear(C, *sleeve)
        for kind, o in self.shapes.items():
            own = [(q['l'], q['w']) for q in self.fl if self.look(q) == kind and q['kind'] != 'tertial'] if kind != 'thumb' else [t[2:4] for t in self.thumb]
            l, w = np.mean(own, 0)
            for side in (0, 1):
                for i, b in enumerate(self.box[kind, side]):
                    C.image(b, w, l, o, .39 if kind == 'primary' else .44, look.get(('flight', kind, side)) or look['flight', 'secondary', side], seed=i + 10 * side + (50 if kind == 'secondary' else 0))
        for i, b in enumerate(self.box['cover', 1]):         # like the feathers of the shoulder, between which they lie
            l, w = np.mean([q[3:] for q in self.covers], 0)
            m = self.mantle
            from .mantle import STYLE
            base, tip = (m.base, m.tip) if m else (look['low']['rows'][-1][k] for k in ('base', 'tip'))
            k = look.get('calm', 0)                          # on white plumage its root takes the colour of its tip, or its edge would show
            base = np.asarray(base, float) * (1 - k) + np.asarray(tip, float) * k
            C.single(b, w, l, COVER, base, tip, seed=40 + i, **dict(STYLE, **dict(m.look if m else {}, **look.get('cover', {}))))
        return C.maps()

    def grow(self, C, mix, tint=(1, 1, 1), ends=(.03, .16)):
        """Carries the painting of the body on over the sleeve and up the arm, where it ends between the two places. mix: the wing colours that make the
        colour of the coat, tint: what the tones need to match it."""
        T, P, Z, sd = self.sleeved
        P1, tone = self.skin
        uv = np.where((sd == 0)[:, None, None], self.flat_uv(Z[0][T], 0), self.flat_uv(Z[1][T], 1))
        s = np.where(sd[:, None] == 0, Z[0][T][..., 0], Z[1][T][..., 0])
        N = self.mantle.out_of(T, P) if self.mantle else P
        at, has, _ = raster(uv.reshape(-1, 2), np.arange(3 * len(T)).reshape(-1, 3), self.res, {'P': P[T].reshape(-1, 3), 'N': N[T].reshape(-1, 3), 's': s.reshape(-1, 1)}, 6)
        near = np.flatnonzero(np.linalg.norm(P1 - self.o, axis=1) < .50)
        k = smoothstep(ends[1] * self.size, ends[0] * self.size, at['s'][:, 0])
        i = np.flatnonzero(k > 0)
        g, j = Nearest(P1[near]).query(at['P'][i], 6)
        g = np.exp(-(g / .0022) ** 2) + 1e-9                 # the mean of the texels around a place, so that no edge ends in steps
        under = (tone[near[j]] * (g / g.sum(1, keepdims=True))[..., None]).sum(1) * tint
        y, x = (q[i] for q in np.nonzero(has))
        k = k[i, None]
        C.T[y, x] = C.T[y, x] * (1 - k) + np.clip(under, 0, 1) * k
        C.C[y, x, :3] = C.C[y, x, :3] * (1 - k) + np.asarray(mix, float) * k
        C.C[y, x, 3] = C.C[y, x, 3] * (1 - k[:, 0]) + COAT * k[:, 0]      # tells the shader that this is coat, on which shadows fall as on the body
        return np.nonzero(has), at['P'], unit(at['N']), at['s'][:, 0]

    def paint_row(self, m, L, A, V, row, seed, thin=(-9, -8), young=lambda s: 1, coat=None):
        """One row of coverts. at = place of the points between front edge (0) and rear edge (1). thin: up to the first place on the arm none is drawn, up to
        the second one more and more of them, and larger ones. young: share of the full size for a place on the arm. coat: from the second to the
        first of these places more and more of the coat shows, and feathers grow out of it and take the light like it. A row can end on the arm ('only')."""
        at, wide = row['at'], row['width']
        d1, d2 = np.linalg.norm(A - L, axis=1), np.linalg.norm(V - A, axis=1)
        c = at * (d1 + d2)
        k1, k2 = np.minimum(c / d1, 1)[:, None], np.clip((c - d1) / np.maximum(d2, 1e-6), 0, 1)[:, None]
        P = L + (A - L) * k1 + (V - A) * k2
        full = np.max(d1 + d2)
        size = np.clip((d1 + d2) / full, .42, 1.0) ** .8 * young(P[:, 0])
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
        many = smoothstep(thin[0] * self.size, thin[1] * self.size, Q[:, 0])
        if 'only' in row:
            many = many * smoothstep(row['only'][1] * self.size, row['only'][0] * self.size, Q[:, 0])
        bare = smoothstep(coat[1] * self.size, coat[0] * self.size, Q[:, 0]) if coat else np.zeros(len(Q))
        for i in reversed(range(len(Q))):
            r1, r2, r3 = hash01(i, seed, 1), hash01(i, seed, 2), hash01(i, seed, 3)
            if hash01(i, seed, 9) > many[i]:
                continue
            z[i] *= .70 + .30 * many[i]
            a = ang[i] + (r1 - .5) * row.get('turn', 12)
            ln = row['length'] * z[i] * (1 + (r2 - .5) * (.15 + stray))
            w = wide * z[i] * (1 + (r3 - .5) * (.08 + .6 * stray))
            e2 = self.dir2(a)
            tip = Q[i] + e2 * (hash01(i, seed, 4) - .5) * 1.1 * stray * ln
            st = dict(row.get('style', {}))
            if hash01(i, seed, 6) < row.get('hint', .3):          # some feathers are only hinted at
                st.update(fade=.65, dark=st.get('dark', .45) * .45)
            st.update(fade=max(st.get('fade', 0), .55 * (1 - many[i])), dark=st.get('dark', .45) * (.55 + .45 * many[i]))
            base = np.asarray(row['base'], float) * many[i] + np.asarray(row['tip'], float) * (1 - many[i])       # a feather alone on the coat is as light as it
            m.feather(tip - e2 * ln, e2, ln, w, row['shape'], base, row['tip'], seed=seed * 7 + i, melt=.85 * bare[i], **dict(st, glow=max(st.get('glow', 0), COAT * bare[i])))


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
COAT = .06                               # alpha that marks the body's coat where it runs up a wing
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
        self.put((slice(r0, r1), slice(c0, c1)), np.ones(t.shape, bool), col, T, ink, look.get('glow', .35) * smoothstep(0, .02, d), look.get('ink', INK))

    def single(self, box, w, l, outline, base, tip, seed, **style):
        """A small feather in a picture of its own, root at the top, painted like those on the shoulder."""
        r = self.res
        x0, y0, x1, y1 = box
        at = slice(max(int(y0 * r) - 3, 0), min(int(np.ceil(y1 * r)) + 3, r)), slice(max(int(x0 * r) - 3, 0), min(int(np.ceil(x1 * r)) + 3, r))
        Y, X = np.mgrid[at] + .5
        self.C[at] = np.append(np.asarray(tip, float), COAT)
        self.T[at] = .5 * (np.asarray(style.get('ink', INK)) + style.get('tone', .84))
        self.plume(at, (Y / r - y0) / (y1 - y0), ((X / r - x0) / (x1 - x0) - .5) * w, l, w, outline, base, tip, seed, glow=COAT, **style)

    def plume(self, at, t, a, l, w, outline, base, tip, seed=0, line=.0021, ink=INK, shadow=.011, dark=.45, tone=.84, rim=.13, root_dark=.34, vary=.10, barbs=.028, shaft=.26,
              splits=1, blend=(.35, .95), glow=0.0, fade=0.0, warm=.05, shade=SHADE, melt=0.0, steps=None):
        """Paint one feather over what is there: soft shadow around it, gradient, light rim, drawn line. at: the places, t: where they lie between its root (0)
        and its point (1), a: how far beside its shaft. melt: share of its length over which it comes out of the ground. steps: t and a of the neighbours of every
        place, across and down, where the places are no rectangle of the sheet."""
        rnd = [hash01(seed, 3, j) for j in range(8)]
        o = np.asarray(outline, float)

        def rim_at(t, a):
            """Half width there, and the distance to the rim: sideways, shortened where the outline runs towards the point."""
            a = a + (rnd[0] - .5) * .10 * w * np.clip(t, 0, 1.2) ** 2          # slightly bent
            hw = np.interp(t, o[:, 0], o[:, 1]) * w * .5
            slope = np.interp(t, .5 * (o[1:, 0] + o[:-1, 0]), np.diff(o[:, 1]) * w * .5 / np.maximum(np.diff(o[:, 0]) * l, 1e-6))
            return a, hw, (hw - np.abs(a)) / np.sqrt(1 + slope ** 2)
        a, hw, d = rim_at(t, a)
        # how much the distance changes from one texel to the next: where the sheet is stretched, edge and line would come out as steps and dots
        if steps is not None:
            wide = sum(np.abs(rim_at(*q)[2] - d) for q in steps)
        else:
            wide = sum(np.abs(g) for g in np.gradient(d)) if min(d.shape) > 1 else np.full(d.shape, 1e-4)
        wide = np.clip(wide, 1e-5, .02)
        cover = np.clip(d / wide + .5, 0, 1) * (t >= 0) * (t <= 1)
        out = np.where(t > 1, np.hypot(np.maximum(np.abs(a) - 0, 0), (t - 1) * l), -d)
        # shadow on the feathers below
        k = (smoothstep(shadow, 0, out) * smoothstep(.25, .6, t) * (1 - cover) * dark)[..., None]
        self.T[at] *= 1 - k * (1 - np.asarray(shade, float))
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
        i = smoothstep(line, line * .35, d)
        mean = np.clip(np.minimum(d + .5 * wide, .68 * line) - np.maximum(d - .5 * wide, 0), 0, None) / wide / np.maximum(cover, .05)      # share of the line in a large texel
        i = (i + (np.minimum(mean, 1) - i) * smoothstep(.35 * line, .9 * line, wide)) * (smoothstep(.10, .60, t) * (1 - fade))
        i = np.maximum(i, shaft * smoothstep(line * .7, line * .2, np.abs(a)) * smoothstep(.25, .5, t) * smoothstep(.90, .62, t))
        for j in range(splits):
            t0, sg, ln = .55 + .4 * hash01(seed, j, 11), np.sign(hash01(seed, j, 12) - .5), .35 + .4 * hash01(seed, j, 13)
            i = np.maximum(i, .85 * smoothstep(line, line * .3, np.abs(g - (t0 * l - w * .3))) * (np.sign(a) == sg) * smoothstep(1 - ln, 1, q) * (hash01(seed, j, 14) > .35))
        T, glow = np.clip(T, 0, 1), np.full(t.shape, glow)
        if melt:
            m = smoothstep(.05 * melt, melt, t)
            k = m[..., None]
            col, T = self.C[at][..., :3] * (1 - k) + col * k, self.T[at] * (1 - k) + T * k
            glow, i = self.C[at][..., 3] * (1 - m) + glow * m, i * m
        self.put(at, cover, col, T, i, glow, ink)

    def put(self, at, on, col, T, ink, glow, inkc=INK):
        ink, on = np.clip(ink, 0, 1)[..., None], np.asarray(on, float)[..., None]
        T = T * (1 - ink) + np.asarray(inkc) * ink
        C = self.C[at]
        self.C[at] = C * (1 - on) + (np.dstack([col, glow]) if C.ndim == 3 else np.column_stack([col, glow])) * on
        self.T[at] = self.T[at] * (1 - on) + T * on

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

    def behind(self, front, rear, weights, tone, ends):
        """Another colour and tone behind the arm. ends: between which places from the front edge (0) to the rear edge (1) they come in."""
        x0, y0, x1, y1 = self.lim
        r = self.S.res
        s = (np.arange(y0, y1) + .5) / r / self.k - self.v / self.k + self.s0
        f = self.f1 - ((np.arange(x0, x1) + .5) / r - self.u) / self.k
        a, b = (np.interp(s, e[:, 0], e[:, 1])[:, None] for e in (front, rear))
        k = smoothstep(*ends, (a - f) / (a - b))[..., None]
        C, T = self.S.C[y0:y1, x0:x1], self.S.T[y0:y1, x0:x1]
        C[..., :3] = C[..., :3] * (1 - k) + np.asarray(weights, float) * k
        T[:] = T * (1 - k) + tone * k

    def feather(self, root, e, l, w, outline, base, tip, seed=0, **style):
        """Paint one feather over what is there (`Sheet.plume`)."""
        r = self.S.res
        root, e = np.asarray(root, float), np.asarray(e, float)
        n = np.array([-e[1], e[0]])                       # towards the front edge
        c = np.array([root + n * w, root - n * w, root + e * l + n * w, root + e * l - n * w])
        c = np.vstack([c, c + e * style.get('shadow', .011) * 1.5])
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
        self.S.plume((slice(y0, y1), slice(x0, x1)), t, a, l, w, outline, base, tip, seed, **style)
