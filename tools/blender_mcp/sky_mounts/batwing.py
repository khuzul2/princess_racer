"""Bat wings of dragon and wyvern: arm, palm, four fingers and a thin membrane as one closed skin.

Laid out in the plane of the spread wing like the feathered wings: s runs from the shoulder outwards, f runs
forward, h is the height above the plane. The +X wing is described, the other one mirrored. The membrane has an
upper and a lower sheet with a painting of its own; both meet at the bones and at the rear edge, so nothing is open.
Between the fingers lie bones that nobody sees: they let the skin billow in the downstroke and fall into folds
when the hand closes.
"""
from types import SimpleNamespace
import numpy as np
from . import scales, webbing
from .shapes import unit
from .motion import about, basis, deform, slerp, Flap, Motion, Y, Z
from .feathers import corner_part, Sheet
from .parts import Part
from .uvpaint import smoothstep, hash01, ramp, raster

RINGS = np.array([0, .30, .62, .96, 1.0])                # rings along a finger; the knuckle lies at .62, the claw starts at .96
INK = np.array([.36, .24, .26])


def fan(normal, angles):
    """Directions in a plane whose upper side looks along `normal`, for a wing on the +X side: 0 = horizontal, outwards and back, 90 = as steep down as the plane allows."""
    n = unit(np.asarray(normal, float))
    h = unit(np.cross([0, 0, 1.0], n))
    h = h if h[1] < 0 else -h
    v = np.cross(n, h)
    v = v if v[2] < 0 else -v
    return [tuple(h * np.cos(np.radians(a)) + v * np.sin(np.radians(a))) for a in angles]


class BatWing:
    def __init__(self, root, dihedral, S, E, W, digits, arm, edge, palm=(.150, .050, .019), finger=(.0205, .0190, .0205, .0125, 0),
                 ribs=3, scallop=(.20, .22, .24), thick=.0018, camber=.022, web=(.42, .40, .62), res=2048, bow=1.8, cuff=False, thumb=(.12, .80, .34)):
        """digits: (direction, length, bow in degrees) from the front to the body; direction 0 = outwards, 90 = backwards.
        arm: rings as (place, front, rear, above, below); place runs 0..1 from shoulder to elbow and 1..2 to the wrist.
        edge: the free edge of the skin behind the arm, from the body outwards. hole: columns (ring of the arm, s, f) around the rider's leg; feet: columns (ring, x, y, z) to
        places on the flank behind the saddle, from the front to the rear, where the skin grows out of the body; arc: from there one hollow arc runs to the tip of the last finger: (degrees forward, metres) how it leaves
        the flank, the same for the fingertip, and the rings of its columns; rise: how far off the flank its corners lie, more where the flank is round between them; rim: the same for the outer line of the root below them (see rooted); hold: how the skin bends down to the flank (metres, power); bones: (s, f) of the hidden bones that carry this skin: two for its free edges, the others where it folds most. palm: width, length, half thickness.
        web: skin in front of the elbow, as parts of upper arm and forearm, and how deep its edge is cut, and how far it follows the elbow when the arm bends; there it takes the place of the front of the arm. bow: shape of the edge between
        two fingers, 2 = a round bow, more = steep at the fingers and flat in the middle. cuff: the arm begins with a round sleeve that is
        laid on the skin of the shoulder (lay_sleeve). thumb: where the claw at the wrist points, outwards, forward and up."""
        self.o, self.seam = np.asarray(root, float), None    # seam: where the sleeve ends on the skin
        self.scales = self.flow = None                       # draws the scales of the body once more; how they lie (drakeskin.paint_skin)
        self.lay = dict(edge=.0045, reach=(-.02, .12), fillet=range(8, 16))
        self.move = {}                                       # the numbers of its movements (flight.Flyer), from which the skin behind the arm learns how to hang
        d = np.radians(dihedral)
        self.ex, self.ey, self.ez = np.array([np.cos(d), 0, np.sin(d)]), np.array([0, 1.0, 0]), np.array([-np.sin(d), 0, np.cos(d)])
        self.thumb_d = unit(self.ex * thumb[0] + self.ey * thumb[1] + self.ez * thumb[2])
        self.S, self.E, self.W = [np.asarray(p, float) for p in (S, E, W)]
        self.dg = [dict(a=a, l=l, bow=b) for a, l, b in digits]
        self.arm = np.asarray(arm, float)
        self.scallop, self.bow, self.thick, self.camber, self.web, self.res = scallop, bow, thick, camber, web, res
        self.cuff, self.coat = cuff, None                    # coat: the skin of the body (shoulder.Coat)
        self.crook = .12                                     # how wide the painted front of the arm is rounded in the bend of the elbow
        self.palm, self.rad = palm, np.asarray(finger, float)
        n = len(self.dg)
        self.mid = .5 * (self.dg[0]['a'] + self.dg[-1]['a'])
        m, p = self.dir2(self.mid), self.front(self.mid)
        self.B = np.array([self.W + m * palm[1] + p * palm[0] * (.5 - j / n) for j in range(n + 1)])      # side points at the end of the palm
        self.H = self.W + m * palm[1]
        for k, q in enumerate(self.dg):
            q['p'] = .5 * (self.B[k] + self.B[k + 1])
            t = np.linspace(0, 1, 41)
            v = self.dir2(q['a'] + q['bow'] * (t - .35)) * q['l']
            q['C'] = q['p'] + np.vstack([[0, 0], np.cumsum(.5 * (v[1:] + v[:-1]) * np.diff(t)[:, None], 0)])
            q['t'], q['T'] = t, unit(v)
        self.ribs = self.bays(ribs)
        # the skin behind the arm: columns from a ring of the arm to the free edge
        e, tip = edge, self.dg[-1]['C'][-1]
        self.feet, self.hold, self.rise = np.array([p[1:] for p in e['feet']], float), e.get('hold', (.70, 1.3)), e.get('rise', .009)
        self.rim_lift = e.get('rim', .0056)                  # how far the rim of its root lies off the flank, so that the hip never comes through
        corner = np.column_stack([(self.feet - self.o) @ self.ex, (self.feet - self.o) @ self.ey])
        self.sole = corner                                   # where it stands on the flank
        (a0, l0), (a1, l1), rings = e['arc']
        g = lambda a: np.array([np.cos(np.radians(a)), np.sin(np.radians(a))])
        t = np.linspace(0, 1, 200)[:, None]
        line = (1 - t) ** 3 * corner[-1] + 3 * t * (1 - t) ** 2 * (corner[-1] + l0 * g(a0)) + 3 * t ** 2 * (1 - t) * (tip + l1 * g(180 - a1)) + t ** 3 * tip
        way = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
        self.arc = lambda u: np.stack([np.interp(np.asarray(u, float) * way[-1], way, line[:, j]) for j in (0, 1)], -1)
        x = np.arange(1, len(rings) + 1) / (len(rings) + 1)
        self.edge = [(r, np.array([a, b])) for r, a, b in e['hole']] + [(p[0], c) for p, c in zip(e['feet'], corner)] + [(r, p) for r, p in zip(rings, self.arc(x))]
        self.mid_web = .5 * self.arc([.5])[0] + .25 * (self.E + self.W)      # somewhere in the middle of that skin
        self.held = len(e['hole'])                           # the first column that ends on the flank
        self.web_bones = [((a, b), 'WingShoulder' if i < 2 else 'WingElbow') for i, (a, b) in enumerate(e['bones'])]

    @staticmethod
    def bow_line(a, b, depth, u, inside):
        """Places (0..1) on a round arc from a to b, `depth` of its width deep towards the side on which `inside` lies."""
        x = b - a
        n = np.array([x[1], -x[0]]) / np.linalg.norm(x)
        n = n if n @ (np.asarray(inside) - a) > 0 else -n
        half = 2 * np.arctan(2 * depth)                      # half the angle of the arc
        t, r = (2 * np.asarray(u, float) - 1) * half, .5 * np.linalg.norm(x) / np.sin(half)
        return .5 * (a + b) + np.outer(np.sin(t) * r, unit(x)) + np.outer((np.cos(t) - np.cos(half)) * r, n)

    def bays(self, n):
        """The free edge between two fingers is a round arc from tip to tip, `scallop` of its width deep. Returns for every bay the n
        columns of the skin: where they stand between the fingers, seen from the palm (0..1), and by how much they are shorter than there."""
        out = []
        for k in range(len(self.dg) - 1):
            a, b, o = self.dg[k]['C'][-1], self.dg[k + 1]['C'][-1], self.B[k + 1]
            E = self.bow_line(a, b, self.scallop[k], np.linspace(0, 1, n + 2)[1:-1], o)
            g = lambda p: np.arctan2(p[..., 1], p[..., 0])
            ga, gb = g(a - o), g(b - o)
            u = (g(E - o) - ga) / (gb - ga)
            l = np.linalg.norm(a - o) * (1 - u) + np.linalg.norm(b - o) * u
            out.append(np.column_stack([u, 1 - np.linalg.norm(E - o, axis=1) / l]))
        return out

    # ------------------------------------------------------------ places
    def at(self, s, f, h=0.0):
        s, f, h = np.broadcast_arrays(np.asarray(s, float), np.asarray(f, float), np.asarray(h, float))
        return self.o + s[..., None] * self.ex + f[..., None] * self.ey + h[..., None] * self.ez

    @staticmethod
    def dir2(a):
        a = np.radians(np.asarray(a, float))
        return np.stack([np.cos(a), -np.sin(a)], -1)

    @staticmethod
    def front(a):
        a = np.radians(np.asarray(a, float))
        return np.stack([np.sin(a), np.cos(a)], -1)

    def out(self, d):
        """Direction in the plane of the wing as a direction in space."""
        return d[0] * self.ex + d[1] * self.ey

    def bone_line(self, x):
        """Point and direction on the arm; x = 0..1 upper arm, 1..2 forearm."""
        x = np.atleast_1d(np.asarray(x, float))
        a, b = unit(self.E - self.S), unit(self.W - self.E)
        P = np.where((x < 1)[:, None], self.S + (self.E - self.S) * x[:, None], self.E + (self.W - self.E) * (x - 1)[:, None])
        k = smoothstep(.80, 1.20, x)[:, None]
        return P, unit(a * (1 - k) + b * k)

    def finger(self, k, t):
        q = self.dg[k]
        g = lambda A: np.stack([np.interp(t, q['t'], A[:, j]) for j in range(2)], -1)
        T = unit(g(q['T']))
        return g(q['C']), T, np.stack([-T[..., 1], T[..., 0]], -1)

    # ------------------------------------------------------------ bones
    def add_bones(self, r, chest='Chest'):
        z = (0, -1, 0)
        S, E, W, H = (self.at(*p) for p in (self.S, self.E, self.W, self.H))
        r.pair('WingShoulder', chest, S, E - S, z=z)
        r.pair('WingElbow', 'WingShoulder', E, W - E, z=z)
        r.pair('WingWrist', 'WingElbow', W, H - W, z=z)
        self.digits = []
        for k, q in enumerate(self.dg):
            n = 'WingDigit%d' % (k + 1)
            c, T, _ = self.finger(k, np.array([0, RINGS[2], 1.0]))
            a, b = unit(c[1] - c[0]), unit(c[2] - c[1])
            r.pair(n + '_01', 'WingWrist', self.at(*c[0]), self.out(a), z=self.ez)
            r.pair(n + '_02', n + '_01', self.at(*c[1]), self.out(b), z=self.ez)
            self.digits.append((n, self.out(a), self.out(b)))
        c, T, _ = self.finger(0, np.array([1.0]))
        r.pair('WingTip', 'WingDigit1_02', self.at(*c[0]), self.out(T[0]), z=self.ez)
        r.pair('WingThumbClaw', 'WingWrist', W, self.ey, z=self.ez)
        # the skin: some behind the arm, which carry it where webbing.Web stretches it, and one between every two fingers
        for i, (c, parent) in enumerate(self.web_bones):
            r.pair('WingWeb%d' % i, parent, self.at(*c), self.ey, z=self.ez)
        self.skins = [('WingMembrane%d' % k, 'WingWrist', self.B[k + 1], unit(self.dir2(.5 * (self.dg[k]['a'] + self.dg[k + 1]['a'])))) for k in range(len(self.dg) - 1)]
        for n, par, p, d in self.skins:
            r.pair(n, par, self.at(*p), self.out(d), z=self.ez)

    # ------------------------------------------------------------ mesh
    def build(self, rig):
        """The whole +X wing."""
        J, self.rig = rig.jidx, rig
        V, Q, H, Wt = [], [], [], []                     # places (s, f), places in the painting, heights, weights
        F, want, side, skin = [], [], [], []
        self.thin = 0                                        # 1 while the thin skin is laid

        def add(p, h, w, q=None):
            V.append(np.asarray(p, float)); H.append(float(h)); Q.append(np.asarray(p if q is None else q, float)); Wt.append(w)
            return len(V) - 1

        def face(a, b, c, w, sd):
            if len({a, b, c}) == 3:
                F.append((a, b, c)); want.append(w); side.append(sd); skin.append(self.thin)

        def quad(a, b, c, d, w, sd, flip=False):
            for t in (((a, b, c), (a, c, d)) if not flip else ((a, b, d), (b, c, d))):
                face(*t, w, sd)
        mix = lambda a, b, k: {n: a.get(n, 0) * (1 - k) + b.get(n, 0) * k for n in set(a) | set(b)}
        # --- arm: eight sides, the front and the rear corner lie in the plane of the wing
        th = np.arange(8) * np.pi / 4
        P, T = self.bone_line(self.arm[:, 0])
        N = np.stack([-T[:, 1], T[:, 0]], 1)
        if self.cuff:                                        # the first rings stand upright beside the body
            k = smoothstep(.40, .0, self.arm[:, 0])[:, None]
            N = unit(N * (1 - k) + np.array([0, 1.0]) * k)
        chest = lambda s: float(smoothstep(.10, -.05, np.array([s]))[0])

        def arm_w(x, s):
            k = float(smoothstep(.80, 1.20, np.array([x]))[0])
            w = mix({'WingShoulder': 1.0}, {'WingElbow': 1.0}, k)
            w = mix(w, {'WingWrist': 1.0}, .5 * float(smoothstep(1.80, 2.0, np.array([x]))[0]))
            return mix(w, {'Chest': 1.0}, chest(s))
        def corner(i, a):
            x, rf, rr, up, dn = self.arm[i]
            c, sn = np.cos(a), np.sin(a)
            tex = 1 - 2 * (a if a <= np.pi else 2 * np.pi - a) / np.pi
            return add(P[i] + N[i] * (rf if c > 0 else rr) * c, (up if sn > 0 else dn) * sn * (abs(sn) > 1e-9), arm_w(x, P[i, 0]), P[i] + N[i] * (rf if tex > 0 else rr) * tex)
        ring, between = [[corner(i, a) for a in th] for i in range(len(self.arm))], []
        if self.cuff:                                        # its rim has twice as many corners, so that it lies close to the round shoulder
            for j in range(8):
                a = th[j] + np.pi / 8
                m, (p, q), (u, v) = corner(0, a), (ring[0][j], ring[0][(j + 1) % 8]), (ring[1][j], ring[1][(j + 1) % 8])
                between.append((m, p, q))
                for t in ((p, u, m), (m, u, v), (m, v, q)):
                    face(*t, (*(N[0] * np.cos(a)), np.sin(a)), int(j >= 4))
        webbed = range(0)
        if self.web:
            webbed = range(*(int(np.argmin(np.abs(self.arm[:, 0] - x))) for x in (1 - self.web[0], 1 + self.web[1])))
        for i in range(1 if self.cuff else 0, len(ring) - 1):
            for j in range(8):
                if i in webbed and j in (0, 7):
                    continue
                a = th[j] + np.pi / 8
                quad(ring[i][j], ring[i + 1][j], ring[i + 1][(j + 1) % 8], ring[i][(j + 1) % 8], (*(N[i] * np.cos(a)), np.sin(a)), int(j >= 4))
        if self.cuff:                                        # the head of the arm bone, which sits in the shoulder joint under the sleeve
            w = {'WingShoulder': 1.0}
            head = [add((0, .046 * np.cos(a)), .034 * np.sin(a), w) for a in th]
            tips = add((-.035, 0), 0, w), add((.110, -.040), 0, w)
            for j in range(8):
                a = th[j] + np.pi / 8
                for t in tips:
                    face(head[j], head[(j + 1) % 8], t, (0, np.cos(a), np.sin(a)), int(j >= 4))
        else:
            for j in range(1, 7):                            # closed inside the body, where the arm gets thin
                face(ring[0][0], ring[0][j], ring[0][j + 1], (-1, 0, 0), 0)
        # --- palm and fingers: six sides, front and rear corners in the plane
        wrist = {'WingWrist': 1.0}
        Bv = [add(b, 0, wrist) for b in self.B]
        nd, hp = len(self.dg), self.palm[2]
        fg = []
        for k in range(nd):
            n = 'WingDigit%d' % (k + 1)
            W_ = [None, {n + '_01': 1.0}, {n + '_01': .5, n + '_02': .5}, {n + '_02': 1.0}, {n + '_02': 1.0}]
            c, _, nn = self.finger(k, RINGS)
            rows = [[Bv[k], *[add(self.B[k] * (1 - u) + self.B[k + 1] * u, sg * hp, wrist, self.B[k] * (1 - v) + self.B[k + 1] * v) for sg, u, v in ((1, .27, .33), (1, .73, .67))],
                     Bv[k + 1], *[add(self.B[k] * (1 - u) + self.B[k + 1] * u, -hp, wrist, self.B[k] * (1 - v) + self.B[k + 1] * v) for u, v in ((.73, .67), (.27, .33))]]]
            for i in range(1, 4):
                r_ = self.rad[i]
                rows.append([add(c[i] + nn[i] * r_ * np.cos(a), r_ * np.sin(a) * (abs(np.sin(a)) > 1e-9), W_[i], c[i] + nn[i] * r_ * (1 - 2 * min(a, 2 * np.pi - a) / np.pi)) for a in np.arange(6) * np.pi / 3])
            rows.append([add(c[4], 0, W_[4])] * 6)
            for i in range(4):
                for j in range(6):
                    a = (j + .5) * np.pi / 3
                    quad(rows[i][j], rows[i + 1][j], rows[i + 1][(j + 1) % 6], rows[i][(j + 1) % 6], (*(nn[i] * np.cos(a)), np.sin(a)), int(j >= 3))
            fg.append(rows)
        end = ring[-1]
        for sd, base, tips in ((0, [end[j] for j in (0, 1, 2, 3, 4)], [0, 1, 2]), (1, [end[j] for j in (0, 7, 6, 5, 4)], [0, 5, 4])):
            chain = [fg[k][0][j] for k in range(nd) for j in tips] + [Bv[nd]]
            i, j, n0, n1 = 0, 0, len(base) - 1, len(chain) - 1
            while i < n0 or j < n1:
                if j < n1 and (i == n0 or (j + 1) / n1 <= (i + .5) / n0 + 1e-9):
                    face(base[i], chain[j], chain[j + 1], (0, 0, 1 - 2 * sd), sd); j += 1
                else:
                    face(base[i], chain[j], base[i + 1], (0, 0, 1 - 2 * sd), sd); i += 1

        # --- membrane: columns from bone to bone, both sheets
        def sheet(p, h, w, rim):
            if rim:
                i = add(p, h, w)
                return i, i
            return add(p, h + self.thick, w), add(p, h - self.thick, w)

        def strips(cols, flip=False):
            """cols: per column the vertices (upper, lower) from the bone to the rear edge."""
            for a, b in zip(cols[:-1], cols[1:]):
                for i in range(len(a) - 1):
                    c = (a[i], a[i + 1], b[i + 1], b[i])
                    free = [j for j in range(4) if c[j][0] != c[j][1]]       # corners where the sheets part: every triangle needs one
                    f_ = bool(free[0] % 2) if len(free) == 1 else flip
                    for sd in (0, 1):
                        quad(*(q_[sd] for q_ in c), (0, 0, 1 - 2 * sd), sd, f_)
        self.thin = 1
        self.mem, self.rims, mids = [], [], {}               # the same columns for the painting, the free edges, and the corners in the middle of their pieces

        def finer(ends, between):
            """A free edge through the corners `ends` gets one more corner in the middle of each piece."""
            line = [V[ends[0]]]
            for a, b, p in zip(ends[:-1], ends[1:], between):
                mids[(a, b)] = add(p, .5 * (H[a] + H[b]), mix(Wt[a], Wt[b], .5))
                line += [V[mids[(a, b)]], V[b]]
            self.rims.append(np.array(line))

        def curve(E, i):
            """The middle of piece i of a smooth curve through E."""
            a = E[i - 1] if i else 2 * E[i] - E[i + 1]
            b = E[i + 2] if i + 2 < len(E) else 2 * E[i + 1] - E[i]
            return (9 * (E[i] + E[i + 1]) - a - b) / 16
        for k in range(nd - 1):
            A, B_ = [fg[k][i][3] for i in range(1, 5)], [fg[k + 1][i][0] for i in range(1, 5)]
            ap = self.B[k + 1]
            cols = [[(Bv[k + 1],) * 2] + [(a,) * 2 for a in A]]
            lines = [[V[c[0]] for c in cols[0]]]
            for m, (u, short) in enumerate(self.ribs[k]):
                sh = 1 - abs(2 * u - 1) ** self.bow
                col = [(Bv[k + 1],) * 2]
                lines.append([V[Bv[k + 1]]])
                for i in range(4):
                    a, b = V[A[i]] - ap, V[B_[i]] - ap
                    la, lb = np.linalg.norm(a), np.linalg.norm(b)
                    ga, gb = np.arctan2(a[1], a[0]), np.arctan2(b[1], b[0])
                    g, l = ga * (1 - u) + gb * u, la * (1 - u) + lb * u
                    l *= 1 - short * (.19, .57, 1.05, 1.0)[i]
                    wm = 1 - abs(2 * u - 1)                          # only so do the halves shrink evenly when the hand closes
                    near = 'WingDigit%d' % (k + 1 + (u > .5))
                    t2 = (0, .5, 1, 1)[i]
                    w = {'WingMembrane%d' % k: wm * (1 - .3 * t2), near + '_01': (1 - wm) * (1 - t2), near + '_02': (1 - wm) * t2}
                    for q_ in (k + 1, k + 2):
                        w['WingDigit%d_02' % q_] = w.get('WingDigit%d_02' % q_, 0) + .15 * t2 * wm
                    p = ap + l * np.array([np.cos(g), np.sin(g)])
                    lines[-1].append(p)
                    if i == 2 and 0 < m < len(self.ribs[k]) - 1:     # only beside the fingers, whose last joint ends there, the skin has a row just before its edge
                        continue
                    col.append(sheet(p, self.camber * sh * (.37, .78, .22, 0)[i], w, i == 3))
                cols.append(col + col[-1:] * (5 - len(col)))
            cols.append([(Bv[k + 1],) * 2] + [(b,) * 2 for b in B_])
            lines.append([V[c[0]] for c in cols[-1]])
            strips(cols)
            self.mem.append(lines)
            x = np.linspace(0, 1, len(cols))
            finer([c[-1][0] for c in cols], self.bow_line(self.dg[k]['C'][-1], self.dg[k + 1]['C'][-1], self.scallop[k], .5 * (x[1:] + x[:-1]), self.B[k + 1]))
        # behind the arm: columns from its rear corners to the free edge, which leads around the rider's leg to the flank and from there in one arc to the last finger
        def grown(p):
            """Place in the wing, height and weights of the skin where it grows out of the flank at p."""
            on, out, w, _ = self.coat.under(p)
            d = on + out * self.rise - self.o
            return np.array([d @ self.ex, d @ self.ey]), d @ self.ez, {n: float(w[i]) for n, i in J.items() if w[i] > .04}
        foot = [grown(p) for p in self.feet]

        def slope(p):
            """The skin bends down to the line on which it has grown."""
            best = 9.0, 0.0
            for (a, ha, _), (b, hb, _) in zip(foot, foot[1:] or foot):
                u = float(np.clip((p - a) @ (b - a) / max((b - a) @ (b - a), 1e-9), 0, 1))
                best = min(best, (np.linalg.norm(p - a - u * (b - a)), ha * (1 - u) + hb * u))
            return best[1] * max(1 - best[0] / self.hold[0], 0.0) ** self.hold[1]
        o = self.edge[0][0] - 1                              # ring before the web
        cols = [[(ring[o][4],) * 2] * 5]
        for j, (r_, e) in enumerate(self.edge):
            r0 = Bv[nd] if r_ is None else ring[r_][4]       # the last one starts at the palm, or it would cross the last finger
            k = j - self.held if self.held <= j < self.held + len(foot) else None
            a, e = V[r0], e if k is None else foot[k][0]
            l = np.linalg.norm(a - e)
            sh = np.sin(np.pi * (j + 1) / (len(self.edge) + 1)) * min(1.0, l / .25)
            col = [(r0,) * 2]
            for t in (1.0,) if l < .12 else (.5, 1.0) if l < .26 else (.36, .70, 1.0) if l < .42 else (.24, .52, .78, 1.0):
                p = a * (1 - t) + e * t
                col.append(sheet(p, self.camber * sh * 4 * t * (1 - t) * 1.2 + slope(p), dict(foot[k][2]) if k is not None and t == 1.0 else {'WingShoulder': 1.0}, t == 1.0))        # see hang()
            cols.append(col + col[-1:] * (5 - len(col)))
        cols.append([(Bv[nd],) * 2] + [(fg[nd - 1][i][3],) * 2 for i in range(1, 5)])
        strips(cols, True)
        self.mem.append([[V[c[0]] for c in col] for col in cols])
        for sd in (0, 1):                                    # a small gap beside the wrist; the game draws only faces that look at the camera, so the two do not flicker
            face(ring[-2][4], ring[-1][4], Bv[nd], (0, 0, 1 - 2 * sd), sd)
        h_, last = self.held + 1, self.held + len(foot)       # the columns of the first and the last place on the flank
        ends, x = [c[-1][0] for c in cols], np.linspace(0, 1, len(cols) - last)
        E = np.array([V[i] for i in ends])
        finer(ends, [*(curve(E[:h_ + 1], i) for i in range(h_)), *(.5 * (E[h_:last] + E[h_ + 1:last + 1])), *self.arc(.5 * (x[1:] + x[:-1]))])
        for a, b in zip(ends[h_:last], ends[h_ + 1:last + 1]):
            m = mids[(a, b)]
            V[m], H[m], Wt[m] = grown(self.at(*V[m], H[m]))
        rim = sum(([a, mids[(a, b)]] for a, b in zip(ends[:-1], ends[1:])), []) + ends[-1:]
        rear = dict(cols=cols, hole=rim[:2 * h_ + 1], foot=rim[2 * h_:2 * last + 1], arc=rim[2 * last:])
        for i in range(len(F)):                              # the free edge in the middle between two columns
            for k in range(3):
                e = F[i][k], F[i][(k + 1) % 3]
                if e in mids or e[::-1] in mids:
                    m, c = mids.get(e, mids.get(e[::-1])), F[i][(k + 2) % 3]
                    F[i] = (e[0], m, c)
                    F.append((m, e[1], c)); want.append(want[i]); side.append(side[i]); skin.append(skin[i])
                    break
        sheets = {q[0]: q[1] for c in cols for q in c}
        near, mine = {*sheets, *sheets.values(), *rim}, [i for i in range(len(F)) if skin[i]]
        mine = [[i for i in mine if side[i] == sd and set(F[i]) <= near] for sd in (0, 1)]
        up, moved = evened([F[i] for i in mine[0]], V, H, {u for u, l in sheets.items() if u == l} | set(rim))
        for i, j, t in zip(*mine, up):                       # both sheets have the same faces
            F[i], F[j] = t, tuple(sheets.get(k, k) for k in t)
        for u, (v, h) in moved.items():
            for k, sd in ((u, 0), (sheets[u], 2 * self.thick)):
                V[k], Q[k], H[k] = v, v.copy(), h - sd
        # skin in front of the elbow
        if self.web:
            rail = [ring[i][0] for i in (*webbed, webbed[-1] + 1)]
            p0, p1, n = V[rail[0]], V[rail[-1]], len(rail) - 1
            tip = [rail[0]]
            for j in range(1, n):
                u = float(np.clip((V[rail[j]] - p0) @ (p1 - p0) / ((p1 - p0) @ (p1 - p0)), 0, 1))
                e = p0 * (1 - u) + p1 * u
                e = e + (V[rail[j]] - e) * (1 - (1 - self.web[2]) * min(1.0, 3.2 * u * (1 - u) * 1.25))
                tip.append(add(e, 0, mix(mix(Wt[rail[0]], Wt[rail[-1]], u), Wt[rail[j]], self.web[3] if len(self.web) > 3 else 0)))
            tip.append(rail[-1])
            self.thin = 2                                    # a wedge, not two sheets side by side
            for j, i in enumerate(webbed):                   # from the upper and the lower side of the arm to one edge
                for c, sd in ((1, 0), (7, 1)):
                    quad(ring[i][c], ring[i + 1][c], tip[j + 1], tip[j], (0, 0, 1 - 2 * sd), sd)
            self.front_web = np.array([V[t] for t in tip])
        V, Q, H = np.array(V), np.array(Q), np.array(H)
        F, want, side = np.array(F), np.array(want, float), np.array(side)
        X = np.column_stack([V, H])
        fn = np.cross(X[F[:, 1]] - X[F[:, 0]], X[F[:, 2]] - X[F[:, 0]])
        flip = (fn * want).sum(1) < 0
        F[flip] = F[flip][:, ::-1]
        W = np.zeros((len(V), len(rig.joints)))
        for i, w in enumerate(Wt):
            for n, x in w.items():
                W[i, J[n if n in J else n + '_R']] += x
        # the skin has its edge painted and gets no outline, nor do the bones where it grows out of them and the palm, whose sides fold when the hand closes: the hull would show through
        free = np.ones(len(V))
        free[F[np.array(skin) > 0]] = 0
        skin = np.array(skin) == 1
        free[[*ring[-1], *Bv, *(i for rows in fg for i in rows[0])]] = 0
        P, W = self.at(V[:, 0], V[:, 1], H), W / W.sum(1, keepdims=True)
        if self.cuff:
            free[ring[0]] = 0
            P, W = lay_sleeve(self, self.coat, P, F, W, [*sum(ring, []), *(q[0] for q in between)], **self.lay)
            s = P - self.at(*self.S)                         # above the shoulder it folds when the wing is raised, and the hull would show in the fold as a dotted line
            free[(np.linalg.norm(s, axis=1) < .17) & (s[:, 2] > -.02)] = 0
            for i in (1, 0):                                 # the painting is as long there as the sleeve has become
                a, b = np.array(ring[i]), np.array(ring[i + 1])
                Q[a, 0] = Q[b, 0] - np.linalg.norm(P[a] - P[b], axis=1)
            for m, a, b in between:
                Q[m, 0] = .5 * (Q[a, 0] + Q[b, 0])
        W = self.hang(rig, dict(rear, P=P, W=W, F=F, upper=side == 0))
        base = self.rooted(P[rear['foot']], W[rear['foot']], Q[rear['foot']])
        self.layout(np.vstack([Q, base[3]]))
        uv = np.stack([self.flat_uv(Q[F], 0), self.flat_uv(Q[F], 1)])[side, np.arange(len(F))]
        n = np.zeros_like(P)
        for i in range(3):
            np.add.at(n, F[:, i], np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]))
        hub = [*ring[-1], *Bv, *(i for rows in fg for i in rows[0])]
        on = np.isin(F, [*sum(ring, []), *(q[0] for q in between), *hub])
        m = on.any(1)
        self.sleeve = uv[m], P[F[m]], unit(n + 1e-15)[F[m]], W[F[m]], on[m].all(1)          # what the scales of arm and wrist are laid on; the last one: these themselves, without the thin skin beside them
        p = corner_part('wings', P, F, uv, W, 62, 'batwing', ol=np.where(skin[:, None], 0.0, np.maximum(free[F], .06)))      # the game knows the thin skin by the 0
        for sd in (0, 1):                                    # without the bones beside them both sheets look exactly opposite ways, so that from everywhere one of them shows
            i, n = skin & (side == sd), np.zeros_like(P)
            for k in range(3):
                np.add.at(n, F[i, k], np.cross(P[F[i, 1]] - P[F[i, 0]], P[F[i, 2]] - P[F[i, 0]]))
            p.N[p.F[i]] = unit(n[F[i]])
        for q in P[[*Bv[1:-1], *(i for rows in fg for i in rows[0][1:3] + rows[0][4:6]), *ring[-1]]]:                # the wrist is one round knob, or the light pinches where the fingers part
            at = np.linalg.norm(p.V - q, axis=1) < 1e-6
            p.N[at] = unit(.45 * p.N[at] + np.sign(p.N[at] @ self.ez)[:, None] * self.ez)
        if self.cuff:                                        # at its rim the sleeve is lit like the skin on which it ends
            d = np.linalg.norm(p.V[:, None] - self.seam[0], axis=2)
            at = d.min(1) < 1e-6
            p.N[at] = self.seam[1][d.argmin(1)[at]]
            for q in P[8:24]:                                # the hollow curve above it has no edges
                at = np.linalg.norm(p.V - q, axis=1) < 1e-6
                p.N[at] = unit(p.N[at].sum(0))
        v, f, n, q, w = base
        return [p, Part('wings', v, f, n, self.flat_uv(q, 0), w, ol=.06, tag='batroot')]

    def rooted(self, P, W, Q, wide=.028):
        """The root of the skin on the flank: from the line on which it stands a low mound of body skin runs out to all sides, so that no gap shows below it.
        P, W, Q: places, weights and places in the wing of that line, front, middle and rear. Returns places, faces, normals, places in the wing and weights."""
        e, e2 = unit(P[-1] - P[0]), unit(Q[-1] - Q[0])
        p2 = np.array([-e2[1], e2[0]])
        along = lambda A, t: np.array([np.interp(t, (0, .5, 1), A[:, k]) for k in range(A.shape[1])])
        # around the line: along its outer side, where the flank is rounder, its rear end, back along its inner side, its front end; what hangs on which of the three places
        ring = [(0, 1, 0, 0), (.25, 1, 0, 0), (.5, 1, 0, 1), (.75, 1, 0, 2), (1, 1, 0, 2), (1, 0, 1, 2), (1, -1, 0, 2), (.5, -1, 0, 1), (0, -1, 0, 0), (0, 0, -1, 0)]
        m = len(ring)
        V, N, U, w = np.zeros((2 * m, 3)), np.zeros((2 * m, 3)), np.zeros((2 * m, 2)), np.zeros((2 * m, W.shape[1]))
        for j, (t, a, b, i) in enumerate(ring):
            on, out, _, _ = self.coat.under(along(P, t))
            way, far = unit(a * np.cross(e, out) + b * e), wide * (.86 if t in (0, 1) and a else 1.0)
            _, n, x, _ = self.coat.under(self.coat.walk(on, way, far))
            V[j], N[j], U[j], w[j] = self.coat.walk(on, way, far) + n * self.rim_lift, n, along(Q, t) + far * (a * p2 + b * e2), x / x.sum()
            V[m + j], N[m + j], U[m + j], w[m + j] = P[i], unit(self.coat.under(P[i])[1] + .35 * way), Q[i], W[i]
        F = []
        for j in range(m):
            k = (j + 1) % m
            F += [(j, k, m + j)] + ([(k, m + k, m + j)] if ring[j][3] != ring[k][3] else [])
        F = np.array(F)
        turn = (np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]) * N[F].sum(1)).sum(1) < 0
        F[turn] = F[turn][:, ::-1]
        net = np.array([(a, b, 6 - a - b) for a in range(7) for b in range(7 - a)]) / 6
        for _ in range(16):                                  # where the flank is round between its corners the rim lies a little higher
            low = np.unique([v for f in F if min(self.coat.height(c @ V[f]) for c in net) < .0032 for v in f if v < m]).astype(int)
            if not len(low):
                break
            V[low] += .0005 * N[low]
        return V, F, N, U, w

    def off(self, P):
        """The rim of the sleeve as a closed line, and the distance of places to it."""
        R = self.seam[0]
        i = np.argsort(np.arctan2(*((R - R.mean(0)) @ np.array([[0, 0], [1.0, 0], [0, 1.0]])).T[::-1]))
        A, d = R[i], np.full(len(P), 9.0)
        for a, b in zip(A, np.roll(A, -1, 0)):
            e = b - a
            d = np.minimum(d, np.linalg.norm(P - a - np.clip((P - a) @ e / (e @ e), 0, 1)[:, None] * e, axis=1))
        return A, d

    def under(self, P):
        """Distance of places to the rim of the sleeve, and whether the sleeve lies over them."""
        (A, d), R = self.off(P), self.seam[0]
        q, inside = P[:, 1:], np.zeros(len(P), bool)          # seen from the side
        for a, b in zip(A[:, 1:], np.roll(A, -1, 0)[:, 1:]):
            up = (a[1] > q[:, 1]) != (b[1] > q[:, 1])
            inside ^= up & (q[:, 0] < a[0] + (q[:, 1] - a[1]) * (b[0] - a[0]) / (b[1] - a[1] + 1e-12))
        near = np.linalg.norm(P - R.mean(0), axis=1) < np.linalg.norm(R - R.mean(0), axis=1).max() + .10
        return np.where(near, d, 9.0), near & inside

    def arriving(self, P, D):
        """Whether scales with the directions D at the places P run from the body onto the sleeve (1) or the other way, off it (0), by the nearest place of the rim."""
        A = self.off(P[:1])[0]
        A = np.concatenate([A + (np.roll(A, -1, 0) - A) * k for k in np.linspace(0, 1, 9)[:-1]])
        d = P[:, None] - A
        j = np.linalg.norm(d, axis=2).argmin(1)
        q = unit(d[np.arange(len(P)), j] + 1e-4 * self.ex)
        return smoothstep(-.10, .35, (unit(D) * q).sum(1) * np.where(self.under(P)[1], 1, -1))

    def cover(self, skin):
        """A function that says how far the skin of the body (fit.Skin), or the sleeve where that lies over it, is above a place p in the direction n."""
        from mathutils import bvhtree
        T = self.sleeve[1]
        whole, sleeve = (bvhtree.BVHTree.FromPolygons(V.tolist(), F.tolist()) for V, F in ((skin.V, skin.F), (T.reshape(-1, 3), np.arange(3 * len(T)).reshape(-1, 3))))

        def above(p, n, far=.05):
            s = np.array([1.0 if p[0] >= 0 else -1.0, 1, 1])
            hits = whole.ray_cast(p + far * n, -n, 2 * far)[3], sleeve.ray_cast((p + far * n) * s, -n * s, 2 * far)[3]
            return max(far - h for h in (*hits, 2 * far) if h is not None)
        return above

    def joint(self, P):
        """How near a place on the body is to the rim of the sleeve: 1 at the rim and below the sleeve, 0 a little away from it."""
        if self.seam is None:
            return np.zeros(len(P))
        d, inside = self.under(P)
        return np.where(inside & (d < .14), 1.0, smoothstep(.030, .004, d))

    def claws(self, look):
        """Claws of thumb and fingers: base, direction, length, thickness and bone (+X side). tips: how far a finger's claw reaches beyond its end, and its thickness."""
        out = []
        tl, tr = look['thumb']
        a = self.bone_line(1.97)[0][0]
        d = self.thumb_d
        out.append((self.at(*a) + d * .022 + self.ez * .004, d, tl, tr, 'WingThumbClaw_R', self.ex * .3 + self.ez * .9))
        for k, q in enumerate(self.dg):                      # over the last ring of the finger; its end, where the skin has its corner, stays inside the claw
            c, T, _ = self.finger(k, np.array([RINGS[3] - .004, 1.0]))
            d = self.out(unit(c[1] - c[0]))
            out.append((self.at(*c[0]), d, np.linalg.norm(c[1] - c[0]) + look['tips'][0], look['tips'][1], 'WingDigit%d_02_R' % (k + 1), -self.ey * .7 - self.ez * .5))
        return out

    # ------------------------------------------------------------ texture
    def layout(self, Q):
        m = .012
        self.s0, self.f1 = Q[:, 0].min() - m, Q[:, 1].max() + m
        ds, df = Q[:, 0].max() + m - self.s0, self.f1 - Q[:, 1].min() + m
        self.k = min(.99 / ds, .4925 / df)
        self.df = df
        self.top, self.low = (.005, .005), (.0075 + df * self.k, .005)

    def flat_uv(self, p, side):
        u, v = (self.top, self.low)[side]
        p = np.asarray(p, float)
        return np.stack([u + (self.f1 - p[..., 1]) * self.k, v + (p[..., 0] - self.s0) * self.k], -1)

    def bones2(self, P):
        """Per bone (arm, then the fingers): signed distance across, place along (0..1), half width there."""
        out = []
        x = np.linspace(-.6, 2.0, 74)
        lines = [(self.bone_line(x)[0], x)]
        lines += [(self.finger(k, RINGS)[0], RINGS) for k in range(len(self.dg))]
        for n, (C, t) in enumerate(lines):
            a, b = C[:-1], C[1:] - C[:-1]
            q = P[:, None] - a[None]
            k = np.clip((q * b).sum(-1) / np.maximum((b * b).sum(-1), 1e-12), 0, 1)
            d = q - k[..., None] * b
            i = np.argmin((d * d).sum(-1), 1)
            j = np.arange(len(P))
            e = unit(b[i])
            across = ((P - a[i]) * np.stack([-e[:, 1], e[:, 0]], -1)).sum(-1)
            dist = np.sqrt((d[j, i] ** 2).sum(-1))
            at = t[i] + k[j, i] * (t[i + 1] - t[i])
            if n == 0:
                half = np.where(across > 0, np.interp(at, self.arm[:, 0], self.arm[:, 1]), np.interp(at, self.arm[:, 0], self.arm[:, 2]))
                half = half * (1 + (.25 * smoothstep(.30, .05, at) if self.cuff else 0))
            else:
                half = np.interp(at, RINGS, np.maximum(self.rad, .004))
            if n == 0:                                       # in the bend of the elbow its front side runs on in a curve, without a notch
                D = [np.linalg.norm(P - c0 - np.clip((P - c0) @ v / (v @ v), 0, 1)[:, None] * v, axis=1) - self.arm[np.argmin(np.abs(self.arm[:, 0] - w_)), 1]
                     for c0, v, w_ in ((self.S, self.E - self.S, .75), (self.E, self.W - self.E, 1.25))]
                half = half + (across > 0) * np.maximum(self.crook - np.abs(D[0] - D[1]), 0) ** 2 / (4 * self.crook)
            out.append((np.sign(across) * dist, at, half))
        return out

    def panels(self, P):
        """Place inside the skin: panel, across it (0..1 from bone to bone) and along it (0 at the bone, 1 at the edge), width there."""
        k = np.full(len(P), -1)
        u, v, w = np.zeros(len(P)), np.zeros(len(P)), np.full(len(P), .3)
        best = np.full(len(P), 1e9)
        for n, cols in enumerate(self.mem):
            C = np.array([[c[min(i, len(c) - 1)] for i in range(5)] for c in cols])      # columns x rows x 2
            m, r = len(C), 5
            wide = np.linalg.norm(C[-1] - C[0], axis=-1)
            for i in range(m - 1):
                for j in range(r - 1):
                    A, B, D, E = C[i, j], C[i + 1, j], C[i, j + 1], C[i + 1, j + 1]
                    for T, U, Vv in (((A, B, E), (i, i + 1, i + 1), (j, j, j + 1)), ((A, E, D), (i, i + 1, i), (j, j + 1, j + 1))):
                        a, e1, e2 = T[0], T[1] - T[0], T[2] - T[0]
                        det = e1[0] * e2[1] - e1[1] * e2[0]
                        if abs(det) < 1e-9:
                            continue
                        q = P - a
                        b1, b2 = (q[:, 0] * e2[1] - q[:, 1] * e2[0]) / det, (e1[0] * q[:, 1] - e1[1] * q[:, 0]) / det
                        out = np.maximum(np.maximum(-b1, -b2), b1 + b2 - 1) * np.sqrt(abs(det))
                        hit = (out < best) & (out < .05)
                        best[hit] = np.maximum(out[hit], 0) + 1e-9 * (out[hit] > 0)
                        k[hit] = n
                        u[hit] = (U[0] + b1[hit] * (U[1] - U[0]) + b2[hit] * (U[2] - U[0])) / (m - 1)
                        v[hit] = (Vv[0] + b1[hit] * (Vv[1] - Vv[0]) + b2[hit] * (Vv[2] - Vv[0])) / (r - 1)
        for n in range(len(self.mem)):
            C = np.array([[c[min(i, len(c) - 1)] for i in range(5)] for c in self.mem[n]])
            h = k == n
            w[h] = np.interp(v[h] * 4, np.arange(5), np.linalg.norm(C[-1] - C[0], axis=-1))
        return k, u, v, w

    def rim(self, P):
        """Distance to the free edge of the skin."""
        d = np.full(len(P), 9.0)
        E = list(self.rims)
        if self.web:
            E.append(self.front_web)
        for C in E:
            for a, b in zip(C[:-1], C[1:]):
                e = b - a
                k = np.clip((P - a) @ e / max(e @ e, 1e-12), 0, 1)
                d = np.minimum(d, np.linalg.norm(P - a - k[:, None] * e, axis=1))
        return d

    def paint(self, look):
        """Colour weights (R, G, B of the three wing colours, A light through the skin) and a tone map.

        look: 'top' and 'low' with warm = how much of the second and third colour the skin shows, least = how much of it even at the bones,
        plates = how firmly the plates on the fingers are drawn, hue = rows (grey, r, g, b) that turn the greys of arm and fingers into the darks of the body, gold = share of the third colour, rim = how far the first colour comes in from the free edge (metres), glow = light through it, vein = tint of the veins; 'ink' = colour of the lines, 'fold' = the wing at rest (see BatFlap.folded), 'scales' = look of those on the arm."""
        r, q = self.res, 4
        S = Sheet(r)
        w = int((self.low[0] - .0013) * r)
        arm = self.scaled(look['top'].get('arm', .86), look.get('fold'), **look.get('scales', {}))
        for side, key in ((0, 'top'), (1, 'low')):
            L = look[key]
            u0, v0 = (self.top, self.low)[side]
            x0, x1 = side * w, w if side == 0 else r
            gy, gx = np.mgrid[0:r:q, x0:x1:q] + .5 * q
            place = lambda y, x: np.stack([(y / r - v0) / self.k + self.s0, self.f1 - (x / r - u0) / self.k], -1)
            G = place(gy, gx)
            shape, P = gy.shape, G.reshape(-1, 2)
            up = lambda A: enlarge(np.asarray(A, float).reshape(shape), q, (r, x1 - x0))
            Y, X = np.mgrid[0:r, x0:x1] + .5
            fine = place(Y, X)
            # beyond the ends of a bone the sign of its distance flips from one place to the next; between the two lies no bone
            wide = lambda d, a: np.where(d > .12, np.where(a < 0, -d, d), a)
            B = [(wide(up(np.abs(a)), up(a)), up(t), up(h)) for a, t, h in self.bones2(P)]
            kp, uu, vv, ww = self.panels(P)
            uu, vv, ww, edge = up(uu), up(vv), up(ww), up(self.rim(P))
            near = edge < .022                               # the line along the edge needs the exact distance, or it breaks into dashes
            edge[near] = self.rim(fine[near])
            kn = np.repeat(np.repeat(kp.reshape(shape), q, 0), q, 1)[:r, :x1 - x0]
            if self.web:                                     # all skin in front of the arm belongs together, however near the columns behind the arm are
                a, h = B[0][0], B[0][2]
                kn = np.where((a * np.sign(self.bones2(np.mean(self.front_web, 0)[None])[0][0][0]) > .5 * h), -1, kn)
            uu, vv, ww = (np.where(kn < 0, c, a) for a, c in ((uu, .37), (vv, .55), (ww, .30)))       # the skin in front of the elbow is a piece without columns
            for n in range(len(self.dg) - 1):                # by its distance from both fingers: so veins and folds bend like them, without corners
                m = kn == n
                a, b = np.abs(B[n + 1][0][m]), np.abs(B[n + 2][0][m])
                uu[m] = a / np.maximum(a + b, 1e-6)
            m = kn == len(self.dg) - 1                       # behind the forearm they radiate from the wrist, and there are none behind the upper arm
            d = fine[m] - self.W
            a = lambda d: np.arctan2(-d[..., 1], d[..., 0]) % (2 * np.pi)
            a0, a1 = a(self.E - self.W), np.radians(self.dg[-1]['a'])
            uu[m], ww[m] = np.clip((a0 - a(d)) / (a0 - a1), -.4, 1.1), (a0 - a1) * np.linalg.norm(d, axis=-1)
            quiet = np.where(m, smoothstep(.10, .30, uu), 1.0)
            gap = np.min([np.abs(a) - h for a, t, h in B], 0)              # metres to the next bone
            # --- skin: red at the bones, glowing in the middle, streaks that run from the bones to the edge
            col = kn * 7.3
            n1 = noise(uu * 4 + col, vv * 1.7 + col, 3) * .7 + noise(uu * 9 + col, vv * 2.8, 5) * .3
            n2 = noise(uu * 17 + col, vv * 5.0, 8)
            rel = np.clip(gap / np.clip(ww * .5, .05, .20), 0, 1)
            k = L['warm'] * smoothstep(.02, .62, rel + .10 * (n1 - .5)) * (.42 + .58 * smoothstep(.05, .75, vv)) + .30 * L['warm'] * (n1 - .5) * smoothstep(.0, .3, rel)
            k = k * (1 - .85 * smoothstep(L.get('rim', 1e-4), 0, edge + .30 * L.get('rim', 0) * (n1 - .5)))
            k = L.get('least', 0) + (1 - L.get('least', 0)) * np.clip(k, 0, 1)
            gold = smoothstep(.62, 1.0, k) * L.get('gold', .7)
            C = np.stack([1 - k, k * (1 - gold), k * gold], -1)
            T = L.get('tone', .92) * (1 + .09 * (n1 - .5) + .03 * (n2 - .5))
            T = T * (1 - .30 * smoothstep(.055, 0, gap)) * (1 - .10 * smoothstep(.30, .02, vv))
            T = T * (1 + .05 * smoothstep(.45, .9, rel))
            crease = np.abs(np.mod(uu * 4 + .04 * np.sin(vv * 9 + col), 1) - .5) * ww / 4            # folds of the skin when it closes
            T = T * (1 - .13 * smoothstep(.007, .001, np.abs(crease - .5 * ww / 4)) * smoothstep(.10, .35, vv) * smoothstep(1.0, .80, vv) * smoothstep(.38, .56, n1))
            T = T[..., None] * np.ones(3)                   # veins: long quiet lines from the bones to the edge, each with a side branch
            for u1, bow, v1, dark in ((.24, .05, .10, .40), (.50, -.06, .04, .55), (.74, .05, .16, .40)):
                at = u1 + bow * np.sin(vv * 2.6 + col + 9 * u1)
                broad = .0046 * (1 - .55 * vv)
                branch = np.where(vv > .46, np.abs(uu - at - np.sign(bow) * .22 * (vv - .46)) * ww, 9)
                j = np.maximum(smoothstep(broad, .25 * broad, np.abs(uu - at) * ww) * smoothstep(v1, v1 + .20, vv), .7 * smoothstep(.8 * broad, .2 * broad, branch)) * smoothstep(.97, .62, vv) * dark * L.get('veins', 1.0) * quiet
                T = T * (1 - j[..., None] * (1 - np.array(L.get('vein', (.80, .52, .50)))))
            ink = .92 * smoothstep(.0042, .0018, edge)
            T = T * (1 + .10 * smoothstep(.0145, .0075, edge) * smoothstep(.0035, .0060, edge))[..., None]
            glow = L.get('glow', .8) * smoothstep(.004, .06, gap) * smoothstep(.002, .012, edge)
            solid = np.zeros(T.shape[:2])
            # --- where it grows out of the flank the scales of the body run up the skin and come to an end
            i, tint, k = self.scaly(fine, L.get('arm', .86))
            if len(i[0]):
                T[i] = T[i] * (1 - k) + (ramp(tint, L['hue']) if 'hue' in L else tint[:, None]) * k
                C[i] = C[i] * (1 - k) + np.array(L.get('bone', (1.0, 0, 0))) * k
                ink[i], glow[i] = ink[i] * (1 - k[:, 0]), glow[i] * (1 - k[:, 0])
            # --- bones: rounded, the arm with the scales of the body, the fingers smooth with a knuckle, an ink line at both sides
            for n, (a, t, h) in enumerate(B):
                x = np.clip(np.abs(a) / h, 0, 1.5)
                on = x <= 1.0
                if n == 0:
                    on &= (t < 1.985)
                    root = smoothstep(.02, .30, t) if self.cuff else 1.0          # where it grows out of the shoulder it looks like the skin around it
                    bt = arm[:, x0:x1] * (1 - L.get('round', .30) * x ** 2.2 * root)
                else:
                    ln = self.dg[n - 1]['l']
                    knob = np.exp(-((t - RINGS[2]) * ln / .030) ** 2) + np.exp(-(t * ln / .045) ** 2)
                    bt = L.get('fingers', .90) * (1 - .32 * x ** 2.0) + .10 * knob * (1 - x ** 2)
                    at_ = t * ln / .036
                    plate = np.mod(at_ + .24 * np.sin(1.9 * at_ + 2.1 * n) + .10 * np.sin(4.3 * at_ + n) - .42 * x ** 1.7, 1)       # uneven plates lie across it where it leaves the palm; further out it is smooth
                    bt = bt * (1 + L.get('plates', 0) * smoothstep(.58, .06, t) * smoothstep(1.0, .70, x) * (.06 * smoothstep(.50, .92, plate) - .22 * smoothstep(.22, .02, plate)))
                cover = np.clip((h - np.abs(a)) * r * self.k + .5, 0, 1) * (on | (x <= 1.1) & (n > 0) | (x <= 1.1) & (t < 1.985))      # no steps at its edge
                line = .95 * smoothstep(.0038, .0007, np.abs(h - np.abs(a) - .0006)) * (smoothstep(.02, .20, t) if n == 0 else 1) * (x <= 1.1)
                f = cover[..., None]
                T = T * (1 - f) + (ramp(np.clip(bt, 0, 1), L['hue']) if 'hue' in L else np.clip(bt, 0, 1)[..., None] * np.array([1.0, .97, .97])) * f
                C = C * (1 - f) + np.array(L.get('bone', (1.0, 0, 0))) * f
                ink = np.maximum(ink * (1 - cover), line)
                glow = glow * (1 - cover)
                solid = np.maximum(solid, cover)
            # palm: the knot where all bones meet, with the last scales of the arm
            c = .5 * (self.W + self.H)
            d = np.linalg.norm((fine - c) @ np.array([self.dir2(self.mid), self.front(self.mid)]).T / np.array([.062, .082]), axis=-1)
            kk = (smoothstep(1.08, .92, d) * (1 - solid) + smoothstep(1.55, .50, d) * solid)[..., None]          # the bones run softly into it
            knot = arm[:, x0:x1] * (1.03 - .20 * np.clip(d, 0, 1) ** 2)
            T = T * (1 - kk) + (ramp(knot, L['hue']) if 'hue' in L else knot[..., None]) * kk
            C = C * (1 - kk) + np.array(L.get('bone', (1.0, 0, 0))) * kk
            ink = np.maximum(ink * (1 - kk[..., 0]), .5 * smoothstep(.07, .02, np.abs(d - 1)) * (1 - solid))
            S.put((slice(0, r), slice(x0, x1)), np.ones(shape_(T), bool), C, np.clip(T, 0, 1), ink, glow * (1 - kk[..., 0]), look.get('ink', INK))
        return S.maps()

    def scaly(self, fine, tone, reach=.42, size=.054, fade=.62):
        """The scales that run from the flank onto the skin behind the arm, close by close there, single ones further out, and fainter and fainter (fade).
        fine: places of the texels (rows, columns, 2). Returns the texels that they reach, their grey and how far they cover the skin."""
        a, b = self.sole
        e, mid = b - a, .5 * (a + b)
        def foot(q):
            to = q - a - np.clip((q - a) @ e / (e @ e), 0, 1)[:, None] * e
            return np.linalg.norm(to, axis=1), to
        i = np.nonzero(np.abs(fine - mid).max(-1) < reach + .5 * np.linalg.norm(e))
        q = fine[i]
        on = foot(q)[0] < reach
        i, q = tuple(j[on] for j in i), q[on]
        far = np.array([3.0, 0])                             # away from the middle plane of the body, where scales are mirrored
        flat = lambda q: np.column_stack([q, np.zeros(len(q))])
        root = lambda Q: foot(Q[:, :2] - far)
        c = SimpleNamespace(P1=flat(q + far), N1=np.tile([0.0, 0, 1], (len(q), 1)), px=np.full(len(q), 1.25 / self.k / self.res), tone=np.full((len(q), 3), float(tone)), mask=np.zeros((len(q), 4)))
        n, r = 9, np.linspace(-1, 1, 9) * (reach + .5 * np.linalg.norm(e))
        V = flat(far + mid + np.stack(np.meshgrid(r, r, indexing='ij'), -1).reshape(-1, 2))
        F = np.array([t for x in range(n - 1) for y in range(n - 1) for o in (x * n + y,) for t in ((o, o + n, o + n + 1), (o, o + n + 1, o + 1))])
        away = self.mid_web - mid
        def way(Q):
            d, to = root(Q)
            return flat(unit(.6 * unit(away) + .4 * to / np.maximum(d, 1e-6)[:, None]))
        thin = lambda Q: np.random.default_rng(5).random(len(Q)) < smoothstep(.74 * reach, .30 * reach, root(Q)[0])
        scales.lay(c, SimpleNamespace(worn=V, V=V.copy(), F=F), lambda Q: size * (1 - .35 * root(Q)[0] / reach), way, lambda Q, N: thin(Q), lambda Q: np.ones((len(Q), 4)),
                   bold=lambda Q: 1 - .5 * root(Q)[0] / reach, hint=0, sharp=(1.25, .25), turn=7, facet=.115, tone=tone + .005, firm=.74, dark=.24, shadow=.007, order=lambda Q: -root(Q)[0])
        d = foot(q)[0]
        k = np.maximum(c.mask[:, 0], smoothstep(.36 * reach, .18 * reach, d)) * (1 - fade * smoothstep(.20 * reach, .75 * reach, d))
        return i, np.clip(c.tone.mean(1), 0, 1), np.clip(k, 0, 1)[:, None]

    def along(self, P):
        """Places along the arm in metres from the shoulder, and how far they belong to the forearm."""
        q = np.stack([(P - self.o) @ self.ex, (P - self.o) @ self.ey], -1)
        a, b = unit(self.E - self.S), unit(self.W - self.E)
        k = smoothstep(-.10, .10, (q - self.E) @ unit(a + b))
        return (q - self.S) @ a * (1 - k) + (np.linalg.norm(self.E - self.S) + (q - self.E) @ b) * k, k

    def eased(self, V, N, W, fold):
        """Places and normals on the wing halfway between spread and at rest."""
        m = Motion(self.rig, 1 / 60)
        f = BatFlap(m, self)
        f.apply(f.pose(), f.folded(**fold), .5)
        S = m.skin([0])
        W = W.reshape(-1, W.shape[-1])
        return deform(V.reshape(-1, 3), W, S)[0].reshape(V.shape), unit(np.einsum('vj,jab,vb->va', W, S[0][:, :3, :3], N.reshape(-1, 3))).reshape(N.shape)

    def scaled(self, tone, fold=None, **look):
        """Greys of the arm as a picture. The last scales of the shoulder run over the rim of the sleeve; the next ones lie towards the hand, firm at first and only hinted at further out.
        Every one has its place in space, on a wing that is half folded, so that none is stretched where the sleeve rises out of the shoulder, neither in flight nor at rest. look: see scales.lay."""
        from mathutils import Vector, bvhtree
        uv, V, N, W, own = self.sleeve
        V1, N1 = (V, N) if fold is None else self.eased(V, N, W, fold)
        at, has, _ = raster(uv.reshape(-1, 2), np.arange(3 * len(uv)).reshape(-1, 3), self.res, {'P': V1.reshape(-1, 3), 'N': N1.reshape(-1, 3)}, 6)
        P, out = at['P'], np.full(has.shape, float(tone))
        c = SimpleNamespace(P1=P, N1=unit(at['N']), px=np.full(len(P), 1.25 / self.k / self.res), tone=np.full((len(P), 3), float(tone)), mask=np.zeros((len(P), 4)))
        # every triangle of the arm as it is built and as it is worn here, and the way from one to the other
        V, V1 = V[own], V1[own]
        side = lambda T: unit(np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]) + 1e-15)
        frame = lambda T: np.stack([T[:, 1] - T[:, 0], T[:, 2] - T[:, 0], side(T)], -1)
        J, up = frame(V1) @ np.linalg.pinv(frame(V)), side(V1)
        F = np.arange(3 * len(V)).reshape(-1, 3)
        tree = bvhtree.BVHTree.FromPolygons(V.reshape(-1, 3).tolist(), F.tolist())
        on = lambda Q: np.array([tree.find_nearest(Vector(q))[2] for q in Q], int)
        part = lambda Q, *v: np.interp(self.along(Q)[0], np.array([0, .25, .60, .95, 1.4]), v)
        a, b = self.out(unit(self.E - self.S)), self.out(unit(self.W - self.E))
        joined = self.scales is not None and self.seam is not None
        new = (lambda Q: 1 - (smoothstep(.15, .02, self.under(Q)[0]) * self.arriving(Q, self.flow(Q)))[:, None]) if joined else lambda Q: np.ones((len(Q), 1))             # 0 at the rim where they still lie as on the shoulder

        def way(Q):
            k, n = self.along(Q)[1][:, None], new(Q)
            return np.einsum('nab,nb->na', J[on(Q)], (self.flow(Q) * (1 - n) if joined else 0) + unit(a * (1 - k) + b * k) * n)
        order = lambda Q: (Q - self.o) @ [0, .8, .6] * joined - self.along(Q)[0]               # each one lies over those towards which it points
        if joined:                                           # where the scales of the shoulder don't run onto the arm, its own first ones come out from below the rim
            R = self.off(self.seam[0])[0]
            go = np.linalg.norm(np.roll(R, -1, 0) - R, axis=1)
            way_ = np.concatenate([[0], np.cumsum(go)])
            R = np.stack([np.interp(np.arange(0, way_[-1], .034), way_, np.append(R[:, j], R[0, j])) for j in range(3)], 1)
            R = R[self.arriving(R + .06 * (R.mean(0) + .1 * self.ex - R), self.flow(R)) < .5]
            t = on(R + .03 * (R.mean(0) + .1 * self.ex - R)) if len(R) else np.zeros(0, int)
            D = unit(np.einsum('nab,b->na', J[t], a))
            look = dict(more=(V1[t, 0] + np.einsum('nab,nb->na', J[t], R - V[t, 0]) - .034 * D, up[t], R - .04 * a, D), **look)
        scales.lay(c, SimpleNamespace(worn=V1.reshape(-1, 3), V=V.reshape(-1, 3), F=F), lambda Q: part(Q, .046, .046, .042, .036, .028), way, lambda Q, N: np.ones(len(Q), bool), lambda Q: np.zeros((len(Q), 4)),
                   **dict(dict(bold=lambda Q: part(Q, 1.0, .90, .75, .55, .40), hint=lambda Q: part(Q, 0, .08, .36, .55, .72), sharp=(1.25, .25), size=(1.95, 1.50), turn=5, facet=.115, tone=tone + .005, firm=.74,
                               dark=.24, shadow=.007, order=order), **look))
        if joined:
            def over(R, N, D, s):
                """Those that reach over the rim, and the ones that would lie close behind it, lifted onto the sleeve."""
                R, N, D, (d, inside) = R.copy(), N.copy(), D.copy(), self.under(R)
                drawn = (d < np.where(inside, .030, 1.95 * s + .010)) & (self.arriving(R, D) > .35)
                for i in np.flatnonzero(drawn):
                    q, _, t, _ = tree.find_nearest(Vector(R[i]))
                    to = V1[t, 0] + J[t] @ (np.array(q) - V[t, 0])
                    R[i], N[i], D[i] = (to, up[t], J[t] @ D[i]) if inside[i] else (R[i] + to - np.array(q), N[i], D[i])
                return R, N, unit(D - N * (D * N).sum(1, keepdims=True)), drawn
            self.scales(c, place=over)
        out[has] = c.tone.mean(1)
        return out

    def flap(self, m):
        return BatFlap(m, self)

    def hang(self, rig, rear):
        """The skin behind the arm hangs on its hidden bones as it lies best in all the movements. Returns the weights of all points."""
        from .flight import Flyer
        self.rear = webbing.Web(rear, rig, self.at(*self.E), self.ez, ['WingWeb%d_R' % i for i in range(len(self.web_bones))])
        self.rear.learn(Flyer(rig, self, self.move).moves().values())
        return self.rear.weights(rear['W'])

    def tie(self, m):
        """Moves the hidden bones behind the arm in every frame of the motion m."""
        self.rear.carry(m)


def evened(F, V, H, single, rounds=12):
    """The same skin without slivers, which would crease: its places move between their neighbours, and of the two ways to part four corners
    into two faces always the one with the wider angles. F: faces; V, H: places in the flat and heights; single: corners that stay, where both
    sheets are one; no face may have three of them. Returns the faces and the new places and heights."""
    F0, F, X = [tuple(f) for f in F], [tuple(f) for f in F], {i: np.array(V[i], float) for f in F for i in f}
    area = lambda a, b, c: float((X[b] - X[a])[0] * (X[c] - X[a])[1] - (X[b] - X[a])[1] * (X[c] - X[a])[0])
    wide = lambda a, b, c: np.arctan2(abs(area(a, b, c)), (X[b] - X[a]) @ (X[c] - X[a]))
    for turn in range(rounds + 1):
        for _ in range(400):
            at, best = {}, (np.pi + .02, None)
            for i, f in enumerate(F):
                for k in range(3):
                    at.setdefault(frozenset((f[k], f[(k + 1) % 3])), []).append(i)
            for e, fs in at.items():
                if len(fs) == 2:
                    a, b = e
                    c, d = (next(k for k in F[i] if k not in e) for i in fs)
                    if c != d and area(a, c, d) * area(b, c, d) < -1e-8 and not any({c, d, k} <= single for k in e):
                        best = max(best, (wide(c, a, b) + wide(d, a, b), (fs, a, b, c, d)), key=lambda x: x[0])
            if best[1] is None:
                break
            (i, j), a, b, c, d = best[1]
            F[i], F[j] = (c, d, a), (d, c, b)
        if turn < rounds:                                    # to the middle of the faces around it
            to = {i: np.zeros(3) for i in X}
            for f in F:
                k = abs(area(*f))
                for i in f:
                    to[i] += k * np.array([*(sum(X[j] for j in f) / 3), 1])
            X.update({i: .4 * X[i] + .6 * t[:2] / t[2] for i, t in to.items() if i not in single})
    out = {}
    for i in X:
        if i not in single:                                  # as high as the skin was there
            best = 9.0, H[i]
            for a, b, c in F0:
                u, v, d = V[b] - V[a], V[c] - V[a], X[i] - V[a]
                det = u[0] * v[1] - u[1] * v[0]
                if abs(det) > 1e-9:
                    s, t = (d[0] * v[1] - d[1] * v[0]) / det, (u[0] * d[1] - u[1] * d[0]) / det
                    best = min(best, (max(-s, -t, s + t - 1, 0.0), (1 - s - t) * H[a] + s * H[b] + t * H[c]))
            out[i] = X[i], best[1]
    return F, out


def shape_(A):
    return A.shape[:2]


def turn_to(a, b):
    """The shortest turns from the directions a to the directions b."""
    x = np.cross(a, b)
    return about(x + 1e-12, np.degrees(np.arctan2(np.linalg.norm(x, axis=-1), (a * b).sum(-1))))


def enlarge(A, q, shape):
    """Bilinear enlargement by q, blocks centred."""
    def axis(A, n):
        x = np.clip((np.arange(n) + .5) / q - .5, 0, len(A) - 1)
        i = np.minimum(x.astype(int), len(A) - 2)
        f = (x - i).reshape((-1,) + (1,) * (A.ndim - 1))
        return A[i] * (1 - f) + A[i + 1] * f
    return axis(axis(A, shape[0]).T, shape[1]).T


def noise(x, y, seed=0):
    """Smooth random values between 0 and 1."""
    i, j = np.floor(x), np.floor(y)
    f, g = smoothstep(0, 1, x - i), smoothstep(0, 1, y - j)
    h = lambda a, b: hash01(a, b, seed)
    return (h(i, j) * (1 - f) + h(i + 1, j) * f) * (1 - g) + (h(i, j + 1) * (1 - f) + h(i + 1, j + 1) * f) * g


# ---------------------------------------------------------------- movement
class BatFlap(Flap):
    """Pose of both bat wings from the same curves as the feathered ones."""
    def __init__(self, m, wing):
        self.m, self.w = m, wing
        self.n0 = wing.ez
        self.dih = np.degrees(np.arctan2(wing.ex[2], wing.ex[0]))
        self.closed = getattr(wing, 'closed', 9.0)       # angle between the fingers of a closed hand

    def pose(self, up=0.0, back=0.0, twist=0.0, elbow=0.0, wrist=0.0, bend=0.0, hand=0.0, close=0.0, flex=0.0, slot=0.0, wash=0.0):
        """up: lift of the arm; back: sweep; twist: leading edge up; elbow, wrist: folding in the plane; bend, hand: lift of
        forearm and hand against the arm; close: 0 = fingers spread, 1 = closed; flex: fingertips bent up; wash: rear edge lifted."""
        w, n, m = self.w, self.n0, self.m
        up, back, twist, elbow, wrist, bend, hand, close, flex, wash = (np.broadcast_to(np.asarray(k, float), (m.n,)) for k in (up, back, twist, elbow, wrist, bend, hand, close, flex, wash))
        B = about(Y, -up) @ about(Z, -back) @ about(np.array([1.0, 0, 0]), twist)
        D = {'WingShoulder': B @ about(Y, np.full(m.n, self.dih))}
        D['WingElbow'] = about(n, elbow) @ about(w.ey, -bend)
        D['WingWrist'] = about(n, -wrist) @ about(w.ey, -hand)
        nd = len(w.digits)
        for k, (name, a, b) in enumerate(w.digits):
            goal = w.mid + (k - (nd - 1) / 2) * self.closed
            D[name + '_01'] = about(n, close * (w.dg[k]['a'] - goal)) @ about(np.cross(a, n), .35 * flex)
            D[name + '_02'] = about(np.cross(b, n), .75 * flex)
        return self.membrane(D, sag=np.clip(.40 * flex - 9 * np.maximum(close, 0), -12, 12), rear=.5 * wash + .25 * flex)

    def membrane(self, D, sag=0.0, rear=0.0, near=None):
        """Bones of the skin between the fingers: halfway between their neighbours, lifted by sag (degrees). rear: the same for the skin behind the arm (see webbing.py)."""
        w, n = self.w, self.n0
        ax = lambda d: np.cross(w.out(d), n)
        for k, (name, par, p, d) in enumerate(w.skins):
            D[name] = slerp(D[w.digits[k][0] + '_01'], D[w.digits[k + 1][0] + '_01'], .5) @ about(ax(d), sag)
        D['rear'] = rear
        return D

    def folded(self, E, W, hand, digits, arm_n=(1, 0, 0), fore_n=(1, 0, 0), hand_n=(1, 0, 0), digit_n=(1, 0, 0), bend=0.0, sag=-12.0, rear=0.0, gather=(), thumb=None):
        """Wing at rest, given by the places of elbow and wrist and the directions of palm and fingers (front to rear).
        gather: how much of its length the skin between the fingers keeps when it is drawn in, one value per skin bone; thumb: where its claw points."""
        w, n = self.w, self.n0
        S, E0, W0, H0 = w.at(*w.S), w.at(*w.E), w.at(*w.W), w.at(*w.H)
        h = unit(np.asarray(E, float) - S)
        e = S + h * np.linalg.norm(E0 - S)
        f = unit(np.asarray(W, float) - e)
        A = {'WingShoulder': basis(h, arm_n) @ basis(E0 - S, n).T, 'WingElbow': basis(f, fore_n) @ basis(W0 - E0, n).T, 'WingWrist': basis(hand, hand_n) @ basis(H0 - W0, n).T}
        D = {'WingShoulder': A['WingShoulder'], 'WingElbow': A['WingShoulder'].T @ A['WingElbow'], 'WingWrist': A['WingElbow'].T @ A['WingWrist']}
        for (name, a, b), g in zip(w.digits, digits):
            D[name + '_01'] = A['WingWrist'].T @ basis(g, digit_n) @ basis(a, n).T
            D[name + '_02'] = about(np.cross(b, n), bend)[0]
        if thumb is not None:
            now = A['WingWrist'] @ w.thumb_d
            D['WingThumbClaw'] = A['WingWrist'].T @ basis(thumb, unit(np.cross(now, thumb))) @ basis(now, unit(np.cross(now, thumb))).T @ A['WingWrist']
        D = self.membrane(D, sag, rear)
        D = {k: (v[0] if np.ndim(v) == 3 else v) for k, v in D.items()}
        D['gather'] = gather
        return D

    def apply(self, D, fold=None, k=0.0, chest='Chest'):
        aside = {} if fold is None else {n: fold[n] for n in ('gather', 'rear')}
        m = self.m
        m.lift = np.broadcast_to(D['rear'] if fold is None else D['rear'] * (1 - k) + aside['rear'] * k, (m.n,))
        super().apply({n: v for n, v in D.items() if n != 'rear'}, None if fold is None else {n: v for n, v in fold.items() if n not in aside}, k)
        for n, q in enumerate(aside.get('gather', ())):
            for s in 'RL':
                m.size[:, m.rig.idx['WingMembrane%d_%s' % (n, s)], 1] = 1 + (q - 1) * np.broadcast_to(k, (m.n,))

    def quiver(self, a):
        """The free edge of the skin trembles in the wind."""
        m, w = self.m, self.w
        m.lift = m.lift + a * 1.8 * np.sin(2 * np.pi * (5 * m.t + .19))
        for k, (name, par, p, d) in enumerate(w.skins):
            x = np.cross(w.out(d), self.n0)
            for s, sg in (('R', 1), ('L', -1)):
                i = m.rig.idx[name + '_' + s]
                m.D[:, i] = m.D[:, i] @ about(x if sg > 0 else x * [1, -1, -1], a * 1.8 * np.sin(2 * np.pi * (5 * m.t - .19 * k - (.3 if sg < 0 else 0))))


def lay_sleeve(wing, coat, P, F, W, arm, gap=.010, edge=.007, reach=(-.02, .07), low=.135, fillet=(), least=.0040):
    """Lays the round root of a wing on the skin of the shoulder (shoulder.Coat): `edge` above it at its rim, `gap` elsewhere. It moves with the skin
    under it, at no place lower than `least`. fillet: points of a second ring, which bends the sleeve out of the skin. Returns the places and weights of the points P of the wing, whose
    triangles are F; only the points `arm` belong to the sleeve, not the thin skin behind it."""
    from mathutils import Vector
    tree, C, T, Ws = coat.tree, coat.V, coat.F, coat.W

    def clear(p):
        q, n, i, _ = tree.find_nearest(Vector(p))
        q, n = np.array(q, float), np.array(n, float)
        d = p - q
        return float(np.sign(d @ n) * np.linalg.norm(d)), i, q, n
    E = np.stack([wing.ex, wing.ey, wing.ez], 1)
    a = (P - wing.o) @ E
    at = lambda a: wing.o + E @ a
    arm = np.isin(np.arange(len(P)), arm)
    rim = np.flatnonzero(arm & (a[:, 0] < a[arm, 0].min() + 1e-4))
    root = np.flatnonzero(arm & (a[:, 0] < reach[1]) & (np.hypot(a[:, 1], a[:, 2]) > .055))      # not the head of the bone inside the shoulder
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
    grid = [np.array((i, j, 5 - i - j)) / 5 for i in range(6) for j in range(6 - i) if max(i, j, 5 - i - j) < 5]
    for _ in range(12):                                         # nor may the skin come through between the points
        worst = 0
        for f in near:
            for b in grid:
                d, _, _, n = clear(at(b @ a[f]))
                if d < least:
                    worst += 1
                    a[f] += E.T @ n * (least + .0005 - d) * .8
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
