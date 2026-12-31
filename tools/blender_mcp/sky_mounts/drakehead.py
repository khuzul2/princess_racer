"""Head of dragon and wyvern after option DM1: a deep snout, a crest of overlapping plates over the eye, horns that carry
the line of the brow on, spikes behind the jaw and a mouth that opens.

Places on the head are given on its own axes in metres: f forward along the line of the mouth, u up, x to the side. The hinge
of the jaw is the origin. The mouth is modelled open and closed afterwards, so that lips and gums are clean surfaces and not
two skins that touch. A species passes its tables; what is not given stays as on the dragon.
"""
import numpy as np
from .shapes import Loft, Ellipsoid, rot, unit
from .parts import Part, tube, disc_cap, sphere_patch, lid, lash, outward
from .skin import HalfTube, Front, Hollow
from .uvpaint import smoothstep, hash01
from .motion import about
from .strokes import scatter
from . import scales
from .drake import UP, HORN_BOX, PLATE_BOX, open_base, spike, scute

# the dragon's tables -------------------------------------------------- f, u, x, half width, above, below
SKULL = [(-.110, .090, 0, .080, .074, .080), (-.030, .104, 0, .106, .088, .100), (.050, .106, 0, .113, .096, .106), (.125, .098, 0, .099, .092, .100), (.185, .078, 0, .083, .076, .090),
         (.245, .058, 0, .077, .062, .061), (.310, .049, 0, .073, .052, .061), (.370, .046, 0, .069, .048, .062), (.415, .044, 0, .058, .044, .058)]
#           bridge of the nose, narrower than the lips below it
BRIDGE = [(.120, .140, 0, .070, .050, .06), (.190, .122, 0, .056, .044, .06), (.255, .108, 0, .049, .038, .05), (.320, .100, 0, .047, .034, .05), (.375, .098, 0, .046, .033, .05), (.412, .092, 0, .038, .030, .045)]
BROW = [(.262, .112, .056, .020, .012, .014), (.212, .138, .080, .032, .016, .017), (.145, .160, .100, .042, .020, .022), (.070, .176, .112, .042, .024, .028), (-.020, .182, .110, .036, .026, .034)]
BONE = [(.250, .066, .060, .011, .012, .012), (.170, .060, .084, .016, .015, .015), (.080, .054, .106, .020, .019, .018), (-.010, .048, .116, .024, .026, .024)]
#           f, u in the closed mouth, half width, above, below
JAW = [(-.055, -.040, .088, .040, .066), (.015, -.054, .102, .050, .068), (.085, -.060, .095, .054, .058), (.155, -.052, .079, .050, .046), (.225, -.046, .066, .050, .045), (.295, -.046, .057, .046, .046),
       (.355, -.048, .051, .046, .051), (.402, -.048, .042, .044, .053)]
HORN = [(.035, .168, .090, .050, .048, .048), (-.020, .194, .110, .050, .049, .049), (-.100, .210, .136, .044, .043, .043), (-.190, .222, .165, .0345, .0345, .0345), (-.280, .240, .190, .025, .025, .025),
        (-.360, .280, .206, .0145, .0145, .0145), (-.425, .350, .212, 0, 0, 0)]
#           plates of the brow, each one reaches over the next one: f, u, x, length, half width, height
PLATES = [(.268, .116, .060, .092, .030, .020), (.218, .144, .084, .100, .031, .021), (.158, .167, .104, .104, .032, .021), (.092, .184, .117, .104, .032, .020)]
#           spikes of the +X side or the middle: f, u, x, length, thickness, direction; the second list sits on the jaw
SPIKES = [(.030, .052, .112, .100, .022, (-1, .20, .40)), (-.030, -.018, .094, .085, .021, (-1, -.16, .44))]
CROWN = [(.050, .196, 0, .075, .020, (-1, .62, 0)), (-.012, .196, 0, .090, .023, (-1, .56, 0)), (-.128, .160, 0, .100, .025, (-1, .46, 0)), (.002, .190, .050, .075, .019, (-1, .52, .20)), (-.055, .196, .150, .085, .022, (-1, .75, .30))]
SPURS = [(.010, -.078, .094, .110, .026, (-1, -.46, .36)), (.058, -.104, .082, .052, .016, (-1, -.62, .26)), (.330, -.087, .022, .030, .013, (-.55, -1, .15)), (.388, -.090, 0, .048, .019, (-.35, -1, 0))]
#           teeth of upper and lower jaw: f, x, length, half width; the fangs reach over the lips, the others show when the mouth opens
TEETH = (((.402, .030, .026, .0095), (.350, .052, .050, .0135), (.300, .057, .020, .0085), (.262, .060, .018, .0080), (.222, .064, .030, .0105), (.180, .070, .016, .0078)),
         ((.382, .026, .022, .0085), (.336, .040, .036, .0115), (.285, .046, .016, .0078), (.240, .050, .018, .0080), (.195, .056, .015, .0075)))
GUMS = ((0, .1, .2, .42), (.020, .014, .012, .016), (-.024, -.018, -.014, -.012))                     # f, then the height of the roots above and below
TONGUE = [(.050, -.012, .050, .015, .014), (.160, -.002, .052, .018, .014), (.260, .002, .043, .016, .011), (.335, .002, .029, .012, .009), (.385, .010, 0, 0, 0)]          # f, u, half width, above, below
#           ear of skin between spines: place, then from its upper edge down: offset, direction, length, half thickness, how far the edge is drawn in between two spines
EAR = ((.0, .058, .104), [((0, .026, 0), (-.93, .055, .36), .292, .009, 0), ((0, .012, 0), (-.93, .102, .36), .292, .014, 0), ((0, 0, 0), (-.93, -.01, .36), .250, .005, 0), (None, None, 0, .003, .34),
                          ((0, -.028, -.004), (-.858, -.365, .363), .205, .007, 0), (None, None, 0, .003, .30), ((0, -.060, -.010), (-.652, -.689, .314), .125, .006, 0)])
EAR_ROWS = (0, .52, 1.0)
TURN = np.arange(8) * np.pi / 4
LIP = ((0, .08, .16, .245, .33, .43), (.084, .081, .070, .058, .052, .036))              # half width of the gap between the lips
#           what the painter needs to know: crown = height above which the forehead has scales, folds across the nose (place, strength), creases (points, strength, width), colours of the mouth
LOOK = dict(crown=((-.1, .05, .15, .22, .30), (.150, .160, .168, .160, .150)), crown_end=.215, diamond=.036, folds=((.318, .55), (.288, .62), (.255, .50)),
            creases=((((.206, .100, .066), (.245, .078, .072), (.290, .066, .072), (.335, .062, .070)), .55, .0036), (((.070, .070, .118), (.120, .054, .108), (.180, .050, .094), (.235, .046, .080)), .34, .0040)),
            gums=(.74, .36, .62), throat=(.40, .15, .34))


class Head:
    def __init__(self, at, nod=15.0, opened=18.0, bite=4.5, eye=(.152, .114, .083), r_eye=.048, gaze=(.70, .70, .02), skull=SKULL, bridge=BRIDGE, power=2.5, cheek=((.010, .040, .070), (.054, .088, .070)), bone=BONE, brow=BROW,
                 nostril=((.392, .092, .038), (.026, .040, .030)), hook=((.430, .026, 0), (.040, .030, .036)), slit=(.398, .096), socket=(.054, .036, .030), jaw=JAW, horns=((HORN, 6),), plates=PLATES,
                 nose_horn=(.392, .126, .072, .028), spikes=SPIKES, crown=CROWN, spurs=SPURS, teeth=TEETH, gums=GUMS, tongue=TONGUE, fork=0.0, ear=EAR, lids=((23, .46, -.0006), (-25, -.10, .0030)), sink=.004, hold=.090, rim=None,
                 lips=(.34, .20, .24), lip=LIP, look=None):
        """nod: how far the head looks down; opened: angle of the mouth as it is modelled; bite: how much further it closes than the table
        of the jaw says; slit: place of the nostrils; fork: length of the two tips of the tongue; hold: how far around the jaw the skin of the throat follows it."""
        a = np.radians(nod)
        self.o, self.f, self.u, self.x = np.asarray(at, float), np.array([0, np.cos(a), -np.sin(a)]), np.array([0, np.sin(a), np.cos(a)]), np.array([1.0, 0, 0])
        self.open, self.bite, self.r_eye, self.slit, self.hold = opened, bite, r_eye, slit, hold
        self.eye = self.hp(*eye)
        self.gaze = unit(gaze[0] * self.x + gaze[1] * self.f + gaze[2] * self.u)
        self.skull = Loft(self.rows(skull), power=power, cap=(.05, .030))
        self.bridge = Loft(self.rows(bridge), power=2.2, cap=(.05, .026))
        self.cheek, self.nose, self.hook = self.ball(*cheek), self.ball(*nostril), self.ball(*hook)
        self.brow = Loft(self.rows(brow), side=(.80, 0, -.60), cap=(.02, .04))
        self.bone = Loft(self.rows(bone), cap=(.02, .03))
        self.upper, self.lower = (lambda a, k=k: k[0] + k[1] * a + k[2] * a * a for k in lids)
        self.socket = Ellipsoid(self.eye + self.gaze * .021 - self.u * sink, socket, rot([0, 0, 1], -46))
        jawed = lambda deg: Loft(self.rows([(*self.jawed(f, u, deg), 0, w, a, b) for f, u, w, a, b in jaw]), power=2.6, cap=(.03, .022))
        self.jaw, self.shut = jawed(opened), jawed(-bite)      # as it is modelled, and in the closed mouth
        self.tip = skull[-1][0] + .030, self.jawed(jaw[-1][0], jaw[-1][1])
        self.horn_rows, self.plates, self.nose_horn, self.spikes, self.crown, self.spurs = horns, plates, nose_horn, spikes, crown, spurs
        self.fangs, self.gums, self.tongue_, self.fork, self.ear_, self.lips, self.rim_ = teeth, gums, tongue, fork, ear, lips, rim or {}
        self.lip, self.look = lip, dict(LOOK, **(look or {}))

    # ------------------------------------------------------------ places
    def hp(self, f, u, x=0.0):
        """Place on the head."""
        f, u, x = np.broadcast_arrays(np.asarray(f, float), np.asarray(u, float), np.asarray(x, float))
        return self.o + f[..., None] * self.f + u[..., None] * self.u + x[..., None] * self.x

    def hd(self, f, u, x=0.0):
        """Direction in the axes of the head."""
        return unit(f * self.f + u * self.u + x * self.x)

    def hq(self, P):
        """The head's own coordinates (f, u, x) of places."""
        q = P - self.o
        return q @ self.f, q @ self.u, np.abs(q[..., 0])

    def rows(self, R):
        return [[*self.hp(f, u, x), w, a, b] for f, u, x, w, a, b in R]

    def ball(self, p, r):
        """Radii: across, forward, up."""
        return Ellipsoid(self.hp(*p), r, np.stack([self.x, self.f, self.u], 1))

    def jawed(self, f, u, deg=None):
        """Place in the plane of the head after opening the jaw by some degrees."""
        a = np.radians(self.open if deg is None else deg)
        return f * np.cos(a) + u * np.sin(a), -f * np.sin(a) + u * np.cos(a)

    def away(self, P):
        """Distance from the middle line of the head, from the back of the skull to the tip of the snout."""
        a, d = self.hp(.02, .05), self.hp(self.tip[0] - .04, .03) - self.hp(.02, .05)
        return np.linalg.norm(P - a - np.clip((P - a) @ d / (d @ d), 0, 1)[:, None] * d, axis=1)

    # ------------------------------------------------------------ skin
    def add(self, s):
        """Skull and jaw to the shape of the body."""
        s.add(self.skull, .045).add(self.bridge, .022).add(self.cheek, .040).add(self.nose, .018).add(self.hook, .020).add(self.bone, .020).add(self.brow, .016)
        s.cut(self.socket, .012)
        return s.add(self.jaw, .012)

    def detail(self, P):
        """Finer triangles around the eyes, along the mouth and at the nostrils."""
        f, u, x = self.hq(P)
        far = lambda f0, f1, u0, u1, k: np.linalg.norm(np.stack([x * k, np.maximum(np.maximum(f - f1, f0 - f), 0), np.maximum(np.maximum(u - u1, u0 - u), 0)], 1), axis=1)
        jaw = .034 + np.maximum(far(.05, .46, -.22, .03, .4) - .035, 0) * .7
        head = .041 + np.maximum(far(-.08, .46, -.20, .22, .6) - .06, 0) * .7
        e = .0165 + np.maximum(np.linalg.norm(P - self.eye, axis=1) - .054, 0) * .32
        n = .023 + np.maximum(np.linalg.norm(P - self.hp(self.slit[0], self.slit[1] - .006, .045), axis=1) - .040, 0) * .45
        throat = .038 + np.maximum(np.linalg.norm((P - self.hp(*self.jawed(.10, -.175))) * [.6, 1, 1], axis=1) - .08, 0) * .6
        return np.min([jaw, head, e, n, throat], 0)

    def zones(self):
        return [HalfTube('head', [self.skull, self.bridge, self.cheek, self.brow, self.nose, self.hook], ['Head'], soft=.030, width=.34, size=1.62),
                Front('nose', [self.skull, self.bridge, self.nose, self.hook], ['Head'], soft=.030, origin=self.hp(self.tip[0] - .032, 0), axis=self.f, up=self.u, size=1.62),
                HalfTube('jaw', [self.jaw], ['Jaw'], soft=.010, width=.26, size=1.35),
                Hollow('socket', self.socket, self.brow, self.eye, size=1.62)]

    def share(self, V):
        """How far a place on the skin follows the jaw: only what lies below the gap of the mouth."""
        f, u, _ = self.hq(V)
        a = np.degrees(np.arctan2(u, f))
        return smoothstep(-5, -13, a) * smoothstep(self.hold, .006, self.jaw.dist(V)) * smoothstep(-.018, .105, f) * smoothstep(.018, .058, np.hypot(f, u))

    def gives(self, V):
        """Skin of the throat that stretches when the mouth closes: none of the shade in the fold of the open mouth there."""
        f, u, _ = self.hq(V)
        k = self.share(V)
        return smoothstep(-36, -44, np.degrees(np.arctan2(u, f))) * smoothstep(.02, .10, k) * smoothstep(.92, .82, k)

    def jaw_weights(self, V, W, rig):
        """Weights of the head and its jaw."""
        f, u, _ = self.hq(V)
        k = self.share(V)
        j = rig.jidx['Jaw']
        W = W.copy()
        h = smoothstep(.0, .075, f) * smoothstep(-.245, -.152, u)       # the face is stiff, so that straps and plates lie still on it
        n = [rig.jidx[b] for b in rig.names if b.startswith('Neck_') and b in rig.jidx]
        W[:, rig.jidx['Head']] += h * W[:, n].sum(1)
        W[:, n] *= (1 - h)[:, None]
        W[:, rig.jidx['Head']] += W[:, j]
        W[:, j] = 0
        W = W * (1 - k[:, None])
        W[:, j] = k
        return W

    def close(self, V, N, W, rig, F=None):
        """Turn the jaw from the modelled open mouth to the closed one. With the triangles F the skin that gives way is shaded by its new shape."""
        k = W[:, rig.jidx['Jaw']]
        R = about([1.0, 0, 0], k * (self.open + self.bite))
        P = self.o + np.einsum('vij,vj->vi', R, V - self.o)
        N = unit(np.einsum('vij,vj->vi', R, N))
        if F is not None:
            _, same = np.unique(np.round(V, 5), axis=0, return_inverse=True)
            same = same.ravel()
            n = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
            S = np.stack([np.bincount(same[F].ravel(), np.repeat(n[:, i], 3), same.max() + 1) for i in range(3)], 1)[same]
            S[np.abs(V[:, 0]) < 1e-5, 0] = 0
            b = smoothstep(0, .12, np.minimum(k, 1 - k))[:, None] * (np.linalg.norm(S, axis=1, keepdims=True) > 1e-9)
            N = unit(N * (1 - b) + S / np.maximum(np.linalg.norm(S, axis=1, keepdims=True), 1e-12) * b)
        return P, N

    def shut_at(self, P):
        """Places on the lower jaw after the bite."""
        return self.o + (P - self.o) @ rot([1, 0, 0], self.bite).T

    def bitten(self, p):
        """A piece on the lower jaw, moved up with it into the closed mouth."""
        p.V, p.N = self.shut_at(p.V), p.N @ rot([1, 0, 0], self.bite).T
        return p

    def bones(self, r, neck, bit=(.082, .012, .124)):
        """Joints and sockets of the head; `neck` is the bone that carries it."""
        self.bit = self.hp(*bit)
        r.bone('ChamfronSocket', 'Head', self.hp(.17, .20), (0, 0, 1), socket=True)
        r.pair('ReinBit', 'Head', self.bit, (0, 0, 1), socket=True)
        r.bone('Jaw', 'Head', self.o, self.hd(1, -.10))
        at = self.ear_[0] if self.ear_ else (-.02, .06, .11)
        r.pair('Ear', 'Head', self.hp(*at), self.hd(-.90, .05, .36), z=(0, .3, .95))
        for n in ('Eye', 'EyelidUpper', 'EyelidLower'):
            r.pair(n, 'Head', self.eye, self.gaze, z=UP)

    # ------------------------------------------------------------ hard parts
    def horns(self, on_skin):
        """on_skin(p): nearest place on the body and the way out of it."""
        out = []
        for k, (rows, segs) in enumerate(self.horn_rows):
            R = self.rows(rows)
            out.append(open_base(tube('accents', R, segs, uvbox=HORN_BOX, crease=70, tag='horn%d' % k), R[0][:3]))
        out += self.brow_plates(on_skin)
        if self.nose_horn:
            f, u, l, r = self.nose_horn
            out.append(spike(self.hp(f, u, 0), self.hd(.16, 1), l, r, -self.f, .40, .55, 5, 2, PLATE_BOX, tag='nosehorn'))
        def put(rows, tag, flat, depth):
            out = []
            for f, u, x, l, r, d in rows:
                p, d = self.hp(f, u, x), self.hd(*d)
                a = unit(np.cross(d, self.u if abs(d @ self.u) < .8 else self.f))
                rim = r * (np.cos(TURN)[:, None] * a + np.sin(TURN)[:, None] * np.cross(d, a))
                far = next((k for k in np.arange(0, .045, .0015) if depth(p - d * k + rim).max() < -.0015), .045)       # its root lies in the skin all around
                out.append(spike(p - d * far, d, l + far, r, self.u, .14, flat, 4, 2, PLATE_BOX, tag=tag))
            return out
        crown = []
        for f, u, x, l, r, d in self.crown:
            p, n = on_skin(self.hp(f, u, x))                 # those on the skull stand on its skin, those on a horn where they are given
            p = p - n * .012 if x < .1 else self.hp(f, u, x)
            crown.append(spike(p, self.hd(*d), l, r, self.u, .14, .80, 4, 2, PLATE_BOX, tag='crown'))
        return out + put(self.spikes, 'cheek', .75, on_skin.depth) + crown + [self.bitten(p) for p in put(self.spurs, 'spur', .80, lambda P: self.shut.dist(self.shut_at(P)))]

    def brow_plates(self, on_skin, rows=None):
        """Plates along the brow, each one reaches over the next."""
        rows, out = self.plates if rows is None else rows, []
        ways = [np.subtract(q[:3], p[:3]) for p, q in zip(rows[:-1], rows[1:])]
        for (f, u, x, l, r, h), w in zip(rows, ways + ways[-1:]):
            c, n = on_skin(self.hp(f, u, x))
            d = self.hd(*w)
            out.append(scute(c - n * .004, unit(d - n * (d @ n)), n, l, r, h, lift=.16))
        return out

    def teeth(self, on_skin):
        """Every tooth starts inside the lip, where nobody sees its root, and the upper ones reach down in front of the closed lower lip."""
        out = []
        turn = np.arange(8) * np.pi / 4
        for rows, root, d, tag in ((self.fangs[0], self.gums[1], (-.10, -1, .04), 'tooth_up'), (self.fangs[1], self.gums[2], (.02, 1, .06), 'tooth_low')):
            for f, x, l, r in rows:
                p, d_ = self.hp(f, np.interp(f, self.gums[0], root), x), self.hd(*d)
                while tag == 'tooth_low' and l > .010 and on_skin.depth(self.shut_at(p + d_ * (l + .010))[None])[0] > -.004:
                    l -= .001                                # hidden in the closed mouth
                tip, a, b = p + d_ * (l + .010), self.f, self.x
                rim = r * (np.cos(turn)[:, None] * a + np.sin(turn)[:, None] * b)
                for _ in range(24):
                    if on_skin.depth(p + rim).max() < -.0015:
                        break
                    p = p - d_ * (.0006 if tag == 'tooth_up' else .0016) - b * (.0014 if tag == 'tooth_up' else .0006)      # the upper ones come out below the lip, not through its side
                while tag == 'tooth_up' and self.shut.dist(p + (tip - p) * np.array([[.62], [.8], [1.0]])).min() < .0030:
                    tip = tip + b * .001
                long = np.linalg.norm(tip - p)
                out.append(spike(p, tip - p, long, r * min(long / (l + .010), 1.4) ** .8, -self.f, .12, 1.0, 4, 1, (0, 0, 1, 1), 'teeth', tag))
        return [self.bitten(p) if p.tag == 'tooth_low' else p for p in out]

    def tongue(self):
        """Lies on the lower jaw; in the closed mouth it is hidden in the skull."""
        rows = self.rows([(f, u, 0, w, a, b) for f, u, w, a, b in self.tongue_])
        out = [open_base(tube('oral', rows, 6, crease=70, tag='tongue'), rows[0][:3])]
        if self.fork:                                        # two tips, on both sides
            (f, u, w, a, b), k = self.tongue_[-1], self.fork
            tips = self.rows([(f - .012, u, .30 * w, .52 * w, a, b), (f + .45 * k, u - .02 * k, .62 * w, .42 * w, .8 * a, .8 * b), (f + k, u - .10 * k, 1.30 * w, 0, 0, 0)])
            out.append(open_base(tube('oral', tips, 5, crease=70, tag='tongue'), tips[0][:3]))
        return [self.bitten(p) for p in out]

    def eyes(self):
        out, E, R, G = [], self.eye, self.r_eye, self.gaze
        V, F, s, w = sphere_patch(E, R - .003, G, UP, 62, 50, 3, 2)                               # hidden behind the iris: no white shows
        out.append(Part('eye_sclera', V, F, crease=90, tag='sclera'))
        V, F, q = disc_cap(E, R + .0012, unit(G + [-.13, .08, -.05]), UP, 82, 2, 12)
        p = Part('eye_iris', V, F, crease=90, tag='iris')
        p.uv = np.stack([.25 + q[:, 0] * .215, .5 - q[:, 1] * .387], 1)
        out.append(p)
        out.append(lid('body', E, R, G, UP, self.upper, 92, 84, 5, 2, .0074, tag='lid_up'))
        out.append(lid('body', E, R, G, UP, self.lower, -90, 84, 5, 2, .0068, tag='lid_low'))
        out.append(lash(E, R + .0074, G, UP, self.upper, 76, 5, 4, .0018, wing=9))
        return out

    def ear(self):
        """Ear of skin between spines: a closed shell of the body's own material, its texture coordinates 0..1 on a patch of its own."""
        at, cols = self.ear_
        P, H = [], []
        for off, d, l, h, _ in cols:
            r = self.hp(*np.add(at, off if off is not None else 0))
            e = self.hd(*d) if d is not None else np.zeros(3)
            P.append([r + e * l * t for t in EAR_ROWS])
            H.append([h * (1 - t) ** .8 for t in EAR_ROWS])
        P, H = np.array(P), np.array(H)
        for i, c in enumerate(cols):                         # the edge of the skin runs in a bow from spine to spine
            if c[4]:
                m = .5 * (P[i - 1] + P[i + 1])
                P[i] = m[0] + (m - m[0]) * (1 - c[4] * np.interp(EAR_ROWS, [0, .38, .72, 1.0], [0, .25, .6, 1.0]))[:, None]
        N = unit(np.cross(np.gradient(P, axis=0), np.gradient(P, axis=1)))
        N = N * np.sign(N[..., 0].mean())
        H[0], H[-1], H[:, -1] = 0, 0, 0
        V, F, uv, idx = [], [], [], {}
        n, m = len(cols), len(EAR_ROWS)

        def vid(i, j, s):
            k = (i, j, 0 if H[i, j] == 0 else s)
            if k not in idx:
                idx[k] = len(V)
                V.append(P[i, j] + N[i, j] * H[i, j] * s)
                uv.append((.04 + .92 * i / (n - 1) + (.030 if s < 0 and k[2] else 0), .04 + .92 * EAR_ROWS[j]))      # the inner side beside the outer one
            return idx[k]
        def quad(q, turned):
            for t in ((q[0], q[1], q[2]), (q[0], q[2], q[3])):
                if len(set(t)) == 3:
                    F.append(t[::-1] if turned else t)
        for s in (1, -1):
            for i in range(n - 1):
                for j in range(m - 1):
                    quad([vid(i, j, s), vid(i + 1, j, s), vid(i + 1, j + 1, s), vid(i, j + 1, s)], s < 0)
        for i in range(n - 1):                               # its root, hidden in the head
            quad([vid(i, 0, 1), vid(i + 1, 0, 1), vid(i + 1, 0, -1), vid(i, 0, -1)], True)
        return [outward(Part('body', np.array(V), np.array(F), uv=np.array(uv), crease=62, tag='ear'))]

    carried = {'tooth_low': 'Jaw', 'spur': 'Jaw', 'tongue': 'Jaw', 'sclera': 'Eye_R', 'iris': 'Eye_R', 'lash': 'EyelidUpper_R', 'lid_up': 'EyelidUpper_R', 'lid_low': 'EyelidLower_R', 'ear': 'Ear_R'}

    # ------------------------------------------------------------ painting
    def mouth(self, P):
        """Angle of a place around the hinge of the jaw: 0 = along the palate, -open = upper side of the open jaw."""
        f, u, x = self.hq(P)
        return np.degrees(np.arctan2(u, f)), f, u, x

    def chin(self, P):
        """How much a place belongs to the pale lower jaw."""
        a, f, u, x = self.mouth(P)
        front = smoothstep(-8, -12, a) * smoothstep(.015, .055, f)
        back = smoothstep(.026, .010, u + .16 * f) * smoothstep(.075, .035, f) * smoothstep(-.085, -.045, f)
        return np.maximum(front, back) * smoothstep(.052, .022, self.jaw.dist(P)) * (np.linalg.norm(P - self.hp(.17, -.06), axis=1) < .44)

    def below(self, P):
        """What lies below the head and is not snout or upper lip: there the belly plates may begin."""
        f, u, _ = self.hq(P)
        return (u < .0) & (self.share(P) < .12) & ~((f > .06) & (self.jaw.dist(P) < .03))

    def under(self, P):
        """Underside of the jaw and the first skin of the throat behind it."""
        a, f, u, _ = self.mouth(P)
        return (a < -36) & (self.jaw.dist(P) < .085) & (f > -.02)

    def bare(self, P):
        """1 on the smooth face, 0 where the scales of the neck begin."""
        f, u, _ = self.hq(P)
        return smoothstep(-.052, -.022, f + .16 * np.minimum(u, .05)) * smoothstep(.47, .43, np.linalg.norm(P - self.hp(.17, 0), axis=1))

    def nostril(self, shape):
        """Place and normal of the +X nostril on the snout."""
        o, d = self.hp(*self.slit, .12), -self.x
        for _ in range(60):
            o = o + d * float(shape(o[None])[0]) * .9
        g = np.array([float((shape((o + e * 2e-3)[None]) - shape((o - e * 2e-3)[None]))[0]) for e in np.eye(3)])
        return o, unit(g)

    # ------------------------------------------------------------ bridle
    def bridle(self, t, fit, cheek=((.080, .030), (.066, .066), (.040, .092), (.006, .100), (-.030, .112), (-.062, .136)), poll=((.078, 0), (.040, 0), (0, 0)), nape=-.080,
               nose=((.099, .020), (.150, .032), (.204, .050), (.250, .078), (.278, .110)), bridge=.292, band=((.128, 0), (.121, .022), (.112, .044), (.104, .066)), ring=.0235, kind='diadem', stone=.0036):
        """A ring at the corner of the mouth; from it a strap runs behind the eye and between horn and ear over the nape, another one along
        the upper lip and over the bridge of the nose. No strap closes the jaws. A golden diadem lies on the forehead between the crests."""
        side = lambda pts: fit.cast(np.stack([self.hp(f, u) for f, u in pts]), self.x)[0]
        above = lambda pts: fit.cast(np.stack([self.hp(f, 0, x) for f, x in pts]), self.u)[0]
        t.belt('cheek', np.vstack([side(cheek), above([(nape, x) for x, _ in poll])]), .0105, look='cheek', rows=9, middle=(False, True), bone='Head', lift=.0038)
        t.belt('nose', np.vstack([side(nose), above([(bridge, .024), (bridge + .004, 0)])]), .0115, look='cheek', rows=7, middle=(False, True), bone='Head', lift=.0038)
        t.hoop('bit', self.bit - self.x * .006, ring, .0048, off=.0075, bone='Head')
        t.belt('band', above(band), .0140, 'metal', 'brow', rows=5, middle=(True, False), bone='Head')
        t.plate('jewel', above(band[:1])[0], kind, stone, .008, up=-(self.u - self.f), lift=.0040, bone='Head', look='gem top')
        return {k: 'bridle' for k in ('cheek', 'nose', 'bit', 'band', 'jewel')}
