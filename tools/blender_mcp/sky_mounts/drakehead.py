"""Head of dragon and wyvern after option DM1: a deep snout, a crest of overlapping plates over the eye, horns that carry
the line of the brow on, spikes behind the jaw and a mouth that opens.

Places on the head are given on its own axes in metres: f forward along the line of the mouth, u up, x to the side. The hinge
of the jaw is the origin. The mouth is modelled open and closed afterwards, so that lips and gums are clean surfaces and not
two skins that touch. A species passes its tables; what is not given stays as on the dragon.
"""
import numpy as np
from .shapes import Shape, Loft, Ellipsoid, rot, unit
from .parts import Part, tube, disc_cap, lid, outward
from .skin import HalfTube, Front, Hollow, Cavity
from .uvpaint import smoothstep
from .motion import about
from . import drakelines
from .drake import UP, HORN_BOX, PLATE_BOX, BAND_BOX, JAW_BOX, open_base, spike

SHEET = 132, 4, 1168.0                                    # from where the drawings DM1 look at the head (yaw, pitch), and their pixels per metre

# the dragon's tables, measured in the approved drawing -------------- f, u, x, half width, above, below
SKULL = [(-.110, .090, 0, .080, .074, .080), (-.030, .104, 0, .106, .094, .100), (.050, .108, 0, .112, .102, .104), (.105, .106, 0, .104, .104, .079), (.145, .102, 0, .094, .098, .077), (.190, .086, 0, .084, .084, .083),
         (.245, .068, 0, .076, .064, .047), (.290, .060, 0, .0735, .052, .035), (.335, .054, 0, .071, .048, .046), (.380, .050, 0, .067, .046, .042), (.420, .050, 0, .056, .042, .040)]
#           bridge of the nose, narrower than the lips below it
BRIDGE = [(.120, .150, 0, .068, .052, .06), (.190, .130, 0, .057, .046, .06), (.255, .114, 0, .050, .044, .05), (.320, .105, 0, .047, .040, .05), (.375, .100, 0, .046, .035, .05), (.412, .096, 0, .040, .032, .045)]
#           edge of the upper lip, which hangs a little over the lower one
EDGE = [(.070, .048, .082, .010, .011, .011), (.135, .048, .080, .012, .013, .013), (.180, .029, .079, .014, .015, .015), (.207, .026, .0765, .014, .015, .014), (.250, .041, .0705, .013, .014, .013), (.293, .045, .0670, .013, .014, .013),
        (.350, .028, .0620, .013, .014, .014), (.395, .031, .0530, .012, .013, .013), (.428, .029, .0370, .012, .013, .013)]
BROW = [(.246, .138, .042, .014, .009, .012), (.206, .144, .056, .020, .012, .014), (.160, .152, .071, .023, .013, .016), (.110, .157, .083, .024, .014, .018), (.055, .156, .092, .024, .014, .021), (-.010, .166, .096, .028, .020, .028)]
BONE = [(.262, .074, .058, .010, .011, .011), (.205, .074, .077, .015, .014, .014), (.150, .066, .092, .018, .016, .016), (.080, .069, .102, .021, .020, .020), (-.005, .060, .109, .025, .025, .026)]
#           flesh of the cheek, so that no groove is left between the cheekbone and the lip
PAD = [(.10, .054, .084, .016, .018, .018), (.15, .050, .079, .0165, .018, .018), (.20, .048, .074, .015, .017, .017), (.25, .052, .066, .013, .015, .015)]
#           f, u in the closed mouth, half width, above, below
JAW = [(-.055, -.040, .090, .040, .066), (.010, -.040, .108, .054, .052), (.070, -.030, .103, .058, .058), (.120, -.028, .089, .064, .055), (.160, -.030, .081, .064, .045), (.200, -.032, .075, .058, .036),
       (.250, -.024, .067, .063, .041), (.295, -.023, .060, .062, .044), (.345, -.031, .053, .055, .043), (.385, -.032, .046, .055, .042), (.417, -.028, .037, .050, .030)]
#           the line where the closed lips meet, seen from the hinge of the jaw: distance, degrees above the axis
SEAM = ((0, .067, .118, .148, .187, .207, .256, .295, .357, .407, .441, .52), (17, 17, 16, 12, 3, 3, 5.5, 5.5, 1.5, 2, 1.5, 1))
HORN = [(.064, .112, .064, .030, .030, .030), (.020, .150, .086, .050, .050, .050), (-.040, .172, .106, .053, .054, .053), (-.110, .196, .129, .050, .052, .050), (-.178, .212, .152, .0455, .047, .045), (-.250, .2222, .173, .040, .041, .039), (-.318, .2325, .190, .031, .032, .030),
        (-.385, .2510, .201, .0205, .021, .020), (-.435, .2780, .208, .011, .011, .011), (-.478, .312, .212, 0, 0, 0)]
#           crest of the brow: its upper edge, the ridge in its middle and its lower edge that hangs over the eye, each as f, u, x from the nose backwards;
#           plates that lie over each other: front end, end of ridge and lower edge, point (and how much of the rise it gets)
CREST = dict(up=((.258, .150, .054), (.236, .163, .061), (.190, .177, .069), (.150, .184, .080), (.100, .185, .093), (.050, .184, .104), (0, .182, .112), (-.03, .180, .116)),
             ridge=((.262, .139, .058), (.240, .148, .074), (.190, .161, .088), (.140, .168, .102), (.090, .167, .113), (.030, .167, .122), (0, .169, .126)),
             low=((.256, .130, .058), (.226, .123, .071), (.200, .125, .080), (.175, .134, .090), (.140, .142, .100), (.100, .141, .109), (.050, .144, .118), (.010, .158, .121)),
             plates=((.262, .192, .160), (.204, .134, .098), (.148, .078, .038), (.092, .026, .002, .35)), rise=(.036, .010))
#           spikes of the +X side or the middle: f, u, x, length, half width, direction, how flat; the second list sits on the jaw
SPIKES = [(.052, .082, .108, .108, .019, (-1, -.30, .30), .62)]
CROWN = [(.086, .192, 0, .088, .036, (-1, .80, 0), .40), (.004, .200, 0, .092, .034, (-1, .60, 0), .42), (-.076, .188, 0, .100, .034, (-1, .64, 0), .42)]
SPURS = [(.004, -.008, .102, .066, .017, (-1, -.28, .52), .75), (.030, -.058, .098, .100, .027, (-1, -.60, .45), .72), (.072, -.078, .084, .054, .017, (-.72, -.72, .32), .75), (.126, -.070, .070, .040, .014, (-.62, -.76, .24), .8),
         (.362, -.060, 0, .034, .0150, (-.16, -1, 0), .9), (.410, -.048, 0, .056, .028, (.42, -.90, 0), .8)]
#           the hollow of the mouth, cut out of the skull (f, u, half width, how high the palate arches, how far down) and out of the jaw (in the closed mouth; how far up, how deep)
ROOF = [(.085, .040, .048, .008, .030), (.130, .044, .057, .020, .050), (.180, .030, .057, .036, .050), (.207, .027, .0545, .044, .050), (.250, .037, .0490, .040, .050), (.293, .040, .0455, .036, .050), (.350, .027, .0410, .042, .050),
        (.395, .029, .0320, .034, .050), (.416, .030, .0200, .022, .040)]
FLOOR = [(.075, .026, .058, .020, .010), (.120, .034, .062, .030, .024), (.160, .033, .057, .030, .032), (.200, .027, .052, .030, .030), (.250, .037, .045, .030, .036), (.295, .037, .039, .030, .036), (.345, .025, .033, .030, .028),
         (.385, .024, .0250, .030, .024), (.403, .023, .0150, .020, .015)]
#           teeth of upper and lower jaw: f, x, length, half width; one fang and a few points show in the closed mouth, the others when it opens
TEETH = (((.418, .028, .021, .0082), (.392, .041, .011, .0062), (.358, .0510, .048, .0125), (.320, .0560, .017, .0082), (.288, .0590, .015, .0076), (.254, .0625, .016, .0078), (.220, .0660, .030, .0100)),
         ((.404, .019, .020, .0078), (.372, .032, .040, .0108), (.332, .038, .018, .0078), (.294, .042, .022, .0084), (.254, .047, .018, .0076), (.214, .053, .015, .0070)))
GUMS = ((.0, .1, .144, .187, .207, .254, .293, .357, .407, .441), (.024, .040, .041, .018, .019, .037, .040, .021, .027, .024), (.004, .024, .027, .005, .006, .023, .026, .007, .011, .008))      # f, then the height of the roots above and below
TONGUE = [(.085, .006, .036, .016, .014), (.130, .026, .043, .019, .014), (.180, .030, .042, .018, .013), (.235, .024, .037, .016, .011), (.290, .020, .030, .014, .010), (.340, .018, .021, .012, .008), (.378, .024, 0, 0, 0)]          # f, u, half width, above, below
#           ear of skin between spines: place, then from its upper edge down: offset, direction, length, half thickness, how far the edge is drawn in between two spines
EAR = ((-.012, .070, .104), [((0, .040, 0), (-.93, .055, .36), .300, .006, 0), ((0, .020, .004), (-.93, .102, .36), .306, .019, 0), ((0, .002, 0), (-.93, .02, .36), .268, .005, 0), (None, None, 0, .003, .34),
                          ((0, -.024, -.004), (-.858, -.365, .363), .215, .007, 0), (None, None, 0, .003, .30), ((0, -.058, -.010), (-.652, -.689, .314), .135, .006, 0)])
EAR_ROWS = (0, .52, 1.0)
FURROW = ((1, 0), (.55, .92), (0, .42), (-.55, .92), (-1, 0), (0, -1))             # outline of the tongue, with a furrow along its middle
TURN = np.arange(8) * np.pi / 4
LIP = ((0, .08, .16, .245, .33, .43), (.088, .088, .078, .063, .056, .038))              # half width of the gap between the lips
#           what the painter needs to know: colours of the mouth, lines of the drawing, plates on the forehead (rows beside the middle and how far they are shifted,
#           both in parts of a plate and metres; from where to where along the head; size along the head); corner: from where forward the skin between the jaws has the colour of the mouth
#           opening of the eye, measured in the drawing: angles along it (the rear corner is +) and heights of the upper and the lower lid; where the lids have a corner
LIDS = (((-39.8, -10.7), (-32.6, -6.8), (-19.7, 3.9), (-7.7, 13.6), (7.7, 21.7), (23.8, 24.0), (35.0, 23.5), (39.8, 21.7)), ((-39.8, -10.7), (-28.0, -17.7), (-9.7, -23.0), (7.7, -19.7), (23.8, -7.8), (35.0, 7.8), (39.8, 21.7)))
LID_AT = (-44, -39.8, -20, 3, 24, 39.8, 50), (-44, -39.8, -27, -12, 4, 19, 31, 39.8, 50)
LOOK = dict(muzzle=(.95, .85, .66), gums=(.75, .51, .53), palate=(.59, .38, .42), floor=(.61, .39, .42), throat=(.36, .21, .25), web=(.81, .58, .61), lines=drakelines.DRAGON, corner=(.055, .072),
            crown={'rows': ((0, 0), (.56, .019), (1.12, 0), (1.68, .019)), 'from': .31, 'to': -.12, 'size': ((-.12, .10, .20, .31), (.052, .052, .042, .025))})


class Head:
    def __init__(self, at, nod=15.0, opened=18.0, bite=1.0, eye=(.129, .115, .0645), r_eye=.057, gaze=(.70, .70, .02), skull=SKULL, bridge=BRIDGE, edge=EDGE, power=2.5, cheek=((.010, .050, .070), (.054, .086, .064)), bone=BONE, pad=PAD, brow=BROW,
                 nostril=((.396, .088, .046), (.029, .042, .033)), hook=((.422, .034, 0), (.043, .030, .028)), snout=((.418, .072, 0), (.046, .034, .048)), slit=(.406, .088), socket=(.045, .024, .029), sunk=.014, jaw=JAW, seam=SEAM, horns=((HORN, 6),),
                 crest=CREST, nose_horn=(.408, .096, .096, .038), spikes=SPIKES, crown=CROWN, spurs=SPURS, teeth=TEETH, gums=GUMS, tongue=TONGUE, roof=ROOF, floor=FLOOR, fork=(), ear=EAR, lids=LIDS, hold=.090,
                 lips=(.34, .20, .24), lip=LIP, rim=((.125, .398), (.110, .382)), look=None, sheet=((628, 452), (.152, .114, .083)), plain=False):
        """nod: how far the head looks down; opened: angle of the mouth as it is modelled; bite: how much further it closes than the table of the jaw
        says; seam: line of the closed lips; edge: the upper lip; slit: place of the nostrils; eye, sunk: place of the eye and how much deeper it lies; lids: its opening; roof, floor: the hollow of the mouth in the skull and in the jaw; rim: from where to where along the head its edges are followed; fork: length of the two tips of the tongue; hold: how far around the jaw the skin of the throat
        follows it; sheet: a pixel of the drawing and the place of the head that it shows."""
        a = np.radians(nod)
        self.o, self.f, self.u, self.x = np.asarray(at, float), np.array([0, np.cos(a), -np.sin(a)]), np.array([0, np.sin(a), np.cos(a)]), np.array([1.0, 0, 0])
        self.open, self.bite, self.r_eye, self.slit, self.hold, self.sheet = opened, bite, r_eye, slit, hold, sheet
        self.seam_ = np.asarray(seam, float)
        self.gaze = unit(gaze[0] * self.x + gaze[1] * self.f + gaze[2] * self.u)
        self.eye = self.hp(*eye) - self.gaze * sunk
        self.skull = Loft(self.rows(skull), power=power, cap=(.05, .026))
        self.bridge = Loft(self.rows(bridge), power=2.2, cap=(.05, .026))
        self.cheek, self.nose, self.hook, self.snout = self.ball(*cheek), self.ball(*nostril), self.ball(*hook), self.ball(*snout)
        self.brow = Loft(self.rows(brow), side=(.35, 0, -.94), cap=(.02, .04))
        self.edge = Loft(self.rows(edge), cap=(.02, .012))
        self.bone, self.pad = Loft(self.rows(bone), cap=(.02, .03)), Loft(self.rows(pad), cap=(.02, .02))
        self.upper, self.lower = [lambda a, T=np.array(T).T: np.interp(a, *T) for T in lids]
        # the skin swells to a low mound around the eyeball, and a slanting almond is cut out of it; the lids close it again
        self.orbit = Ellipsoid(self.eye, np.full(3, r_eye + .0022))
        (a0, e0), (a1, e1) = lids[0][0], lids[0][-1]
        across = unit(np.cross(self.gaze, UP))
        out = unit(self.gaze - .062 * across + .035 * np.cross(across, self.gaze))
        across = unit(np.cross(out, UP))
        turn = np.column_stack([across, out, np.cross(across, out)]) @ rot([0, 1, 0], -np.degrees(np.arctan2(e1 - e0, a1 - a0)))
        self.socket = Ellipsoid(self.eye + out * r_eye * .72, socket, turn)
        jawed = lambda deg: Loft(self.rows([(*self.jawed(f, u, deg), 0, w, a, b) for f, u, w, a, b in jaw]), power=2.6, cap=(.03, .018))
        self.jaw, self.shut = jawed(opened), jawed(-bite)      # as it is modelled, and in the closed mouth
        self.roof = Loft([[*self.hp(f, u), w, a, b] for f, u, w, a, b in roof], power=2.3, cap=(.020, .012))
        hollow = lambda deg: Loft([[*self.hp(*self.jawed(f, u, deg)), w, a, b] for f, u, w, a, b in floor], power=2.3, cap=(.020, .010))
        self.floor, self.shut_floor, self.shut_jaw = hollow(opened), hollow(0), jawed(0).dist       # as it is modelled, and as the table of the jaw says
        self.tip = skull[-1][0] + .030, self.jawed(jaw[-1][0], jaw[-1][1])
        self.horn_rows, self.crest, self.nose_horn, self.spikes, self.crown, self.spurs = horns, crest, nose_horn, spikes, crown, spurs
        self.fangs, self.gums, self.tongue_, self.fork, self.ear_, self.lips = teeth, gums, tongue, fork, ear, lips
        self.lip, self.rim, self.look, self.full = lip, rim, dict(LOOK, **(look or {})), None
        self.lines, self.cones, self.plain = None, [], plain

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

    def seam(self, r):
        """Line of the closed lips: degrees above the axis at a distance from the hinge of the jaw."""
        return np.interp(r, *self.seam_)

    def angle(self, f, u):
        """Angle around the hinge of the jaw, counted from the line of the closed lips: 0 = along the palate, -open = upper side of the open jaw."""
        return np.degrees(np.arctan2(u, f)) - self.seam(np.hypot(f, u))

    def drawn(self, P):
        """Pixels of the approved drawing in which places of the +X side appear."""
        (X, Y), at = self.sheet
        a, b = np.radians(SHEET[0]), np.radians(SHEET[1])
        q = np.abs(P) * [1, 0, 0] + P * [0, 1, 1] - self.hp(*at)
        right, up = np.array([np.cos(a), np.sin(a), 0]), np.array([-np.sin(a) * np.sin(b), -np.cos(a) * -np.sin(b), np.cos(b)])
        return X + SHEET[2] * (q @ right), Y - SHEET[2] * (q @ up)

    def away(self, P):
        """Distance from the middle line of the head, from the back of the skull to the tip of the snout."""
        a, d = self.hp(.02, .05), self.hp(self.tip[0] - .04, .03) - self.hp(.02, .05)
        return np.linalg.norm(P - a - np.clip((P - a) @ d / (d @ d), 0, 1)[:, None] * d, axis=1)

    # ------------------------------------------------------------ skin
    def add(self, s):
        """Skull and jaw to the shape of the body."""
        s.add(self.skull, .045).add(self.bridge, .022).add(self.cheek, .040).add(self.snout, .020).add(self.nose, .016).add(self.hook, .018).add(self.bone, .018).add(self.pad, .018).add(self.orbit, .022).add(self.brow, .014).add(self.edge, .017)
        s.cut(self.socket, .006)
        return s.add(self.jaw, .012).cut(self.roof, .008).cut(self.floor, .008)

    def flesh(self, P):
        """Distance to the skin of the upper head as if there was no hollow in it, negative inside: what lies deeper is hidden in the closed mouth."""
        if self.full is None:
            self.full = Shape(.05).add(self.skull, .045).add(self.bridge, .022).add(self.cheek, .040).add(self.snout, .020).add(self.nose, .016).add(self.hook, .018).add(self.bone, .018).add(self.pad, .018).add(self.orbit, .022).add(self.brow, .014).add(self.edge, .017)
        return self.full(P)

    def rims(self):
        """The edges of both lips, where the hollow of the mouth begins: from the corner of the mouth around the front to the middle. The triangles of
        the skin follow these lines, so that the thin walls keep their height."""
        out, r, u = [], np.arange(.006, .100, .001), np.arange(-.04, .09, .001)
        R, U = [a.ravel() for a in np.meshgrid(r, u, indexing='ij')]
        for (f0, f1), way, body, hollow in ((self.rim[0], -1, self.flesh, self.roof), (self.rim[1], 1, self.shut_jaw, self.shut_floor)):
            line = []
            for f, a in [(f, 90) for f in np.linspace(f0, f1, 15)] + [(f1, a) for a in (66, 44, 22, 0)]:
                F_, X = f + R * np.cos(np.radians(a)), R * np.sin(np.radians(a))
                P = self.hp(F_, U, X)
                away = hollow.dist(P)
                k = np.flatnonzero((np.maximum(body(P), -away) < -.0015) & (away < .022))          # the wall beside the hollow, not the head above it
                best = k[np.argmax(way * U[k] - .15 * np.abs(away[k] - .009))]
                line.append((F_[best], U[best], X[best]))
            line = np.array(line)
            for _ in range(2):
                line[1:-1] = .5 * line[1:-1] + .25 * (line[:-2] + line[2:])
            line[-1, 2] = 0
            out.append(self.hp(*line.T) if way < 0 else self.hp(*self.jawed(line[:, 0], line[:, 1]), line[:, 2]))
        return out

    def rim_lines(self):
        """The same lines as places f, u, x on the head, the lower one in the closed mouth of the jaw's table."""
        if self.lines is None:
            a, b = self.rims()
            q = np.stack(self.hq(b), 1)
            back = [self.jawed(f, u, -self.open) for f, u, _ in q]
            self.lines = np.stack(self.hq(a), 1), np.column_stack([back, q[:, 2]])
        return self.lines

    def held(self, step=.027):
        """Rows of points on these edges that hold the thin walls from the first triangles on."""
        out = []
        for line in self.rims():
            run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
            at = np.linspace(0, run[-1], int(round(run[-1] / step)) + 1)
            out.append([tuple(p) for p in np.stack([np.interp(at, run, line[:, k]) for k in range(3)], 1).tolist()])
        return out

    def detail(self, P):
        """Finer triangles around the eyes, along the mouth and at the nostrils."""
        f, u, x = self.hq(P)
        far = lambda f0, f1, u0, u1, k: np.linalg.norm(np.stack([x * k, np.maximum(np.maximum(f - f1, f0 - f), 0), np.maximum(np.maximum(u - u1, u0 - u), 0)], 1), axis=1)
        jaw = .033 + np.maximum(far(.05, .46, -.22, .050, .4) - .035, 0) * .7
        head = .041 + np.maximum(far(-.08, .46, -.20, .22, .6) - .06, 0) * .7
        e = .0165 + np.maximum(np.linalg.norm(P - self.eye - self.gaze * .036, axis=1) - .050, 0) * .32
        n = .023 + np.maximum(np.linalg.norm(P - self.hp(self.slit[0], self.slit[1] - .006, .045), axis=1) - .040, 0) * .45
        throat = .038 + np.maximum(np.linalg.norm((P - self.hp(*self.jawed(.10, -.175))) * [.6, 1, 1], axis=1) - .08, 0) * .6
        return np.min([jaw, head, e, n, throat], 0)

    def zones(self):
        return [HalfTube('head', [self.skull, self.bridge, self.cheek, self.brow, self.nose, self.hook], ['Head'], soft=.030, width=.34, size=1.62),
                Front('nose', [self.skull, self.bridge, self.nose, self.hook], ['Head'], soft=.030, origin=self.hp(self.tip[0] - .032, 0), axis=self.f, up=self.u, size=1.62),
                HalfTube('jaw', [self.jaw], ['Jaw'], soft=.010, width=.26, size=1.35),
                Hollow('socket', self.socket, self.brow, self.eye, size=1.62),
                Cavity('palate', [self.roof], width=.30, size=1.35), Cavity('floor', [self.floor], width=.28, size=1.35)]

    def share(self, V):
        """How far a place on the skin follows the jaw: only what lies below the gap of the mouth."""
        f, u, _ = self.hq(V)
        a = self.angle(f, u)
        return smoothstep(-5, -13, a) * smoothstep(self.hold, .006, self.jaw.dist(V)) * smoothstep(-.018, .105, f) * smoothstep(.018, .058, np.hypot(f, u))

    def gives(self, V):
        """Skin of the throat that stretches when the mouth closes: none of the shade in the fold of the open mouth there."""
        f, u, _ = self.hq(V)
        k = self.share(V)
        return smoothstep(-36, -44, self.angle(f, u)) * smoothstep(.02, .10, k) * smoothstep(.92, .82, k)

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
        if self.plain:                                       # the wall of the throat is lit as one plane that looks out of the open mouth, or its few large triangles show
            a, f, _, x = self.mouth(V)
            lip, mid = np.interp(f, *self.lip), np.radians(self.open) / 2
            w = (smoothstep(-26, -19, a) * smoothstep(62, 45, a) * smoothstep(lip - .004, lip - .016, x) * smoothstep(.155, .115, f) * smoothstep(-.010, .005, f))[:, None]
            N = unit(N * (1 - w) + np.einsum('vij,j->vi', R, self.hd(np.cos(mid), -np.sin(mid))) * w)
        return P, N

    def ink(self, P):
        """Width of the ink line around the skin of the open mouth: none in it and on its rims. The painted lips draw the line there, and before the dark throat the ink would show as a light thread."""
        a, f, _, x = self.mouth(P)
        lip = np.interp(f, *self.lip)
        wall = smoothstep(-26, -20, a) * smoothstep(40, 30, a) * smoothstep(lip + .004, lip - .004, x) * smoothstep(.155, .130, f) * smoothstep(-.012, .0, f)
        hollow = smoothstep(.0055, .0030, np.minimum(np.abs(self.roof.dist(P)), np.abs(self.floor.dist(P))))
        line = np.vstack([np.stack([np.interp(np.arange(0, len(e) - 1 + 1e-9, .1), np.arange(len(e)), e[:, k]) for k in range(3)], 1) for e in self.rims()])
        rim = smoothstep(.0075, .0045, np.linalg.norm((P * np.where(P[:, :1] < 0, -1, 1) ** [1, 0, 0])[:, None] - line[None], axis=2).min(1))
        return 1 - np.maximum(np.maximum(wall, hollow), rim)

    def shut_at(self, P):
        """Places on the lower jaw after the bite."""
        return self.o + (P - self.o) @ rot([1, 0, 0], self.bite).T

    def bitten(self, p):
        """A piece on the lower jaw, moved up with it into the closed mouth."""
        p.V, p.N = self.shut_at(p.V), p.N @ rot([1, 0, 0], self.bite).T
        return p

    def bones(self, r, neck, bit=(.082, .012, .124), rein=(.0562, .0286, .1224)):
        """Joints and sockets of the head; `neck` is the bone that carries it. bit: beside the corner of the mouth, where the ring lies on the skin;
        rein: the rear of its wire, where the rein is tied."""
        self.bit = self.hp(*bit)
        r.bone('ChamfronSocket', 'Head', self.hp(.17, .20), (0, 0, 1), socket=True)
        r.pair('ReinBit', 'Head', self.hp(*rein), (0, 0, 1), socket=True)
        r.bone('Jaw', 'Head', self.o, self.hd(1, -.10))
        at = self.ear_[0] if self.ear_ else (-.02, .06, .11)
        r.pair('Ear', 'Head', self.hp(*at), self.hd(-.90, .05, .36), z=(0, .3, .95))
        for n in ('Eye', 'EyelidUpper', 'EyelidLower'):
            r.pair(n, 'Head', self.eye, self.gaze, z=UP)

    # ------------------------------------------------------------ hard parts
    def horns(self, on_skin):
        """on_skin(p): nearest place on the body and the way out of it."""
        out = [self.horn(self.rows(rows), segs, 'horn%d' % k) for k, (rows, segs) in enumerate(self.horn_rows)]
        self.cones = [(a[:3], b[:3], np.mean(a[3:]), np.mean(b[3:])) for rows, _ in self.horn_rows for a, b in zip(self.rows(rows)[:3], self.rows(rows)[1:4])]          # what grows out of the skin, in the closed mouth
        out += self.brow_crest() if self.crest else []
        if self.nose_horn:
            f, u, l, r = self.nose_horn
            p, d = self.hp(f, u, 0), self.hd(-.10, 1)
            rim = r * (np.cos(TURN)[:, None] * unit(self.f - d * (self.f @ d)) + .5 * np.sin(TURN)[:, None] * self.x)
            far = next((k for k in np.arange(0, .060, .0015) if on_skin.depth(p - d * k + rim).max() < -.0015), .060)
            out.append(spike(p - d * far, d, l + far, r, -self.f, .30, .50, 6, 2, PLATE_BOX, tag='nosehorn'))
            self.cones.append((p - d * far, p + d * l, r * .7, 0))
        def put(rows, tag, depth, worn=lambda p: p, box=PLATE_BOX):
            out = []
            for f, u, x, l, r, d, flat in rows:
                p, d = self.hp(f, u, x), self.hd(*d)
                a = unit(np.cross(d, self.u if abs(d @ self.u) < .8 else self.f))
                rim = r * (np.cos(TURN)[:, None] * a + np.sin(TURN)[:, None] * np.cross(d, a))
                far = next((k for k in np.arange(0, .045, .0015) if depth(p - d * k + rim).max() < -.0015), .045)       # its root lies in the skin all around
                out.append(spike(p - d * far, d, l + far, r, self.u, .14, flat, 4, 2, box, tag=tag))
                self.cones.append((worn(p - d * far), worn(p + d * l), r * .85, 0))
            return out
        crown = []
        for f, u, x, l, r, d, flat in self.crown:
            (p, n), d = on_skin(self.hp(f, u, x)), self.hd(*d)
            deep = r * np.sqrt(1 - (n @ d) ** 2) + .003           # the front of its root goes into the skin as well
            crown.append(spike(p - n * deep, d, l + (deep - .012) / (n @ d), r, self.u, .14, flat, 4, 2, PLATE_BOX, tag='crown'))
            self.cones.append((p - n * deep, p - n * deep + d * l, r * .8, 0))
        return out + put(self.spikes, 'cheek', on_skin.depth) + crown + [self.bitten(p) for p in put(self.spurs, 'spur', lambda P: self.shut.dist(self.shut_at(P)), self.shut_at, JAW_BOX)]

    def horn(self, R, segs, tag):
        """A horn with a ridge along its outer side. Across it the texture goes by height: 0 below, 1 above, the ridge at one half."""
        p = tube('accents', R, segs, crease=180, tag=tag)
        C = np.array(R)[:, :3]
        T = unit(np.gradient(C, axis=0))
        U = unit(self.u - T * (T @ self.u)[:, None])
        q = p.V[:(len(R) - 1) * segs] - np.repeat(C[:-1], segs, 0)
        a, b = (q * np.repeat(U[:-1], segs, 0)).sum(1), np.linalg.norm(np.cross(q, np.repeat(U[:-1], segs, 0)) * np.repeat(T[:-1], segs, 0), axis=1)
        up = np.concatenate([.5 + np.arctan2(a, b) / np.pi, [.5]])
        arc = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(C, axis=0), axis=1))])
        along = np.concatenate([np.repeat(arc[:-1] / arc[-1], segs), [1.0]])
        n = (len(R) - 1) * segs + 1                          # without the point in the middle of the root
        F = p.F[(p.F < n).all(1)]
        return Part('accents', p.V[:n], F, uv=np.stack([up, along], 1) * np.subtract(HORN_BOX[2:], HORN_BOX[:2]) + HORN_BOX[:2], ol=np.clip(along / .12, 0, 1), crease=52, tag=tag)

    def contact(self, P, reach=.016):
        """How close places on the worn skin lie to the horns and spikes that grow out of it: 1 at their foot, 0 from `reach` on."""
        k, Q = np.zeros(len(P)), np.abs(P) * [1, 0, 0] + P * [0, 1, 1]
        for a, b, ra, rb in self.cones:
            a, b = np.asarray(a, float), np.asarray(b, float)
            i = np.flatnonzero(np.linalg.norm(Q - .5 * (a + b), axis=1) < .5 * np.linalg.norm(b - a) + max(ra, rb) + reach)
            t = np.clip((Q[i] - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
            d = np.linalg.norm(Q[i] - a - t[:, None] * (b - a), axis=1) - ra - t * (rb - ra)
            k[i] = np.maximum(k[i], smoothstep(reach, 0, d))
        return k

    def brow_crest(self):
        """Crest over the eye: horn plates that lie over each other, each bulging a little, with a soft ridge along its middle and its point up and back.
        Their lower edges run on into one line that hangs over the eye."""
        c, out = self.crest, []
        rise, step = c['rise']
        def line(name):
            q = np.array(c[name])[::-1]
            return lambda f: np.array([np.interp(f, q[:, 0], q[:, k]) for k in range(3)])
        up, mid, low = line('up'), line('ridge'), line('low')
        ways = ((0, 1, .45), (0, .25, 1), (0, -.25, 1))
        for k, (f0, f1, f2, *low_) in enumerate(c['plates']):
            V, uv, rows = [], [], (0, .5, 1.0) if k else (0, .14, .52, 1.0)          # the first plate ends in a round knob
            for q in rows:
                f = f0 + (f1 - f0) * q
                h = np.interp(q, (0, .5, 1), (-.007, .0025, step)) if k else np.interp(q, (0, .14, .52, 1), (-.004, .0045, .005, step))
                for j, (at, w) in enumerate(zip((up, mid, low), ways)):
                    last = q == 1.0 and j == 0
                    V.append(self.hp(*at(f2 if last else f)) + self.hd(*w) * (rise * (low_[0] if low_ else 1) if last else h * (.5 if j == 0 else 1)))
                    uv.append([.5 * j, q])
            n = 3 * (len(rows) - 1)
            m = f0 + (f1 - f0) * .62                          # one point inside the head closes the wedge
            V.append(self.hp(*(.5 * (up(m) + low(m)))) - self.x * .030 - self.u * .004)
            uv.append([1.0, .8])
            F = [t for i in range(len(rows) - 1) for j in range(2) for a in (3 * i + j,) for t in ([a, a + 1, a + 4], [a, a + 4, a + 3])]
            rim = [[3 * i + 5, 3 * i + 2, n + 3] for i in range(len(rows) - 1)] + [[n + 2, n + 1, n + 3][::-1], [n + 1, n, n + 3][::-1]] + [[3 * i, 3 * i + 3, n + 3] for i in range(len(rows) - 1)]
            rim = [[a, b, c_] for a, b, c_ in rim] + ([] if k else [[1, 0, n + 3], [2, 1, n + 3]])
            V, F, rim, uv = np.array(V), np.array(F), np.array(rim), np.array(uv)
            fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
            if fn.sum(0) @ self.x < 0:                       # the plate itself looks out of the head, the others close its sides
                F, fn = F[:, ::-1], -fn
            uv = uv * np.subtract(BAND_BOX[2:], BAND_BOX[:2]) + BAND_BOX[:2]
            N = unit(np.stack([np.bincount(F.ravel(), np.repeat(fn[:, i], 3), len(V)) for i in range(3)], 1) + 1e-12)
            ol = np.where(np.arange(len(V)) < 3, 0.0 if k else 1.0, 1.0)              # no ink from the front edge, which lies under the plate before it
            top = Part('accents', V[:n + 3], F, N[:n + 3], uv[:n + 3], ol=ol[:n + 3], tag='brow')
            c0, away = V[:n + 3].mean(0), []
            for t in rim:                                    # every closing face looks away from the plate's middle
                g = np.cross(V[t[1]] - V[t[0]], V[t[2]] - V[t[0]])
                away.append(t if g @ (V[t].mean(0) - c0) > 0 else t[::-1])
            out += [top, Part('accents', V, np.array(away), uv=uv, ol=0.0, crease=26, tag='brow')]
        return out

    def teeth(self, on_skin):
        """Every tooth starts inside the lip, where nobody sees its root, and the upper ones reach down in front of the closed lower lip."""
        out = []
        for rows, root, d, tag in ((self.fangs[0], self.gums[1], (-.10, -1, .04), 'tooth_up'), (self.fangs[1], self.gums[2], (.02, 1, .06), 'tooth_low')):
            for f, x, l, r in rows:
                p, d_ = self.hp(f, np.interp(f, self.gums[0], root), x), self.hd(*d)
                while tag == 'tooth_low' and l > .010 and self.flesh(self.shut_at(p + d_ * (l + .010))[None])[0] > -.004:
                    l -= .001                                # hidden in the closed mouth
                tip, a, b = p + d_ * (l + .010), self.f, self.x
                flat = min(.86, .0085 / r)                   # not thicker than the gum can hold
                rim = r * (np.cos(TURN)[:, None] * a + flat * np.sin(TURN)[:, None] * b)
                for _ in range(40):                          # its root moves into the gum until the skin closes all around it
                    q = on_skin.depth(p + rim)
                    if q.max() < -.0035:
                        break
                    out_ = on_skin.shape.normal((p + rim)[q.argmax()][None])[0]
                    p = p - d_ * .0007 - b * (out_ @ b) * .0009
                while tag == 'tooth_up' and self.shut.dist(p + (tip - p) * np.array([[.62], [.8], [1.0]])).min() < .0030:
                    tip = tip + b * .001
                long = np.linalg.norm(tip - p)
                out.append(spike(p, tip - p, long, r * min(long / (l + .010), 1.4) ** .8, -self.f, .26, flat, 5 if l > .02 else 4, 2 if l > .02 else 1, (0, 0, 1, 1), 'teeth', tag))
        return [self.bitten(p) if p.tag == 'tooth_low' else p for p in out]

    def tongue(self):
        """Lies on the lower jaw; in the closed mouth it is hidden in the skull. `fork` holds the rows of its two tips: f, u, place and half width to the side, above, below."""
        rows = self.rows([(f, u, 0, w, a, b) for f, u, w, a, b in self.tongue_])
        out = [open_base(tube('oral', rows, section=FURROW, crease=70, tag='tongue'), rows[0][:3])]
        out[0].uv = np.stack([.5 + .5 * out[0].V[:, 0] / max(r[3] for r in rows), out[0].uv[:, 1]], 1)            # seen from above
        if self.fork:
            tips = self.rows(self.fork)
            out.append(open_base(tube('oral', tips, 5, crease=70, uvbox=(.62, .70, .80, 1.0), tag='tongue'), tips[0][:3]))
        return [self.bitten(p) for p in out]

    def eyes(self):
        out, E, R, G = [], self.eye, self.r_eye, self.gaze
        V, F, q = disc_cap(E, R + .0012, unit(G + .052 * unit(np.cross(G, UP)) + .052 * UP), UP, 45, 2, 12)
        p = Part('eye_iris', V, F, crease=90, tag='iris')
        p.uv = np.stack([.25 + (q[:, 0] + .14) * .175, .5 - (q[:, 1] + .10) * .315], 1)              # the pupil sits a little further forward; the dark rim ends with the cap: no white shows
        out.append(p)
        out.append(lid('body', E, R, G, UP, self.upper, lambda a: self.upper(a) + 46, 0, nv=1, thick=.0066, sink=.30, at=LID_AT[0], tag='lid_up'))
        out.append(lid('body', E, R, G, UP, self.lower, lambda a: min(self.lower(a) - 31, -21), 0, nv=1, thick=.0060, sink=.60, at=LID_AT[1], tag='lid_low'))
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
        return self.angle(f, u), f, u, x

    def chin(self, P):
        """How much a place belongs to the pale lower jaw."""
        a, f, u, x = self.mouth(P)
        front = smoothstep(-8, -12, a) * smoothstep(.015, .055, f)
        back = smoothstep(.010, -.010, u + .16 * f) * smoothstep(.075, .035, f) * smoothstep(-.030, .005, f)       # further back the drawing says where it ends (drakeskin.jaw)
        return np.maximum(front, back) * smoothstep(.052, .022, self.jaw.dist(P)) * (np.linalg.norm(P - self.hp(.17, -.06), axis=1) < .44)

    def below(self, P):
        """How far the belly plates may be drawn: not on the head, and fading out where the skin of the throat follows the jaw."""
        f, u, _ = self.hq(P)
        return smoothstep(.015, -.015, u) * smoothstep(.24, .07, self.share(P)) * np.maximum(smoothstep(.075, .040, f), smoothstep(.020, .044, self.jaw.dist(P)))

    def under(self, P):
        """Underside of the jaw and the first skin of the throat behind it."""
        a, f, u, x = self.mouth(P)
        return smoothstep(-29, -36, a) * smoothstep(.110, .080, self.jaw.dist(P)) * smoothstep(-.045, -.012, f) * smoothstep(.100, .074, x)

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
    def bridle(self, t, fit, cheek=((.0785, .048), (.076, .070), (.0735, .096), (.0725, .1392)), nose=((.124, .053), (.166, .058), (.210, .067), (.252, .086), (.280, .111)), bridge=.294,
               band=((.150, 0), (.1465, .020), (.139, .040), (.1295, .059), (.1185, .076)), cut=((.1305, .0755), (.107, .0843)), ring=.0235, kind='diadem', stone=.0036):
        """A ring at the corner of the mouth with two straps tied to it: one runs up behind the eye below the plates of the brow, the other one along the
        upper lip and over the bridge of the nose. No strap closes the jaws. Between the brows the strap comes out again as a golden band with a stone;
        its end follows the line of the plates (cut: front and rear corner)."""
        side = lambda pts: fit.cast(np.stack([self.hp(f, u) for f, u in pts]), self.x)[0]
        above = lambda pts: fit.cast(np.stack([self.hp(f, 0, x) for f, x in pts]), self.u)[0]
        tied = t.hoop('bit', self.bit - self.x * .006, ring, .0048, off=.0075, bone='Head', count=14)
        t.belt('cheek', side(cheek), .0105, look='cheek', rows=4, bone='Head', lift=.0030, tied=tied, ends=(True, False))
        t.belt('nose', np.vstack([side(nose), above([(bridge, .024), (bridge + .004, 0)])]), .0110, look='cheek', rows=6, middle=(False, True), bone='Head', lift=.0030, tied=tied)
        t.belt('band', above(band), .0140, 'metal', 'brow', rows=5, middle=(True, False), bone='Head', cut=above(cut))
        t.plate('jewel', above(band[:1])[0], kind, stone, .0065, up=-(self.u - self.f), lift=.0030, bone='Head', look='gem top', bend=1.0)
        self.tied = tied
        return {k: 'bridle' for k in ('cheek', 'nose', 'bit', 'band', 'jewel')}
