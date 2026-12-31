"""What dragon and wyvern share: the head with a mouth that opens, toes, the ridge of the back and the painting of the skin.

Places on the head are given on its own axes: f forward, u up, x to the side, in units of the head's size. A species passes
its tables; what is not given stays as on the dragon. The mouth is modelled open and closed afterwards, so that lips and
gums are clean surfaces and not two skins that touch.
"""
import numpy as np
from .shapes import Loft, Ellipsoid, rot, unit
from .parts import Part, tube, claw, disc_cap, sphere_patch, lid, lash, outward
from .skin import HalfTube, Front, Hollow
from .uvpaint import smoothstep
from .motion import about
from .surface import Nearest
from . import scales

UP = np.array([0, 0, 1.0])
#           texture of the hard parts: columns for horns, plates and claws; along the piece from the root (top) to the tip (bottom)
HORN_BOX, PLATE_BOX, CLAW_BOX, BAND_BOX, FIN_BOX, SPIKE_BOX, TILE_BOX = (.52, .02, .74, .98), (.76, .02, .86, .98), (.88, .02, .98, .48), (.88, .52, .98, .98), .24, (.02, .02, .22, .98), (.30, .02, .62, .50)


def open_base(p, c):
    """Without the triangles of the hidden root."""
    k = (np.linalg.norm(p.V - np.asarray(c, float), axis=1) < 1e-6)
    f = ~k[p.F].any(1)
    use, inv = np.unique(p.F[f], return_inverse=True)
    return Part(p.mat, p.V[use], inv.reshape(-1, 3), uv=p.uv[use], crease=p.crease, tag=p.tag)


def spike(root, d, length, r, back=(0, 0, 1), curve=.25, flat=1.0, segs=4, rings=2, box=PLATE_BOX, mat='accents', tag='spike'):
    """A pointed cone, bent towards `back`, that starts inside the skin. On horn plates the texture goes by height: 1 on the side of `back`, 0 on the
    other one, so that both halves have shades of their own and meet in a ridge."""
    p = open_base(claw(mat, root, d, length, r, curve, back, segs, rings, box, flat, tag), root)
    if box is PLATE_BOX:
        d = unit(d)
        n = unit(np.asarray(back, float) - (np.asarray(back, float) @ d) * d)
        q = p.V - np.asarray(root, float)
        t = np.clip(q @ d / length, 0, 1)
        h = (q @ n - curve * length * t ** 2) / np.maximum(r * (1 - t ** 1.6), 1e-4)
        p.uv = np.stack([.5 + .5 * np.clip(h, -1, 1), t], 1) * np.subtract(box[2:], box[:2]) + box[:2]
        p.ol = np.clip(t / .3, 0, 1)                      # the ink line begins above the skin, or it would lie around the root as a ring
    return p


def tile(at, h, ends=((-1, .72, -.02), (-.62, .80, .26), (0, 1.0, 1.0), (.62, .80, .26), (1, .72, -.02)), first=False, mat='mane', tag='crest'):
    """Broad plate over the back that lies over the next one like a tile: its front and its sides go into the skin, its rear edge is a wide point that stands off by h.
    at(x, q): place on the skin and the way out of it, x across from -1 to 1, q along the plate; ends: for every column its place across, where it ends and how far it is lifted there;
    first: no plate lies before it, so none shades its front edge."""
    V, uv, ways = [], [], []
    for x, q, k in ends:
        p, n = at(x, 0.0)
        V.append(p - n * (.004 if first else .004 if abs(x) == 1 else .010)); uv.append((.5 + .5 * x, .20 * first)); ways.append(n)          # deep enough to stay in the skin when the neck bends
    for x, q, k in ends:
        p, n = at(x, q)
        V.append(p + n * (h * k + (0 if abs(x) == 1 else .003))); uv.append((.5 + .5 * x, 1))
    p, n = at(0.0, .62)                                   # below the point, where the hollow side meets the skin
    V.append(p - n * .003); uv.append((.5, .30))
    F = []
    for j in range(4):
        a, b, c, d = j, j + 1, 6 + j, 5 + j
        F += [[a, b, c], [a, c, d]] if j < 2 else [[a, b, d], [b, c, d]]
    V, F = np.array(V), np.array(F)
    if np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]).sum(0) @ np.sum(ways, 0) < 0:
        F = F[:, ::-1]
        under = [[5 + j, 6 + j, 10] for j in range(4)]
    else:
        under = [[6 + j, 5 + j, 10] for j in range(4)]
    F = np.vstack([F, under])
    # the hollow side has corners of its own, so that the edge stays sharp
    uv = np.array(uv) * np.subtract(TILE_BOX[2:], TILE_BOX[:2]) + TILE_BOX[:2]
    return Part(mat, V, F, uv=uv, crease=38, tag=tag)


# ---------------------------------------------------------------- body
def toe_dir(a):
    return rot([0, 0, 1], -a) @ np.array([0, 1.0, 0])


def toe(root, a, l, k=1.0):
    """Toe that points to the angle a (inwards negative) and is l long from the middle of the foot: shape, its end and its direction. k: thickness."""
    d = toe_dir(a)
    side = np.cross(d, UP) * a / 40 * .036                                    # outer toes start further apart
    at = lambda q, z: root + side * (1 - .3 * q) + d * l * q + [0, 0, z * k - root[2]]
    return Loft([[*at(q, z), w * k, h * k] for q, z, w, h in ((.18, .054, .034, .036), (.42, .062, .035, .036), (.66, .049, .031, .031), (.92, .032, .0275, .0275))], cap=(.02, .022)), at(.92, .032), d


def limb(rows, bend, cap):
    """A leg in two pieces that meet at the row `bend`. Joined softly they give a round hollow where one piece alone is folded sharply."""
    return Loft(rows[:bend + 1], cap=(cap[0], .05)), Loft(rows[bend:], cap=(.05, cap[1]))


def arc_at(line, y):
    """Length along a line up to the place y (forward)."""
    return float(np.interp(y, line.C[:, 1], line.arc)) if line.C[-1, 1] > line.C[0, 1] else float(np.interp(-y, -line.C[:, 1], line.arc))


def ridge(line, arc):
    """The upper side of trunk or tail at a length of the line: middle, direction of the line, way out and distance to the skin."""
    i = np.interp(arc, line.arc, np.arange(len(line.arc)))
    at = lambda A: np.array([np.interp(i, np.arange(len(A)), A[:, k]) for k in range(A.shape[1])])
    u, r = unit(at(line.U)), at(line.rad)
    return at(line.C), unit(at(line.T)), *((u, r[1]) if u[2] > 0 or u[1] < -.5 else (-u, r[2]))


class Hide:
    """Finds the nearest place on the body and the way out of it."""
    def __init__(self, body):
        self.make, self.shape = body, None

    def __call__(self, p):
        self.shape = self.shape or self.make()
        p = self.shape.project(np.atleast_2d(p))
        return p[0], self.shape.normal(p)[0]

    def depth(self, P):
        """Distance to the skin, negative inside."""
        self.shape = self.shape or self.make()
        return self.shape(P)


def paint_skin(c, shape, half, head, toes, feet, legs, trunk, zone, flow, spacing, plates, ink=scales.DARK, hollow=(.60, .46, .48), sole=(.50, .38, .40), **brush):
    """Scales, broad plates, hollows, toes and face. toes, feet, legs, trunk: the shapes they consist of; zone, flow, spacing:
    colour, direction and distance of the scales; plates(c, side): draws the broad plates, side tells what belongs to the trunk."""
    P = c.P
    z = P[:, 2]
    D = lambda *k: c.coarse(lambda Q, _: np.min([s.dist(Q) for s in k], 0))
    d_leg, d_trunk, d_toe, d_hand = D(*legs), D(*trunk), D(*toes), D(*feet)
    open_ = c.occlusion(shape, lo=.72)
    fold = c.coarse(lambda Q, _: head.gives(Q))
    open_ = open_ * (1 - fold) + np.maximum(open_, .92) * fold
    c.ilm[:, 0] = c.ilm[:, 0] * (1 - fold) + np.maximum(c.ilm[:, 0], .97) * fold
    c.ilm[:, 2] = .45

    def scaled(Q):                                           # without the pale jaw, whose plates have one colour each
        return zone(Q) * [1, 0, 1, 1]
    c.mask[:] = c.coarse(lambda Q, _: scaled(Q))
    c.tone[:] = .86

    S, on = head.shields(shape, half)
    beside = Nearest(S)
    ends = lambda Q: .034 - head.jaw.dist(Q) + .20 * smoothstep(-44, -30, head.mouth(Q)[0])       # below the jaw the plates end in one line, where the skin of the throat begins

    def keep(R, M):                                          # everywhere but on the feet, around the eye and below the angular plates
        d, k = beside.query(R, 2)
        return ~head.no_scales(R) & (np.min([t.dist(R) for t in toes], 0) > .004) & ~(on[k].all(1) & (d[:, 0] < .06) & (ends(R) > .004))

    def bold(R):
        f, u, h = head.hq(R)
        near = np.linalg.norm(R - head.hp(.10, 0), axis=1)
        b = np.where(near < .22, .62, 1.0) * np.where((f > .17) & (near < .3), .55, 1)
        return np.where(head.chin(R) > .5, .95, b)
    scales.lay(c, half, lambda R: spacing(R) * (1 + .45 * (head.chin(R) > .5)), flow, keep, scaled, bold=bold, ink=ink, **brush)
    plates(c, d_trunk - d_leg < .014)
    W = zone(S)
    pale = (W[:, 1:2] > .5) | head.under(S)[:, None]         # a plate has one colour
    W = np.where(pale, [0, 1.0, 0, 0], W * [1, 0, 1, 1])
    scales.shields(c, S, on, np.linalg.norm(P - head.hp(.10, -.05), axis=1) < .46, W, ink=ink, rim=ends(P))

    # --- soft hollows, light on the ridges
    c.draw(smoothstep(.95, .25, open_) * .60, hollow)
    c.tone *= 1 + (.075 * smoothstep(.25, .75, c.ridges(shape)) - .02)[:, None]

    # --- feet: plates across the toes, dark between them
    at = np.flatnonzero((d_toe < .012) & (z < .13))
    dist = np.array([t.dist(P[at]) for t in toes])
    for n, t in enumerate(toes):
        i = at[(dist.argmin(0) == n)]
        ta, tb, _, tR, tarc, _ = t.local(P[i])
        g = np.degrees(np.arctan2(ta / tR[:, 0], tb / tR[:, 1]))
        pl, top = np.mod(tarc / .026, 1), np.abs(g) < 72
        k = np.zeros(len(P))
        k[i] = np.where(top, np.maximum(smoothstep(.12, .03, pl), smoothstep(7, 2, np.abs(np.abs(g) - 72)) * .6), 0) * .55
        c.draw(k, ink)
        c.tone[i] *= 1 + np.where(top, .09 * smoothstep(.15, .5, pl) - .05 * smoothstep(.6, 1, pl), 0)[:, None]
    foot = np.minimum(d_toe, d_hand) < .02
    c.draw(np.where(foot & (z < .12), smoothstep(.85, .30, open_), 0) * .55, sole)
    head.paint(c, shape)
    c.tone[:] = np.clip(c.tone, 0, 1)


# the dragon's tables -------------------------------------------------- f, u, x, half width, above, below
SKULL = [(-.095, .026, 0, .082, .070, .080), (-.025, .034, 0, .103, .086, .088), (.050, .032, 0, .099, .080, .083), (.120, .019, 0, .083, .064, .070),
         (.190, .001, 0, .066, .052, .056), (.260, -.012, 0, .054, .045, .046), (.320, -.018, 0, .049, .043, .042), (.360, -.028, 0, .040, .034, .034)]
# the brow is a shelf over the eye: its free edge falls in a straight line towards the snout
BROW = [(.225, .034, .021, .021, .012, .012), (.172, .054, .040, .036, .017, .015), (.112, .077, .068, .048, .021, .016), (.045, .096, .086, .041, .023, .025), (-.030, .094, .079, .029, .022, .034)]
# the cheekbone runs from below the eye to the joint of the jaw
BONE = [(.205, -.010, .058, .011, .011, .011), (.140, -.012, .076, .015, .014, .014), (.065, -.022, .091, .019, .018, .017), (-.010, -.036, .097, .022, .024, .022)]
#           f, u of the closed jaw, half width, above, below
JAW = [(-.080, -.084, .079, .036, .060), (.000, -.094, .085, .047, .064), (.090, -.098, .072, .049, .062), (.170, -.097, .0565, .047, .056), (.245, -.094, .0435, .043, .050), (.310, -.090, .0345, .038, .045), (.342, -.088, .0285, .034, .042)]
# horns leave the head low behind the brow, sweep back and rise again at their tips (option DM1)
HORN = [(.004, .078, .058, .046, .044, .044), (-.055, .108, .082, .045, .042, .042), (-.125, .124, .108, .039, .037, .037), (-.200, .140, .128, .032, .031, .031), (-.270, .172, .138, .0235, .0235, .0235),
        (-.326, .226, .138, .0135, .0135, .0135), (-.360, .292, .130, 0, 0, 0)]
PLATES = [(.236, .044, .027, .112, .020, .012), (.186, .065, .048, .124, .026, .015), (.130, .088, .076, .128, .030, .016), (.068, .110, .096, .116, .029, .015)]          # along the edge of the brow, each one reaches over the next one: f, u, x, length, half width, height
CHEEKS = [(-.052, -.026, .098, .112, .024, (-1, .22, .46)), (-.052, -.074, .094, .104, .023, (-1, -.06, .42)), (-.030, -.118, .080, .084, .020, (-1, -.34, .36))]
#           fin behind the cheek: angle and length of its rim, from the upper to the lower root; every second one is a spine
FIN = [(50, .050), (22, .262), (10, .160), (-3, .214), (-17, .126), (-33, .152), (-70, .046)]
#           teeth of upper and lower jaw: f, x, length, half width; two pairs of fangs reach over the lips, the others show when the mouth opens
TEETH = (((.334, .0310, .044, .0140), (.290, .0380, .026, .0112), (.246, .0435, .037, .0128), (.202, .0490, .024, .0106), (.162, .0550, .025, .0106), (.122, .0615, .020, .0096)),
         ((.314, .0265, .028, .0108), (.262, .0335, .018, .0088), (.214, .0405, .023, .0098), (.168, .0475, .018, .0086), (.126, .0545, .017, .0082)))
GUMS = ((0, .1, .2, .36), (-.030, -.034, -.036, -.044), (-.060, -.060, -.060, -.060))                                  # f, then the height of the roots above and below
TONGUE = [(-.010, -.060, .044, .013, .012), (.095, -.050, .045, .016, .012), (.195, -.046, .038, .015, .010), (.272, -.045, .026, .011, .008), (.322, -.036, 0, 0, 0)]      # f, u, half width, above, below
#           rows of angular plates (Head.shields): height, first and last f, step; from above: distance from the middle; on the lower jaw
SHIELDS = (((-.034, .335, -.03, .030), (-.004, .300, .16, .036)), ((.0, .340, -.08, .042),), ((-.074, .330, -.04, .033),))
LIP = ((-.05, .05, .15, .25, .37), (.082, .079, .066, .052, .036))               # half width of the gap between the lips


class Head:
    def __init__(self, at, nod=12.0, size=1.17, opened=18.0, hinge=(-.055, -.050), eye=(.108, .053, .070), r_eye=.043, gaze=(.70, .70, .03), skull=SKULL, power=2.6, cheek=((-.010, -.040, .068), (.050, .095, .060)), bone=BONE,
                 brow=BROW, nostril=((.318, .010, .031), (.019, .034, .017)), hook=((.362, -.044, 0), (.029, .018, .020)), jaw=JAW, horns=((HORN, 6),), plates=PLATES, nose_horn=(.322, .018, .098, .030),
                 cheeks=CHEEKS, chin=(.300, -.114, .060, .019), fin=((-.088, -.020, .098), (.27, .12, .95), FIN), slit=(.336, .020), socket=(.050, .036, .026), teeth=TEETH, gums=GUMS, tongue=TONGUE, fork=0.0, lip=LIP, droop=0.0, pale=-.050, bite=7.0, spurs=(), rim=dict(wide=(1.13, 1.02), dark=.55), sink=.004, lips=(.40, .24, .28),
                 lids=((23, .46, -.0006), (-25, -.10, .0030)), shields=SHIELDS, hold=.110):
        """slit: place of the nostrils; droop: how many degrees the line of the mouth falls more than the dragon's towards the snout; pale: height up to which the cheek has the colour of the lower jaw; fork: length of the two tips of the tongue; bite: degrees by which the closed jaw goes into the upper lip, so that no gap is left; spurs: small spikes on the lower jaw, like cheeks; rim: tones around the eye; sink: how far the hollow of the eye lies below the eye, so that the brow hangs over it; lips: tone of the dark line where they meet; lids: height of the two rims in degrees, their slope outwards and their bend; hold: how far around the jaw the skin of the throat follows it."""
        a = np.radians(nod)
        self.o, self.f, self.u, self.x, self.s = np.asarray(at, float), np.array([0, np.cos(a), -np.sin(a)]), np.array([0, np.sin(a), np.cos(a)]), np.array([1.0, 0, 0]), size
        self.open, self.hinge, self.r_eye, self.slit = opened, hinge, r_eye, slit
        self.eye = self.hp(*eye)
        self.gaze = unit(gaze[0] * self.x + gaze[1] * self.f + gaze[2] * self.u)
        self.skull = Loft(self.rows(skull), power=power, cap=(.05, .028))
        self.cheek = self.ball(*cheek)
        self.brow = Loft(self.rows(brow), side=(.80, 0, -.60), cap=(.02, .04))
        self.bone = Loft(self.rows(bone), cap=(.02, .03)) if bone else None
        self.upper, self.lower = (lambda a, k=k: k[0] + k[1] * a + k[2] * a * a for k in lids)
        self.socket = Ellipsoid(self.eye + self.gaze * .021 - self.u * sink, socket, rot([0, 0, 1], -46))
        self.nose, self.hook = self.ball(*nostril), self.ball(*hook)
        self.jaw = Loft(self.rows([(*self.jawed(f, u), 0, w, a, b) for f, u, w, a, b in jaw]), power=2.6, cap=(.03, .022))
        self.shut = Loft(self.rows([(*self.jawed(f, u, -bite), 0, w, a, b) for f, u, w, a, b in jaw]), power=2.6, cap=(.03, .022))       # the same in the closed mouth
        self.tip = (skull[-1][0], self.jawed(jaw[-1][0], jaw[-1][1]))
        self.horn_rows, self.plates, self.nose_horn, self.cheeks, self.chin_spike, self.fin_ = horns, plates, nose_horn, cheeks, chin, fin
        self.bite, self.gums, self.tongue_, self.fork, self.lip, self.droop, self.pale, self.bite_ = teeth, gums, tongue, fork, lip, droop, pale, bite
        self.spurs, self.rim_, self.lips, self.shields_, self.hold = spurs, rim, lips, shields, hold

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

    def away(self, P):
        """Distance from the middle line of the head, from the ears to the tip of the snout."""
        a, d = self.hp(-.02, -.02), self.hp(self.tip[0] - .03, -.05) - self.hp(-.02, -.02)
        return np.linalg.norm(P - a - np.clip((P - a) @ d / (d @ d), 0, 1)[:, None] * d, axis=1)

    # ------------------------------------------------------------ skin
    def add(self, s):
        """Skull and jaw to the shape of the body."""
        s.add(self.skull, .045).add(self.cheek, .040).add(self.nose, .024).add(self.hook, .022)
        if self.bone:
            s.add(self.bone, .022)
        s.add(self.brow, .021)
        s.cut(self.socket, .012)
        s.add(self.jaw, .012)
        return s

    def detail(self, P):
        """Finer triangles around the eyes, along the mouth and at the nostrils."""
        f, u, x = self.hq(P)
        far = lambda f0, f1, u0, u1, k: np.linalg.norm(np.stack([x * k, np.maximum(np.maximum(f - f1, f0 - f), 0), np.maximum(np.maximum(u - u1, u0 - u), 0)], 1), axis=1)
        jaw = .032 + np.maximum(far(-.01, .40, -.24, .0, .4) - .03, 0) * .7
        head = .040 + np.maximum(far(-.12, .40, -.24, .15, .6) - .05, 0) * .7
        e = .0155 + np.maximum(np.linalg.norm(P - self.eye, axis=1) - .050, 0) * .32
        n = .022 + np.maximum(np.linalg.norm(P - self.hp(self.slit[0] - .002, self.slit[1] - .018, .035), axis=1) - .038, 0) * .45
        throat = .036 + np.maximum(np.linalg.norm((P - self.hp(*self.jawed(.035, -.215))) * [.6, 1, 1], axis=1) - .075, 0) * .6
        return np.min([jaw, head, e, n, throat], 0)

    def zones(self):
        return [HalfTube('head', [self.skull, self.cheek, self.brow, self.nose, self.hook], ['Head'], soft=.030, width=.30, size=1.75),
                Front('nose', [self.skull, self.nose, self.hook], ['Head'], soft=.030, origin=self.hp(self.tip[0], 0), axis=self.f, up=self.u, size=1.75),
                HalfTube('jaw', [self.jaw], ['Jaw'], soft=.010, width=.22, size=1.45),
                Hollow('socket', self.socket, self.brow, self.eye, size=1.75)]

    def share(self, V):
        """How far a place on the skin follows the jaw: only what lies below the gap of the mouth."""
        f, u, _ = self.hq(V)
        q, w = f - self.hinge[0], u - self.hinge[1]
        a = np.degrees(np.arctan2(w, q))
        return smoothstep(-5, -13, a) * smoothstep(self.hold, .006, self.jaw.dist(V)) * smoothstep(-.070, .035, f) * smoothstep(.015, .05, np.hypot(q, w))

    def gives(self, V):
        """Skin of the throat that stretches when the mouth closes: no angular plates there, and none of the shade in the fold of the open mouth."""
        f, u, _ = self.hq(V)
        k = self.share(V)
        return smoothstep(-36, -44, np.degrees(np.arctan2(u - self.hinge[1], f - self.hinge[0]))) * smoothstep(.02, .10, k) * smoothstep(.92, .82, k)

    def jaw_weights(self, V, W, rig):
        """Weights of the head and its jaw."""
        f, u, _ = self.hq(V)
        k = self.share(V)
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

    def close(self, V, N, W, rig, F=None):
        """Turn the jaw from the modelled open mouth to the closed one. With the triangles F the skin that gives way is shaded by its new shape."""
        k = W[:, rig.jidx['Jaw']]
        c = self.hp(*self.hinge)
        R = about([1.0, 0, 0], k * (self.open + self.bite_))
        P = c + np.einsum('vij,vj->vi', R, V - c)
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
        c = self.hp(*self.hinge)
        return c + (P - c) @ rot([1, 0, 0], self.bite_).T

    def bitten(self, p):
        """A piece on the lower jaw, moved up with it into the closed mouth."""
        p.V, p.N = self.shut_at(p.V), p.N @ rot([1, 0, 0], self.bite_).T
        return p

    def bones(self, r, neck, ear=(-.085, .010, .095), bit=(.014, -.052, .118)):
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
        out += self.brow_plates(on_skin)
        if self.nose_horn:
            f, u, l, r = self.nose_horn
            out.append(spike(self.hp(f, u, 0), self.hd(.30, 1), l * s, r * s, -self.f, .42, .46, 5, 2, PLATE_BOX, tag='nosehorn'))
        for f, u, x, l, r, d in self.cheeks:
            out.append(spike(self.hp(f, u, x), self.hd(*d), l * s, r * s, self.u, .12, .75, 4, 2, PLATE_BOX, tag='cheek'))
        for f, u, x, l, r, d in self.spurs:
            out.append(self.bitten(spike(self.hp(f, u, x), self.hd(*d), l * s, r * s, self.u, .15, .8, 4, 2, PLATE_BOX, tag='spur')))
        if self.chin_spike:
            f, u, l, r = self.chin_spike
            out.append(self.bitten(spike(self.hp(f, u, 0), self.hd(-.42, -1), l * s, r * s, -self.f, .30, .9, 4, 2, PLATE_BOX, tag='chin')))
        return out

    def brow_plates(self, on_skin, rows=None):
        """Plates along the brow, each one reaches over the next."""
        rows, s, out = self.plates if rows is None else rows, self.s, []
        ways = [np.subtract(q[:3], p[:3]) for p, q in zip(rows[:-1], rows[1:])]
        for (f, u, x, l, r, h), w in zip(rows, ways + ways[-1:]):
            c, n = on_skin(self.hp(f, u, x))
            d = self.hd(*w)
            out.append(scute(c - n * .004, unit(d - n * (d @ n)), n, l * s, r * s, h * s))
        return out

    def teeth(self, on_skin):
        """Every tooth starts inside the lip, where nobody sees its root, and the upper ones reach down in front of the closed lower lip."""
        out, s = [], self.s
        turn = np.arange(8) * np.pi / 4
        for rows, root, d, tag in ((self.bite[0], self.gums[1], (-.10, -1, .04), 'tooth_up'), (self.bite[1], self.gums[2], (.02, 1, .06), 'tooth_low')):
            for f, x, l, r in rows:
                p, d_ = self.hp(f, np.interp(f, self.gums[0], root), x), self.hd(*d)
                while tag == 'tooth_low' and l > .010 and on_skin.depth(self.shut_at(p + d_ * (l + .010) * s)[None])[0] > -.004:
                    l -= .001                                # hidden in the closed mouth
                tip, a, b = p + d_ * (l + .010) * s, self.f, self.x
                rim = r * s * (np.cos(turn)[:, None] * a + np.sin(turn)[:, None] * b)
                for _ in range(24):
                    if on_skin.depth(p + rim).max() < -.0015:
                        break
                    p = p - d_ * (.0006 if tag == 'tooth_up' else .0016) - b * (.0014 if tag == 'tooth_up' else .0006)      # the upper ones come out below the lip, not through its side
                while tag == 'tooth_up' and self.shut.dist(p + (tip - p) * np.array([[.62], [.8], [1.0]])).min() < .0030:
                    tip = tip + b * .001
                long = np.linalg.norm(tip - p)
                out.append(spike(p, tip - p, long, r * s * min(long / ((l + .010) * s), 1.4) ** .8, -self.f, .12, 1.0, 4, 1, (0, 0, 1, 1), 'teeth', tag))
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
        out.append(lid('body', E, R, G, UP, self.upper, 92, 84, 6, 2, .0074, tag='lid_up'))
        out.append(lid('body', E, R, G, UP, self.lower, -90, 84, 6, 2, .0044, tag='lid_low'))
        out.append(lash(E, R + .0074, G, UP, self.upper, 76, 6, 4, .0018, wing=9))
        return out

    carried = {'frill': 'Ear_R', 'tooth_low': 'Jaw', 'chin': 'Jaw', 'spur': 'Jaw', 'tongue': 'Jaw', 'sclera': 'Eye_R', 'iris': 'Eye_R', 'lash': 'EyelidUpper_R', 'lid_up': 'EyelidUpper_R', 'lid_low': 'EyelidLower_R'}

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

    def frill(self, at, n, rim, deep=.075, thick=.012):
        """Horny frill behind the cheek: flat points that grow out of one root. rim: angle and length, notches and tips in turn."""
        o, n = self.hp(*at), self.hd(*n)
        back, up = unit(self.hd(-1, 0, .52) - n * (self.hd(-1, 0, .52) @ n)), unit(self.u - n * (self.u @ n))
        side = lambda a, l, h=0.0: o + self.s * (l * unit(np.cos(np.radians(a)) * back + np.sin(np.radians(a)) * up) + h * n)
        far, box, V, uv = max(l for _, l in rim), PLATE_BOX, [], []
        put = lambda i, l: [box[0] + (box[2] - box[0]) * (1 - abs((i % 8) / 4 - 1)), box[1] + (box[3] - box[1]) * min(l / far, 1) ** .8]
        k = len(rim)
        for i, (a, l) in enumerate(rim):
            V.append(side(a, l)); uv.append(put(i, l))
        for sg in (1, -1):                                   # the ridge of every point on both sides, then the root
            for i, (a, l) in enumerate(rim):
                V.append(side(a, deep if i % 2 else deep * .72, sg * thick * (1.0 if i % 2 else .45))); uv.append(put(i, deep))
            V.append(side(8, 0.0, sg * thick)); uv.append(put(1, 0))
        F = []
        for m in (0, 1):
            r = k + m * (k + 1)
            T = [t for i in range(k - 1) for t in ([i, i + 1, r + i + 1], [i, r + i + 1, r + i], [r + i, r + i + 1, r + k])] + [[0, r, r + k], [k - 1, r + k, r + k - 1]]
            F += T if m == 0 else [t[::-1] for t in T]
        F += [[0, k + k, 3 * k + 1], [k - 1, 3 * k + 1, k + k]]
        V, F = np.array(V), np.array(F)
        a, b, c = V[F[2]]
        if np.cross(b - a, c - a) @ n < 0:
            F = F[:, ::-1]
        return Part('accents', V, F, uv=np.array(uv), crease=60, tag='frill')

    # ------------------------------------------------------------ painting
    def mouth(self, P):
        """Angle of a place below the hinge of the jaw: 0 = palate, -open = upper side of the open jaw."""
        f, u, x = self.hq(P)
        return np.degrees(np.arctan2(u - self.hinge[1], f - self.hinge[0])) + self.droop * smoothstep(.0, .35, f), f, u, x

    def chin(self, P):
        """How much a place belongs to the pale lower jaw."""
        a, f, u, x = self.mouth(P)
        front = smoothstep(-9, -12, a) * smoothstep(-.045, -.020, f)
        back = smoothstep(self.pale, self.pale - .016, u + .10 * (f + .03)) * smoothstep(-.012, -.045, f) * smoothstep(-.17, -.12, f)
        return np.maximum(front, back) * smoothstep(.050, .022, self.jaw.dist(P)) * (np.linalg.norm(P - self.hp(.12, -.08), axis=1) < .42)

    def below(self, P):
        """What lies below the head and is not snout or upper lip: there the belly plates may begin."""
        a, f, u, _ = self.mouth(P)
        return (u < -.03) & ~((f > .04) & (a > -14) & (self.away(P) < .20))

    def nostril(self, shape):
        """Place and normal of the +X nostril on the snout."""
        o, d = self.hp(*self.slit, .10), -self.x
        for _ in range(60):
            o = o + d * float(shape(o[None])[0]) * .9
        g = np.array([float((shape((o + e * 2e-3)[None]) - shape((o - e * 2e-3)[None]))[0]) for e in np.eye(3)])
        return o, unit(g)

    def shields(self, shape, half, step=.036):
        """Places of the angular plates on snout, cheeks and jaws: rows along the lips and on the ridge of the snout, the others evenly between
        them. side: height, first and last place and step of rows seen from the side; top: the same with the distance from the middle line,
        seen from above; low: rows on the lower jaw, heights of the closed mouth. Returns the places and which of them are plates."""
        side, top, low = self.shields_
        out = []

        def cast(o, d):
            for _ in range(70):
                g = float(shape(o[None])[0])
                if g > .5:
                    return
                o = o + d * g * .9
            if abs(g) < .004:
                out.append(o)
        for u, f0, f1, st in side:
            for f in np.arange(f0, f1, -st):
                cast(self.hp(f, u, .25), -self.x)
        for x, f0, f1, st in top:
            for f in np.arange(f0, f1, -st):
                cast(self.hp(f, .30, x), -self.u)
        for u, f0, f1, st in low:
            for f in np.arange(f0, f1, -st):
                cast(self.hp(*self.jawed(f, u), .25), -self.x)
        S = scales.spread(half, step * self.s, np.array(out), lambda P: (np.linalg.norm(P - self.hp(.10, -.05), axis=1) < .50) & (self.hq(P)[0] > -.30) & (P[:, 0] > -1e-6))
        on = self.plated(S) > .5
        near = Nearest(S).query(S, 7)[1][:, 1:]
        for _ in range(3):                                   # no single plate among scales and no gap between plates
            n = on[near].mean(1)
            on = np.where(n < .34, False, np.where(n > .66, True, on))
        return S, on | self.under(S)

    def under(self, P):
        """Underside of the jaw and the first skin of the throat behind it."""
        return (self.mouth(P)[0] < -36) & (self.jaw.dist(P) < .085) & (self.hq(P)[0] > -.045)

    def plated(self, P):
        """How much of a place is covered by the angular plates of the face; behind them the scales of the neck begin."""
        a, f, u, h = self.mouth(P)
        w = smoothstep(-.125, -.060, f - .30 * np.maximum(u - .06, 0)) * smoothstep(.150, .118, self.away(P))
        return np.maximum(w, np.maximum(smoothstep(.05, .02, self.jaw.dist(P)) * smoothstep(-.10, -.05, f), smoothstep(.3, .6, self.chin(P))))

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
        lip = np.interp(f, *self.lip)
        gap = near & (f > -.035) & (f < .345)
        t = np.radians(self.open)
        up_, low_ = -(N @ self.u), N @ self.hd(np.sin(t), np.cos(t))
        k = np.where(gap & (a > -8) & (a < 14) & (h < lip), smoothstep(.40, .68, up_), 0) + np.where(gap & (a > -38) & (a <= -8) & (h < lip), np.where(a > -26, smoothstep(.40, .68, low_), smoothstep(.80, .94, low_)), 0)
        k = (np.clip(k, 0, 1) * smoothstep(self.tip[0] + .012, self.tip[0] - .010, f))[:, None]
        back = smoothstep(.26, .02, f)[:, None]
        c.mask[:] *= 1 - k
        c.tone[:] = c.tone * (1 - k) + (np.array([.92, .62, .66]) * (1 - back) + np.array([.52, .26, .32]) * back) * k
        # lips: a pale edge and a dark line where the halves meet
        e = np.minimum(np.abs(up_ - .40) * (a > -8), np.abs(low_ - .40) * (a <= -8) + (a > -8)) + np.where(gap & (h < lip + .02) & (a > -24) & (a < 10), 0, 9)
        c.draw(smoothstep(.30, .08, e) * .62 * smoothstep(self.tip[0] + .004, self.tip[0] - .016, f) * smoothstep(7, 2, a), self.lips)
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
            w = u - self.slit[1] + .030
            c.draw(np.where(near & (w > -.028) & (w < .055), smoothstep(.0030, .0010, np.abs(f - self.slit[0] - f0 - .22 * (w - .01)) * self.s) * smoothstep(-.028, -.008, w) * smoothstep(.055, .035, w), 0) * s0, scales.DARK)
        scales.face(c, self.eye, self.r_eye, self.gaze, self.u, near & (h > .02) & (f > .02) & (f < .19) & (u > -.03), **self.rim_)

    # ------------------------------------------------------------ bridle
    def bridle(self, t, fit, cheek=((.004, .064), (.001, .042), (-.002, .016), (-.001, -.010), (.005, -.032), (.012, -.046)), band=((.124, 0), (.110, .017), (.092, .031), (.076, .043)), ring=.0175, stone=.0050, kind='diadem', tip=1):
        """A cheek strap from the root of the horn, well behind the eye, down to the ring at the corner of the mouth, and a golden
        diadem from horn to horn. tip: -1 turns the jewel, so that its point lies on the skull and not between the eyes."""
        out = fit.cast(np.stack([self.hp(f, u) for f, u in cheek]), self.x)[0]
        t.belt('cheek', out, .0100, look='cheek', rows=7, bone='Head', lift=.0038)
        t.hoop('bit', self.bit - self.x * .008, ring, .0042, off=.0075, bone='Head')
        top = fit.cast(np.stack([self.hp(f, 0, x) for f, x in band]), self.u)[0]
        t.belt('band', top, .0150, 'metal', 'brow', rows=5, middle=(True, False), bone='Head')
        t.plate('jewel', top[0], kind, stone, .007, up=(self.u - self.f) * tip, lift=.0040, bone='Head', look='gem')
        return {k: 'bridle' for k in ('cheek', 'bit', 'band', 'jewel')}
