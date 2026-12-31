"""Head of dragon and wyvern: skull, a jaw that opens, brow, eyes, teeth and horns, with painting and bridle.

Places are given on the head's own axes: f forward, u up, x to the side, in units of the head's size. A species passes its
tables; what is not given stays as on the dragon. The mouth is modelled open and closed afterwards, so that lips and
gums are clean surfaces and not two skins that touch.
"""
import numpy as np
from .shapes import Loft, Ellipsoid, rot, unit
from .parts import Part, tube, claw, disc_cap, sphere_patch, lid, lash, outward
from .skin import HalfTube, Front
from .uvpaint import smoothstep
from .motion import about
from . import scales

UP = np.array([0, 0, 1.0])
#           texture of the hard parts: columns for horns, plates and claws; along the piece from the root (top) to the tip (bottom)
HORN_BOX, PLATE_BOX, CLAW_BOX, FIN_BOX, SPIKE_BOX = (.52, .02, .74, .98), (.76, .02, .86, .98), (.88, .02, .98, .98), .24, (.02, .02, .22, .98)


def open_base(p, c):
    """Without the triangles of the hidden root."""
    k = (np.linalg.norm(p.V - np.asarray(c, float), axis=1) < 1e-6)
    f = ~k[p.F].any(1)
    use, inv = np.unique(p.F[f], return_inverse=True)
    return Part(p.mat, p.V[use], inv.reshape(-1, 3), uv=p.uv[use], crease=p.crease, tag=p.tag)


def spike(root, d, length, r, back=(0, 0, 1), curve=.25, flat=1.0, segs=4, rings=2, box=PLATE_BOX, mat='accents', tag='spike'):
    """A pointed cone, bent towards `back`, that starts inside the skin."""
    return open_base(claw(mat, root, d, length, r, curve, back, segs, rings, box, flat, tag), root)


# the dragon's tables -------------------------------------------------- f, u, x, half width, above, below
SKULL = [(-.095, .024, 0, .080, .070, .078), (-.025, .030, 0, .104, .090, .084), (.050, .029, 0, .103, .087, .081), (.130, .017, 0, .092, .078, .069),
         (.205, .004, 0, .081, .068, .058), (.275, -.009, 0, .069, .056, .048), (.322, -.019, 0, .055, .044, .040)]
# the brow is a shelf over the eye: its free edge falls in a straight line towards the snout
BROW = [(.210, .044, .036, .022, .013, .012), (.160, .062, .060, .034, .017, .014), (.104, .086, .076, .042, .019, .015), (.045, .108, .084, .042, .020, .017), (-.030, .098, .076, .034, .020, .026)]
#           f, u of the closed jaw, half width, above, below
JAW = [(-.055, -.090, .080, .038, .056), (.030, -.098, .084, .049, .055), (.120, -.101, .078, .051, .050), (.195, -.101, .069, .049, .046), (.260, -.099, .059, .045, .043), (.300, -.095, .049, .040, .040)]
HORN = [(-.018, .070, .060, .044, .044, .044), (-.062, .122, .078, .042, .042, .042), (-.122, .168, .100, .037, .037, .037), (-.192, .206, .116, .030, .030, .030), (-.256, .252, .120, .0215, .0215, .0215),
        (-.302, .308, .112, .0125, .0125, .0125), (-.326, .372, .096, 0, 0, 0)]
HORN2 = [(-.050, .022, .086, .028, .028, .028), (-.112, .046, .114, .025, .025, .025), (-.180, .062, .134, .017, .017, .017), (-.240, .092, .138, 0, 0, 0)]
PLATES = [(.186, .084, .056, .076, .020), (.147, .104, .072, .078, .0235), (.113, .120, .083, .058, .025)]          # over the brow, in front of the bridle: f, u, x, length, half width
CHEEKS = [(-.035, -.022, .098, .105, .024, (-1, .18, .52)), (-.030, -.068, .094, .092, .022, (-1, -.12, .50)), (-.012, -.108, .080, .072, .019, (-1, -.42, .42))]
#           fin behind the cheek: angle and length of its rim, from the upper to the lower root; every second one is a spine
FIN = [(54, .042), (27, .186), (12, .110), (-5, .218), (-23, .114), (-43, .165), (-80, .042)]


class Head:
    def __init__(self, at, nod=12.0, size=1.17, opened=18.0, hinge=(-.030, -.048), eye=(.104, .050, .074), r_eye=.041, gaze=(.80, .62, .02), skull=SKULL, power=2.7, cheek=((.000, -.040, .070), (.050, .095, .060)),
                 brow=BROW, nostril=((.285, .022, .036), (.021, .036, .021)), hook=((.330, -.040, 0), (.038, .022, .026)), jaw=JAW, horns=((HORN, 6), (HORN2, 5)), plates=PLATES, nose_horn=(.296, .020, .074, .021),
                 cheeks=CHEEKS, chin=(.262, -.122, .062, .020), fin=((-.092, -.022, .098), (.45, .12, .88), FIN), slit=.300, socket=(.048, .036, .030)):
        a = np.radians(nod)
        self.o, self.f, self.u, self.x, self.s = np.asarray(at, float), np.array([0, np.cos(a), -np.sin(a)]), np.array([0, np.sin(a), np.cos(a)]), np.array([1.0, 0, 0]), size
        self.open, self.hinge, self.r_eye, self.slit = opened, hinge, r_eye, slit
        self.eye = self.hp(*eye)
        self.gaze = unit(gaze[0] * self.x + gaze[1] * self.f + gaze[2] * self.u)
        self.skull = Loft(self.rows(skull), power=power, cap=(.05, .028))
        self.cheek = self.ball(*cheek)
        self.brow = Loft(self.rows(brow), side=(.80, 0, -.60), cap=(.02, .04))
        self.socket = Ellipsoid(self.eye + self.gaze * .021 - self.u * .006, socket, rot([0, 0, 1], -46))
        self.nose, self.hook = self.ball(*nostril), self.ball(*hook)
        self.jaw = Loft(self.rows([(*self.jawed(f, u), 0, w, a, b) for f, u, w, a, b in jaw]), power=2.6, cap=(.03, .022))
        self.tip = (skull[-1][0], self.jawed(jaw[-1][0], jaw[-1][1]))
        self.horn_rows, self.plates, self.nose_horn, self.cheeks, self.chin_spike, self.fin_ = horns, plates, nose_horn, cheeks, chin, fin

    # ------------------------------------------------------------ places
    def hp(self, f, u, x=0.0):
        """Place on the head."""
        f, u, x = np.broadcast_arrays(np.asarray(f, float), np.asarray(u, float), np.asarray(x, float))
        return self.o + self.s * (f[..., None] * self.f + u[..., None] * self.u + x[..., None] * self.x)

    def hd(self, f, u, x=0.0):
        """Direction in the axes of the head."""
        return unit(f * self.f + u * self.u + x * self.x)

    def hq(self, P):
        """The head's own coordinates (f, u, x) of places."""
        q = (P - self.o) / self.s
        return q @ self.f, q @ self.u, np.abs(q[..., 0])

    def rows(self, R):
        return [[*self.hp(f, u, x), w * self.s, a * self.s, b * self.s] for f, u, x, w, a, b in R]

    def ball(self, p, r):
        """Radii: across, forward, up."""
        return Ellipsoid(self.hp(*p), np.array(r) * self.s, np.stack([self.x, self.f, self.u], 1))

    def jawed(self, f, u, deg=None):
        """Place in the plane of the head after opening the jaw by some degrees."""
        a = np.radians(self.open if deg is None else deg)
        q, w = f - self.hinge[0], u - self.hinge[1]
        return self.hinge[0] + q * np.cos(a) + w * np.sin(a), self.hinge[1] - q * np.sin(a) + w * np.cos(a)

    # ------------------------------------------------------------ skin
    def add(self, s):
        """Skull and jaw to the shape of the body."""
        s.add(self.skull, .045).add(self.cheek, .040).add(self.nose, .024).add(self.hook, .022).add(self.brow, .018)
        s.cut(self.socket, .012)
        s.add(self.jaw, .012)
        return s

    def detail(self, P):
        """Finer triangles around the eyes, along the mouth and at the nostrils."""
        f, u, x = self.hq(P)
        far = lambda f0, f1, u0, u1, k: np.linalg.norm(np.stack([x * k, np.maximum(np.maximum(f - f1, f0 - f), 0), np.maximum(np.maximum(u - u1, u0 - u), 0)], 1), axis=1)
        jaw = .032 + np.maximum(far(.02, .36, -.24, .0, .4) - .03, 0) * .7
        head = .040 + np.maximum(far(-.12, .36, -.24, .15, .6) - .05, 0) * .7
        e = .0155 + np.maximum(np.linalg.norm(P - self.eye, axis=1) - .050, 0) * .32
        n = .022 + np.maximum(np.linalg.norm(P - self.hp(self.slit - .002, .012, .035), axis=1) - .038, 0) * .45
        return np.min([jaw, head, e, n], 0)

    def zones(self):
        return [HalfTube('head', [self.skull, self.cheek, self.brow, self.nose, self.hook], ['Head'], soft=.030, width=.30, size=1.75),
                Front('nose', [self.skull, self.nose, self.hook], ['Head'], soft=.030, origin=self.hp(self.tip[0], 0), axis=self.f, up=self.u, size=1.75),
                HalfTube('jaw', [self.jaw], ['Jaw'], soft=.010, width=.22, size=1.45)]

    def jaw_weights(self, V, W, rig):
        """Only what lies below the gap of the mouth follows the jaw."""
        f, u, _ = self.hq(V)
        q, w = f - self.hinge[0], u - self.hinge[1]
        a = np.degrees(np.arctan2(w, q))
        k = smoothstep(-5, -13, a) * smoothstep(.060, .010, self.jaw.dist(V)) * smoothstep(-.070, .035, f) * smoothstep(.015, .05, np.hypot(q, w))
        j = rig.jidx['Jaw']
        W = W.copy()
        h = smoothstep(-.030, .030, f) * smoothstep(-.26, -.18, u)       # the face is stiff, so that straps and plates lie still on it
        n = [rig.jidx[b] for b in rig.names if b.startswith('Neck_') and b in rig.jidx]
        W[:, rig.jidx['Head']] += h * W[:, n].sum(1)
        W[:, n] *= (1 - h)[:, None]
        W[:, rig.jidx['Head']] += W[:, j]
        W[:, j] = 0
        W = W * (1 - k[:, None])
        W[:, j] = k
        return W

    def close(self, V, N, W, rig):
        """Turn the jaw from the modelled open mouth to the closed one."""
        k = W[:, rig.jidx['Jaw']]
        c = self.hp(*self.hinge)
        R = about([1.0, 0, 0], k * self.open)
        P = c + np.einsum('vij,vj->vi', R, V - c)
        return P, unit(np.einsum('vij,vj->vi', R, N))

    def bones(self, r, neck, ear=(-.085, .010, .095), bit=(.075, -.050, .125)):
        """Joints and sockets of the head; `neck` is the bone that carries it."""
        self.bit = self.hp(*bit)
        r.bone('ChamfronSocket', 'Head', self.hp(.10, .115), (0, 0, 1), socket=True)
        r.pair('ReinBit', 'Head', self.bit, (0, 0, 1), socket=True)
        r.bone('Jaw', 'Head', self.hp(*self.hinge), self.hd(1, -.10))
        r.pair('Ear', 'Head', self.hp(*ear), self.hd(-.80, .35, .62), z=(0, .6, .8))
        for n in ('Eye', 'EyelidUpper', 'EyelidLower'):
            r.pair(n, 'Head', self.eye, self.gaze, z=UP)

    # ------------------------------------------------------------ hard parts
    def horns(self, on_skin):
        """on_skin(p): nearest place on the body and the way out of it."""
        s, out = self.s, []
        for k, (rows, segs) in enumerate(self.horn_rows):
            R = self.rows(rows)
            out.append(open_base(tube('accents', R, segs, uvbox=HORN_BOX, crease=70, tag='horn%d' % k), R[0][:3]))
        for f, u, x, l, r in self.plates:                    # plates over the brow, each one reaches over the next
            c, n = on_skin(self.hp(f, u, x))
            d = self.hd(-1, .10, .16)
            d = unit(d - n * (d @ n))
            out.append(spike(c - n * .006, unit(d + n * .16), l * s, r * s, n, .06, 1.35, 4, 2, PLATE_BOX, tag='plate'))
        if self.nose_horn:
            f, u, l, r = self.nose_horn
            out.append(spike(self.hp(f, u, 0), self.hd(.36, 1), l * s, r * s, -self.f, .35, .8, 5, 2, HORN_BOX, tag='nosehorn'))
        for f, u, x, l, r, d in self.cheeks:
            out.append(spike(self.hp(f, u, x), self.hd(*d), l * s, r * s, self.u, .12, .75, 4, 2, PLATE_BOX, tag='cheek'))
        if self.chin_spike:
            f, u, l, r = self.chin_spike
            out.append(spike(self.hp(f, u, 0), self.hd(-.42, -1), l * s, r * s, -self.f, .30, .9, 4, 2, PLATE_BOX, tag='chin'))
        return out

    def teeth(self, up=((.318, .036, .034, .0085), (.262, .0625, .030, .0085), (.225, .058, .024, .0075), (.185, .062, .026, .0080), (.140, .066, .022, .0075)),
              low=((.288, .032, .030, .0080), (.240, .044, .024, .0072), (.200, .051, .026, .0078), (.155, .057, .022, .0070))):
        """Two fangs reach over the lower lip, the other teeth show when the mouth opens."""
        out, s = [], self.s
        for f, x, l, r in up:
            out.append(spike(self.hp(f, -.043, x), self.hd(-.10, -1, .04), (l + .010) * s, r * s, -self.f, .12, 1.0, 4, 1, (0, 0, 1, 1), 'teeth', 'tooth_up'))
        for f, x, l, r in low:
            out.append(spike(self.hp(f, -.062, x), self.hd(.02, 1, .06), (l + .010) * s, r * s, -self.f, .12, 1.0, 4, 1, (0, 0, 1, 1), 'teeth', 'tooth_low'))
        return out

    def tongue(self):
        rows = self.rows([(.010, -.070, 0, .036, .010, .010), (.100, -.066, 0, .036, .010, .010), (.190, -.062, 0, .030, .009, .009), (.255, -.060, 0, .020, .007, .007), (.290, -.056, 0, 0, 0, 0)])
        return open_base(tube('oral', rows, 6, crease=70, tag='tongue'), rows[0][:3])

    # angry: the upper lid is low at the snout, higher outside
    upper = staticmethod(lambda a: 16 + .34 * a - .0012 * a * a)
    lower = staticmethod(lambda a: -38 + .06 * a + .0034 * a * a)

    def eyes(self):
        out, E, R, G = [], self.eye, self.r_eye, self.gaze
        V, F, s, w = sphere_patch(E, R - .002, G, UP, 76, 58, 4, 2)
        out.append(Part('eye_sclera', V, F, crease=90, tag='sclera'))
        V, F, q = disc_cap(E, R + .0010, unit(G + [-.13, .08, 0]), UP, 74, 2, 12)
        p = Part('eye_iris', V, F, crease=90, tag='iris')
        p.uv = np.stack([.25 + q[:, 0] * .245, .5 - q[:, 1] * .441], 1)
        out.append(p)
        out.append(lid('body', E, R, G, UP, self.upper, 92, 82, 6, 2, .0058, tag='lid_up'))
        out.append(lid('body', E, R, G, UP, self.lower, -90, 82, 6, 2, .0050, tag='lid_low'))
        out.append(lash(E, R + .0058, G, UP, self.upper, 76, 6, 8, .0022, wing=9))
        return out

    carried = {'tooth_low': 'Jaw', 'chin': 'Jaw', 'tongue': 'Jaw', 'sclera': 'Eye_R', 'iris': 'Eye_R', 'lash': 'EyelidUpper_R', 'lid_up': 'EyelidUpper_R', 'lid_low': 'EyelidLower_R'}

    def fin(self):
        """Fin behind the cheek: skin between its spines, thick at the root and thin at the edge."""
        at, n, rim = self.fin_
        o, n = self.hp(*at), self.hd(*n)
        back, up = unit(self.hd(-1, 0, .52) - n * (self.hd(-1, 0, .52) @ n)), unit(self.u - n * (self.u @ n))
        side = lambda a, l: o + self.s * l * unit(np.cos(np.radians(a)) * back + np.sin(np.radians(a)) * up)
        k = len(rim)
        V = np.array([side(*q) for q in rim] + [side(8, .070) + n * .013, side(8, .070) - n * .013])
        F = [[k, i, i + 1] for i in range(k - 1)] + [[k + 1, i + 1, i] for i in range(k - 1)] + [[k, k - 1, 0], [k + 1, 0, k - 1]]
        a, l = np.radians([q[0] for q in rim] + [8, 8]), np.array([q[1] for q in rim] + [.070, .070])
        uv = np.stack([.62 + (np.sin(a) * l) * 1.25, .03 + .94 * np.clip(np.cos(a) * l / (l.max() + .010), 0, 1)], 1)
        return outward(Part('mane', V, np.array(F), uv=uv, crease=80, tag='fin'))

    # ------------------------------------------------------------ painting
    def mouth(self, P):
        """Angle of a place below the hinge of the jaw: 0 = palate, -open = upper side of the open jaw."""
        f, u, x = self.hq(P)
        return np.degrees(np.arctan2(u - self.hinge[1], f - self.hinge[0])), f, u, x

    def chin(self, P):
        """How much a place belongs to the pale lower jaw."""
        a, f, u, x = self.mouth(P)
        front = smoothstep(-9, -12, a) * smoothstep(-.045, -.020, f)
        back = smoothstep(-.050, -.066, u + .10 * (f + .03)) * smoothstep(-.012, -.045, f) * smoothstep(-.17, -.12, f)
        return np.maximum(front, back) * smoothstep(.050, .022, self.jaw.dist(P)) * (np.linalg.norm(P - self.hp(.12, -.08), axis=1) < .42)

    def nostril(self, shape):
        """Place and normal of the +X nostril on the snout."""
        o, d = self.hp(self.slit, .030, .10), -self.x
        for _ in range(60):
            o = o + d * float(shape(o[None])[0]) * .9
        g = np.array([float((shape((o + e * 2e-3)[None]) - shape((o - e * 2e-3)[None]))[0]) for e in np.eye(3)])
        return o, unit(g)

    def no_scales(self, R):
        """Where no scales grow: around the eye and in the gap of the mouth."""
        a, f, u, h = self.mouth(R)
        return (np.linalg.norm(R - self.eye, axis=1) < self.r_eye + .010) | ((a > -15) & (a < -2.5) & (f > -.01) & (self.jaw.dist(R) < .05))

    def paint(self, c, shape):
        """Gums, lips, nostrils, folds and the rim of the eye."""
        P, N = c.P, c.N
        near = np.linalg.norm(P - self.hp(.10, 0), axis=1) < .46
        a, f, u, h = self.mouth(P)
        near &= f > -.12
        # inside of the mouth: gums at the rim, dark at the back
        lip = np.interp(f, [-.03, .05, .15, .25, .33], [.080, .078, .070, .058, .040])
        gap = near & (f > -.035) & (f < .345)
        t = np.radians(self.open)
        up_, low_ = -(N @ self.u), N @ self.hd(np.sin(t), np.cos(t))
        k = np.where(gap & (a > -8) & (a < 14) & (h < lip), smoothstep(.40, .68, up_), 0) + np.where(gap & (a > -38) & (a <= -8) & (h < lip), np.where(a > -26, smoothstep(.40, .68, low_), smoothstep(.80, .94, low_)), 0)
        k = np.clip(k, 0, 1)[:, None]
        back = smoothstep(.26, .02, f)[:, None]
        c.mask[:] *= 1 - k
        c.tone[:] = c.tone * (1 - k) + (np.array([.92, .62, .66]) * (1 - back) + np.array([.52, .26, .32]) * back) * k
        # lips: a pale edge and a dark line where the halves meet
        e = np.minimum(np.abs(up_ - .40) * (a > -8), np.abs(low_ - .40) * (a <= -8) + (a > -8)) + np.where(gap & (h < lip + .02) & (a > -24) & (a < 10), 0, 9)
        c.draw(smoothstep(.30, .08, e) * .62, (.40, .24, .28))
        # nostril: a slanting slit in the side of the nose, its rear end higher
        o, n = self.nostril(shape)
        e1 = -self.f * .92 + self.u * .40
        e1 = unit(e1 - n * (n @ e1))
        q = P - o
        s, t, m = q @ e1, q @ np.cross(n, e1), q @ n
        t = t + 9.0 * (s - .004) ** 2 - .001
        r = np.sqrt((s / .0165) ** 2 + (t / (.0062 + .10 * np.clip(-s, -.012, .012))) ** 2 + (m / .020) ** 2)
        c.draw(np.where(near, smoothstep(2.1, 1.0, r), 0) * .42, (.55, .42, .44))
        c.draw(np.where(near, smoothstep(1.14, .86, r), 0), (.17, .10, .12))
        # folds on the snout behind the nostrils
        for f0, s0 in ((-.042, .55), (-.068, .45), (-.094, .35)):
            c.draw(np.where(near & (u > -.028) & (u < .055), smoothstep(.0030, .0010, np.abs(f - self.slit - f0 - .22 * (u - .01)) * self.s) * smoothstep(-.028, -.008, u) * smoothstep(.055, .035, u), 0) * s0, scales.DARK)
        scales.face(c, self.eye, self.r_eye, self.gaze, self.u, near & (h > .02) & (f > .02) & (f < .19) & (u > -.03))

    # ------------------------------------------------------------ bridle
    def bridle(self, t, fit, nose=(.222, .004), cheek=((.218, -.016), (.170, -.018), (.120, -.021), (.080, -.027), (.052, -.034)), low=((.042, -.036), (.040, -.010), (.039, .020), (.038, .050), (.038, .078)), crown=(.038, .040)):
        """A band over the snout, a strap below the eye to the ring at the corner of the mouth, one behind the eye over the crown."""
        a = np.radians([0, 24, 48, 72, 92, 106])
        band = fit.cast(self.hp(*nose), np.stack([self.hd(.04, np.cos(k), np.sin(k)) for k in a]))[0]
        t.belt('nose', band, .0088, look='cheek', rows=7, middle=(True, False), bone='Head')
        out = lambda rows: fit.cast(np.stack([self.hp(f, u) for f, u in rows]), self.x)[0]
        t.belt('cheek', out(cheek), .0080, look='cheek', rows=6, bone='Head', lift=.0038)
        top = fit.cast(self.hp(*crown), np.stack([self.hd(0, np.cos(k), np.sin(k)) for k in np.radians([48, 32, 16, 0])]))[0]
        t.belt('crown', np.vstack([out(low), top]), .0088, look='cheek', rows=10, middle=(False, True), bone='Head')
        t.hoop('bit', self.bit - self.x * .008, .0175, .0040, off=.0075, bone='Head')
        t.plate('jewel', band[0], 'diadem', .0030, .006, up=self.u + .5 * self.f, lift=.0030, bone='Head', look='gem')
        return {k: 'bridle' for k in ('nose', 'cheek', 'crown', 'bit', 'jewel')}
