"""Tempest Wyvern: blue, two legs and two bat wings (sheets gate_a_ref_04, option DM1 and sheet 07)."""
import numpy as np
from ..shapes import Shape, Loft, Ellipsoid, rot, unit
from ..rig import Rig
from ..skin import HalfTube, Tube
from ..parts import Part, outward
from ..uvpaint import smoothstep
from .. import batwing, scales, drake
from ..drake import spike, toe, toe_dir, arc_at, ridge, PLATE_BOX, HORN_BOX, CLAW_BOX, FIN_BOX, SPIKE_BOX

ID = 'mount_wyvern'
UP = np.array([0, 0, 1.0])

# ---------------------------------------------------------------- head: a long low wedge, its bridge runs straight to the snout; horns that lie back low
HEAD = drake.Head(
    [0, 1.318, 1.500], nod=14, size=1.08, eye=(.114, .043, .0625), r_eye=.0395, gaze=(.70, .70, .03), pale=-.046, bite=7.0,
    skull=[(-.095, .022, 0, .074, .062, .072), (-.025, .029, 0, .093, .074, .078), (.050, .026, 0, .089, .068, .073), (.125, .012, 0, .073, .053, .061), (.200, -.007, 0, .056, .043, .049), (.272, -.021, 0, .045, .036, .041),
           (.335, -.031, 0, .038, .032, .036), (.376, -.043, 0, .029, .026, .029)],
    cheek=((-.010, -.036, .062), (.048, .090, .055)),
    bone=[(.215, -.012, .051, .010, .010, .010), (.147, -.014, .068, .014, .013, .013), (.068, -.023, .082, .018, .017, .016), (-.010, -.036, .088, .020, .022, .020)],
    brow=[(.236, .026, .019, .018, .011, .011), (.181, .043, .036, .033, .015, .014), (.118, .065, .062, .044, .019, .015), (.047, .082, .079, .038, .021, .022), (-.030, .080, .072, .027, .020, .030)],
    nostril=((.330, -.004, .025), (.019, .030, .015)), slit=(.347, .005), hook=((.378, -.058, 0), (.025, .019, .023)),
    jaw=[(-.080, -.080, .071, .034, .054), (.000, -.089, .077, .044, .058), (.090, -.093, .064, .046, .056), (.175, -.093, .0485, .044, .051), (.255, -.092, .0365, .040, .046), (.325, -.090, .0290, .035, .041), (.358, -.089, .0235, .031, .036)],
    lip=((-.05, .05, .15, .25, .39), (.074, .071, .059, .046, .031)),
    # curved fangs in front, then smaller and smaller ones
    teeth=(((.350, .0265, .046, .0135), (.306, .0320, .024, .0105), (.261, .0370, .034, .0120), (.215, .0425, .022, .0100), (.173, .0485, .018, .0090), (.133, .0550, .015, .0082)),
           ((.328, .0225, .028, .0100), (.278, .0280, .019, .0084), (.228, .0345, .023, .0092), (.180, .0410, .017, .0080), (.136, .0480, .014, .0074))),
    gums=((0, .1, .2, .38), (-.028, -.032, -.034, -.044), (-.056, -.057, -.058, -.060)),
    tongue=[(-.010, -.060, .037, .012, .011), (.095, -.058, .038, .013, .011), (.180, -.061, .030, .011, .009), (.245, -.068, .020, .008, .007), (.276, -.072, .013, .006, .006)], fork=.050,
    horns=(([(.002, .064, .052, .040, .038, .038), (-.055, .088, .073, .039, .037, .037), (-.125, .104, .096, .033, .032, .032), (-.200, .122, .112, .026, .026, .026), (-.268, .156, .116, .0180, .0180, .0180), (-.322, .206, .108, .0095, .0095, .0095),
             (-.352, .252, .098, 0, 0, 0)], 6),),
    plates=(), nose_horn=None, chin=(.312, -.112, .040, .015), socket=(.047, .034, .025), sink=.004,
    # a comb of horny spikes along the rear edge of the jaw
    cheeks=[(-.046, .012, .083, .118, .022, (-1, .52, .46)), (-.056, -.026, .089, .150, .026, (-1, .20, .46)), (-.054, -.068, .085, .130, .024, (-1, -.06, .42)), (-.034, -.108, .073, .096, .020, (-1, -.30, .34))],
    shields=(((-.032, .350, -.03, .030), (-.004, .318, .17, .036)), ((.0, .356, -.08, .042),), ((-.071, .345, -.04, .033),)),
    rim=dict(wide=(1.13, 1.02), dark=.55, rim=(.20, .18, .24), shade=(.50, .50, .60)), lips=(.32, .30, .38))
BROWS = [(.244, .037, .025, .108, .019, .012), (.194, .055, .045, .120, .025, .015), (.137, .076, .069, .124, .029, .016), (.072, .097, .088, .112, .028, .015)]       # angular plates along the edge of the brow, blue like the crest
hp, hd, hq = HEAD.hp, HEAD.hd, HEAD.hq

# ---------------------------------------------------------------- body: a deep keel that rises in one curve to breast and throat, a slim waist
TRUNK = Loft([[0, -.30, .765, .112, .105, .110], [0, -.12, .790, .162, .140, .145], [0, .06, .800, .182, .155, .163], [0, .24, .802, .200, .173, .192], [0, .42, .810, .224, .197, .230],
              [0, .60, .842, .246, .206, .268], [0, .755, .915, .238, .198, .292], [0, .880, 1.030, .196, .174, .262], [0, .957, 1.155, .155, .149, .206], [0, 1.006, 1.272, .127, .128, .160],
              [0, 1.062, 1.376, .109, .112, .130], [0, 1.140, 1.450, .099, .100, .110], [0, 1.235, 1.488, .092, .094, .098]], cap=(.05, .05))
BREAST = Ellipsoid([0, .850, .845], [.176, .172, .205], rot([1, 0, 0], -20))
BOSS = Ellipsoid([.148, .790, .998], [.108, .144, .107], rot([1, 0, 0], -14))       # shoulder that the wing grows out of
HLEG = Loft([[.115, -.130, .820, .12, .22, .21], [.200, -.085, .715, .158, .228, .218], [.272, .010, .575, .138, .166, .128], [.281, .018, .470, .107, .132, .098], [.274, -.105, .365, .080, .097, .092],
             [.270, -.195, .275, .068, .079, .076], [.268, -.185, .175, .062, .069, .066]], cap=(.08, .03))
THIGH = Ellipsoid([.248, -.055, .665], [.128, .190, .204], rot([1, 0, 0], 24))
CALF = Ellipsoid([.278, -.045, .430], [.082, .092, .100], rot([1, 0, 0], -40))
HFOOT = Loft([[.269, -.160, .146, .063, .066], [.272, -.106, .092, .078, .056], [.275, -.044, .058, .088, .042]], cap=(.03, .03))
HROOT = np.array([.275, -.074, .054])
HTOES = ((-31, .205), (-1, .250), (29, .215))                 # direction (inwards negative) and length from the middle of the foot
HTOE = [toe(HROOT, a, l, 1.14) for a, l in HTOES]
# a small fourth toe on the inner side points backwards
_d = unit([-.55, -.84, 0])
SPUR = Loft([[*(HROOT + _d * .040 + [0, 0, .030]), .034, .036], [*(HROOT + _d * .085 + [0, 0, .014]), .028, .029], [*(HROOT + _d * .125 + [0, 0, -.008]), .022, .022]], cap=(.02, .018)), HROOT + _d * .125 + [0, 0, -.008], _d
TAILP = np.array([[0, -.22, .775, .140], [0, -.42, .722, .127], [0, -.64, .656, .111], [0, -.90, .608, .095], [0, -1.16, .618, .079], [0, -1.42, .668, .063], [0, -1.66, .714, .049], [0, -1.86, .716, .037], [0, -2.00, .690, .026]])
TAIL = Loft(TAILP, cap=(.05, .014))

WING = batwing.BatWing([.226, .79, 1.098], 15, S=(0, 0), E=(.64, -.28), W=(1.15, .06), digits=[(8, 1.20, -11), (36, 1.14, -9), (68, 1.00, -7)],
                       arm=[(-.026, .054, .060, .059, .049), (.078, .078, .080, .075, .063), (.33, .076, .094, .070, .068), (.62, .054, .064, .050, .050), (.90, .056, .072, .052, .052), (1.12, .056, .070, .050, .049),
                            (1.45, .043, .050, .039, .039), (1.78, .038, .041, .033, .034), (1.97, .043, .043, .036, .036)],
                       edge=[(.195, -.225), (.350, -.345), (.49, -.52), (.74, -.74), (.85, -.70), (1.03, -.68), (1.19, -.73)], ribs=7, finger=(.0215, .0200, .0215, .0130, 0))
# the shoulder runs on into the arm of the wing
STUMP = Loft([[*WING.at(-.12, .024, -.030), .122, .102, .102], [*WING.at(-.045, .021, -.008), .104, .098, .084], [*WING.at(.000, .013, .000), .093, .095, .070], [*WING.at(.045, -.003, .003), .078, .083, .058]],
             side=(0, -1, 0), cap=(.02, .012))
TOES = HTOE + [SPUR]


def body():
    s = Shape(0.05)
    s.add(TRUNK)
    s.add(BREAST, .12).add(BOSS, .08).add(STUMP, .06)
    s.add(HLEG, .07).add(THIGH, .06).add(CALF, .05).add(HFOOT, .03)
    for t, _, _ in TOES:
        s.add(t, .013)
    s.add(TAIL, .07)
    HEAD.add(s)
    return s


def detail(P):
    """Finer triangles in the head and in the toes."""
    t = .0295 + np.maximum(P[:, 2] - .075, 0) * .6 + np.maximum(np.abs(P[:, 1] - .02) - .12, 0) * .5       # toes
    w = .046 + np.maximum(np.linalg.norm(P - WING.at(.03, 0), axis=1) - .10, 0) * .6
    return np.min([HEAD.detail(P), t, w], 0)


MESH = dict(h0=.012, chord=.0080, lo=.0165, hi=.110, iters=7, pins=[[0, -2.012, .688]] + [p + d * .019 for _, p, d in HTOE] + [SPUR[1] + SPUR[2] * .015])


# ---------------------------------------------------------------- skeleton
def skeleton():
    r = Rig()
    r.bone('Root', None, [0, 0, 0])
    r.chain(['Pelvis', 'Spine_01', 'Spine_02', 'Spine_03', 'Chest', 'Neck_01', 'Neck_02', 'Neck_03', 'Neck_04', 'Neck_05', 'Head'], 'Root',
            [[0, -.10, .80], [0, .05, .81], [0, .22, .83], [0, .42, .855], [0, .62, .92], [0, .79, 1.01], [0, .885, 1.095], [0, .950, 1.205], [0, 1.002, 1.315], [0, 1.075, 1.405], hp(-.080, -.055)], hp(.20, -.03))
    r.bone('SaddleAnchor', 'Spine_02', ANCHOR, (0, 0, 1), socket=True)
    r.pair('Stirrup', 'Spine_02', STIRRUP, (0, 0, 1), socket=True)
    r.bone('PassengerSnatchAnchor', 'Pelvis', [0, -.22, 1.02], (0, 0, 1), socket=True)
    HEAD.bones(r, 'Neck_05')
    r.pair('Scapula', 'Chest', [.15, .66, 1.00], (.1, .15, -.95))
    r.chain(['RearThigh', 'RearShin', 'RearHock', 'RearPastern'], 'Pelvis', [[.175, -.095, .775], [.279, .044, .498], [.269, -.192, .274], [.269, -.170, .138]], [.273, -.104, .055], pair=True)
    r.pair('RearFoot', 'RearPastern', [.274, -.094, .050])
    for n, k in (('Inner', 0), ('Mid', 1), ('Outer', 2)):
        d = HTOE[k][2]
        r.pair('RearToe' + n, 'RearFoot', HTOE[k][1] - d * .085 + [0, 0, .012], d, x=np.cross(d, UP))
    r.pair('RearToeBack', 'RearFoot', SPUR[1] - SPUR[2] * .060 + [0, 0, .014], SPUR[2], x=np.cross(SPUR[2], UP))
    T = [[0, -.27, .765], [0, -.46, .704], [0, -.68, .640], [0, -.92, .602], [0, -1.17, .616], [0, -1.42, .668], [0, -1.64, .711], [0, -1.82, .718]]
    r.chain(['Tail_%02d' % (i + 1) for i in range(8)], 'Pelvis', T, [0, -1.95, .702])
    r.chain(['TailDyn_01', 'TailDyn_02'], 'Tail_08', [[0, -1.95, .702], [0, -2.10, .655]], [0, -2.36, .565])
    WING.add_bones(r)
    return r.finish()


def zones():
    names = ('Inner', 'Mid', 'Outer', 'Back')
    return [
        Tube('stump', [STUMP], ['Chest'], soft=.035, width=.44, seam=180, bias=-.004),
        HalfTube('trunk', [TRUNK, BREAST, BOSS], ['Pelvis', 'Spine_01', 'Spine_02', 'Spine_03', 'Chest'] + ['Neck_0%d' % i for i in range(1, 6)], soft=.030, joint=.5, width=.72),
        *HEAD.zones(),
        Tube('hleg', [HLEG, THIGH, CALF], ['RearThigh_R', 'RearShin_R', 'RearHock_R', 'RearPastern_R'], soft=.045, joint=.42, width=.62, seam=-90),
        Tube('hfoot', [HFOOT], ['RearPastern_R', 'RearFoot_R'], soft=.020, joint=.4, width=.40, seam=180),
        *[Tube('htoe%d' % i, [TOES[i][0]], ['RearToe%s_R' % names[i]], soft=.012, width=.18, seam=180) for i in range(4)],
        HalfTube('tail', [TAIL], ['Tail_%02d' % (i + 1) for i in range(8)] + ['TailDyn_01'], soft=.040, joint=.5, width=.27),
    ]


GRIP = (-.07, .07)                                        # from where to where along the arm the skin of the shoulder turns with it
FLANK = (-.16, .16), (.40, .70), .70                       # where the front of the thigh stays with the flank: along the body, in height, and how much


def special(V, W, g, rig):
    """The root of the wing follows the arm, the front of the thigh stays with the flank; only what lies below the gap of the mouth follows the jaw."""
    k = (smoothstep(*GRIP, (V - WING.o) @ WING.ex) * g[:, 0])[:, None]
    W = W * (1 - k)
    W[:, rig.jidx['WingShoulder_R']] += k[:, 0]
    k = W[:, rig.jidx['RearThigh_R']] * smoothstep(*FLANK[0], V[:, 1]) * smoothstep(*FLANK[1], V[:, 2]) * FLANK[2]
    W[:, rig.jidx['RearThigh_R']] -= k
    W[:, rig.jidx['Spine_01']] += .6 * k
    W[:, rig.jidx['Pelvis']] += .4 * k
    return HEAD.jaw_weights(V, W, rig)


close = HEAD.close
on_skin = drake.Hide(body)


# ---------------------------------------------------------------- hard parts
def claws():
    out = []
    for i, (_, p, d) in enumerate(TOES):
        l, r = ((.092, .0205) if i < 3 else (.066, .0165))
        out.append(spike(p + d * .002 + [0, 0, .004], unit(d + [0, 0, .20]), l, r, (0, 0, -1), .52, .92, 5, 3, CLAW_BOX, tag='hclaw%d' % i))
    for p, d, l, r, bone, back in WING.claws(dict(thumb=(.17, .033), tips=(.120, .0150))):
        out.append(spike(p, d, l, r, back, .30, 1.0, *((5, 3) if 'Thumb' in bone else (4, 2)), CLAW_BOX, tag='w:' + bone))
    return out


def solids():
    return HEAD.horns(on_skin) + HEAD.teeth(on_skin) + HEAD.tongue() + HEAD.eyes() + claws()


def bone_of(p):
    """Name of the bone that carries a hard part (+X side)."""
    t = p.tag
    if t.startswith('w:'):
        return t[2:]
    if t[1:5] == 'claw':
        return 'RearToe%s_R' % ('Inner', 'Mid', 'Outer', 'Back')[int(t[-1])]
    return HEAD.carried.get(t, 'Head')


# ---------------------------------------------------------------- colours
INK, LIDS, LID_TONE, LID_RIM = (.40, .40, .48), ((0, 0, 0, 0), (0, 0, 0, 0)), ((158, 164, 182), (176, 180, 196)), (.16, .24)
SPLIT = -.28                                              # the plates of belly and tail meet here
_T, _L = TRUNK.arc[-1], TAIL.arc[-1]
BELLY = scales.Belly(TRUNK, 1, wide=((0, 50), (_T - 1.30, 58), (_T - .95, 60), (_T - .55, 52), (_T - .30, 50), (_T, 54)), step=((0, .056), (_T - 1.0, .076), (_T - .60, .072), (_T - .12, .046), (_T, .042)),
                     vee=((0, .016), (_T - 1.05, .026), (_T - .75, .052), (_T - .35, .042), (_T, .018)), zero=arc_at(TRUNK, SPLIT))
UNDER = scales.Belly(TAIL, -1, wide=((0, 50), (.5, 52), (_L - .25, 46), (_L, 34)), step=((0, .056), (.7, .048), (_L, .030)), vee=((0, .016), (_L, .008)), zero=arc_at(TAIL, SPLIT), down=1)


def pale(P):
    """How much a place belongs to the pale inner and rear side of a leg; the border runs along the scales."""
    a, b, _, R, arc, _ = HLEG.local(P)
    a, b = a / R[:, 0], b / np.where(b >= 0, R[:, 1], R[:, 2])
    k = (-.86 * a - .50 * b) / np.maximum(np.hypot(a, b), 1e-6)
    return smoothstep(.62, .74, k) * smoothstep(.14, .18, P[:, 2]) * smoothstep(-.02, .02, TRUNK.dist(P) - HLEG.dist(P))


def zone(P):
    """Colour weights (cream, muzzle, feet, dark blue of the back) of the scales."""
    W = np.zeros((len(P), 4))
    a, b, _, R, arc, _ = TRUNK.local(P)
    top = np.degrees(np.arctan2(np.abs(a) / R[:, 0], b / np.where(b >= 0, R[:, 1], R[:, 2])))
    a, b, _, R, arc, _ = TAIL.local(P)
    top = np.where(P[:, 1] < SPLIT, np.degrees(np.arctan2(np.abs(a) / R[:, 0], -b / np.where(b >= 0, R[:, 1], R[:, 2]))), top)       # this line has its `up` below
    leg = HLEG.dist(P) - np.minimum(TRUNK.dist(P), TAIL.dist(P))
    W[:, 3] = .80 * smoothstep(52, 16, top) * smoothstep(-.02, .03, leg)
    f, u, x = hq(P)
    crown = smoothstep(.045, .085, u) * smoothstep(-.16, -.06, f)
    W[:, 3] = np.maximum(W[:, 3] * (1 - smoothstep(1.36, 1.44, P[:, 2])), .55 * crown)
    W[:, 2] = smoothstep(.150, .070, P[:, 2]) * (np.abs(P[:, 0]) > .09) * (np.abs(P[:, 1]) < 1.2)
    k = pale(P) * (np.abs(P[:, 0]) > .06)
    W *= 1 - k[:, None]
    W[:, 0] = k
    k = HEAD.chin(P) * (P[:, 1] > 1.10)
    W *= 1 - k[:, None]
    W[:, 1] = k
    return W


def flow(P):
    return scales.flow(P, [(TRUNK, -1, (0, 0, -.10)), (HLEG, 1, (0, 0, 0)), (TAIL, 1, (0, 0, 0)), (STUMP, 1, (0, -.45, 0))], hp(.40, -.03), hp(.10, 0), (.17, .30), blend=.045)


def calm(P):
    """How firmly the scales are drawn: on neck, shoulders, thighs and back; the planes between them stay quiet."""
    a, b, _, R, arc, _ = TRUNK.local(P)
    top = np.degrees(np.arctan2(np.abs(a) / R[:, 0], b / np.where(b >= 0, R[:, 1], R[:, 2])))
    k = np.max([smoothstep(.09, .0, s.dist(P)) for s in (THIGH, BOSS)], 0)
    return np.maximum(k, np.maximum(smoothstep(70, 30, top) * (P[:, 1] > SPLIT), np.maximum(smoothstep(1.02, 1.18, P[:, 2]), .7 * (P[:, 1] <= SPLIT))))


def spacing(P):
    """Distance of the scales: large on neck, shoulders and thighs, small on the face and towards feet and tail."""
    f, u, h = hq(P)
    s = .041 + .010 * smoothstep(.10, -.02, THIGH.dist(P))
    s = np.where(P[:, 1] < SPLIT, np.interp(-P[:, 1], [.28, 1.0, 1.95], [.042, .034, .018]), s)
    s = np.minimum(s, .0175 + .060 * np.maximum(P[:, 2] - .15, 0) + 9 * (np.abs(P[:, 0]) < .09))
    s = np.minimum(s, .039 + .20 * np.maximum(STUMP.dist(P), 0))
    s = np.minimum(s, .0145 + .110 * np.maximum(HEAD.away(P) - .11, 0))
    return np.where((f > .16) & (u > -.045) & (np.linalg.norm(P - hp(.10, 0), axis=1) < .3), .0120, s)


def plates(c, side):
    """Belly plates from the throat to the end of the tail."""
    y = c.P[:, 1]
    free = c.coarse(lambda Q, _: HEAD.below(Q))
    grey = dict(ink=(.56, .54, .58), side=(.56, .56, .64))
    scales.belly(c, BELLY, (y > SPLIT) & side & free, **grey)
    scales.belly(c, UNDER, (y <= SPLIT) & side, **grey)


def paint_body(c, shape, half):
    # slender pointed scales
    drake.paint_skin(c, shape, half, HEAD, [t[0] for t in TOES], (HFOOT,), (HLEG, THIGH, CALF, HFOOT), (TRUNK, BREAST, TAIL), zone, flow, spacing, plates, INK, (.58, .58, .66), (.46, .46, .54),
                     sharp=(1.35, .35), size=(2.25, 1.30), turn=5, hint=lambda R: .88 - .66 * calm(R))


def paint_accents(res=1024):
    return scales.horn_sheet(HORN_BOX, PLATE_BOX, CLAW_BOX, res, root=(.66, .64, .65), tip=(1.0, .99, .97), claw_tip=(.66, .64, .65), line=(.50, .47, .48), dark=(.60, .56, .58))


def paint_mane():
    return scales.spike_sheet(SPIKE_BOX, FIN_BOX, HEAD.fin_[2])


def paint_wings():
    skin = dict(warm=1.0, least=.50, gold=.45, vein=(.56, .64, .76))
    return WING.paint(dict(top=dict(skin, glow=.62, rim=.05, arm=.88), low=dict(skin, least=.62, glow=.72, rim=.04, arm=.92), ink=np.array([.27, .30, .40])))


# ---------------------------------------------------------------- saddle and bridle
ANCHOR = np.array([0, .330, 1.080])
STIRRUP = np.array([.330, .406, .518])                  # hangs as far below the seat as on the horses, so that the princess sits as on them
GIRTH = .300
# breastplate: places and heights at the side below the wings, then angles (0 = middle of the breast) and heights in front
STRAP = ((.545, .900), (.64, .905), (.74, .908), (.83, .905)), (62, 46, 31, 16, 0), (.898, .872, .842, .812, .788)


def tack(fit):
    from ..saddlery import Saddler
    t = Saddler(fit, ID, (.383, 1.041), .745, style=dict(pad=20), columns=((478, 499.5), (540, 540), (600, 600)), slant=21)
    t.seat()
    t.girth(GIRTH)
    t.stirrups(STIRRUP, .396)
    t.billet(.436, .376)
    # breastplate: from the pad below the wings to a medal on the breast, and from there along the keel to the girth
    side = fit.cast([[0, y, z] for y, z in STRAP[0]], [1, 0, 0])[0]
    b, z = np.radians(STRAP[1]), np.array(STRAP[2])
    front = fit.cast(np.stack([0 * b, 0 * b + .78, z], 1), np.stack([np.sin(b), np.cos(b), 0 * b], 1))[0]
    t.belt('breast', np.vstack([side, front]), .0225, look='edged', rows=12, thick=.0055, scale=.36, middle=(False, True), over=t.saddle.pads, floor=((0.0, .05, .11), (.0185, .0170, .004)))
    a = np.radians([3, 26, 52, 78])                      # from the breast around to the belly
    below = fit.cast([0, .76, .78], np.stack([0 * a, np.cos(a), -np.sin(a)], 1))[0]
    belly = fit.cast([[0, y, .78] for y in (.70, .58, .45, GIRTH + .02)], [0, 0, -1])[0]
    t.keel('chest', np.vstack([below, belly]), .0160, lift=.0015, scale=.40)
    t.plate('medal', front[-1] + [0, 0, .004], 'shield', .0047, look='gem')
    names = HEAD.bridle(t, fit, cheek=((.004, .076), (.003, .055), (.000, .035), (-.002, .012), (-.001, -.012), (.005, -.032), (.012, -.046)), band=((.070, 0), (.065, .017), (.057, .032), (.047, .045)), stone=.0042, kind='drop', tip=-1)
    return t.parts({k: 'breast' for k in ('breast', 'medal', 'chest')} | names)


def crest(rig):
    """Broad pointed plates from the nape to the tail; each one lies over the next. The saddle's place stays free."""
    out = []
    neck = [(TRUNK, a, h, 1) for a, h in zip(np.linspace(TRUNK.arc[-1] - .02, TRUNK.arc[-1] - .70, 8), (.098, .108, .116, .124, .128, .128, .122, .108))]
    back = [(TRUNK, arc_at(TRUNK, y), h, 1) for y, h in ((-.05, .078), (-.155, .096), (-.265, .108))]
    tail = [(TAIL, a, h, -1) for a, h in zip(np.linspace(.13, TAIL.arc[-1] - .16, 14), (.112, .112, .110, .106, .101, .096, .090, .084, .078, .072, .066, .060, .055, .050))]
    for line, arc, h, sg in neck + back + tail:
        c, t, u, r = ridge(line, arc)
        t = t * sg
        out.append(spike(c + u * (r - .020) + t * h * .55, unit(u * (.56 if line is TRUNK else .44) - t * .90), 1.28 * h, .20 * h, u, .05, 2.5, 4, 2, SPIKE_BOX, 'mane', 'crest'))
    return out


def crown(rig):
    """Angular plates along the brow and a row of broad ones between the horns, all in the blue of the crest."""
    out = []
    for p in HEAD.brow_plates(on_skin, BROWS):
        p.mat, p.tag = 'mane', 'brow'
        p.uv = (p.uv - PLATE_BOX[:2]) / np.subtract(PLATE_BOX[2:], PLATE_BOX[:2]) * np.subtract(SPIKE_BOX[2:], SPIKE_BOX[:2]) + SPIKE_BOX[:2]
        out.append(p)
    for f, u, l, r in ((.020, .092, .080, .0105), (-.055, .092, .112, .0150), (-.106, .078, .114, .0220)):
        out.append(spike(hp(f, u - .016, 0), hd(-1, .56), l * HEAD.s, r * HEAD.s, HEAD.u, .05, 2.0, 4, 2, SPIKE_BOX, 'mane', 'crown'))
    return out


def spade():
    """Arrow at the end of the tail: four barbs that sweep forward, the outer ones broad, the upper and lower one narrow."""
    a, d = np.array([0, -2.005, .688]), unit([0, -.905, -.425])
    x, u = np.array([1.0, 0, 0]), np.cross([1.0, 0, 0], d)
    V, uv = [a + d * .46], [(.12, .98)]
    barbs = ((x, .128), (u, .072), (-x, .128), (-u, .072))
    for ring, (at, grow, inner) in enumerate(((-.035, 1.0, .026), (.17, .62, .030))):
        for i in range(4):
            e, l = barbs[i]
            e1, l1 = barbs[(i + 1) % 4]
            V.append(a + d * (at - (.045 if ring == 0 else 0)) + e * l * grow); uv.append((.12 if i % 2 else .03, .10 + .45 * ring))
            V.append(a + d * (at + .045 * (1 - ring)) + unit(e + e1) * inner); uv.append((.07, .10 + .45 * ring))
    V.append(a - d * .02); uv.append((.12, .04))
    F = []
    for j in range(8):
        k = (j + 1) % 8
        F += [[0, 9 + j, 9 + k], [9 + j, 1 + j, 1 + k], [9 + j, 1 + k, 9 + k], [1 + j, 17, 1 + k]]
    return outward(Part('mane', np.array(V), np.array(F), uv=np.array(uv, float), crease=40, tag='spade'))


def mane(fit, rig):
    out = []
    names = ['Tail_%02d' % (i + 1) for i in range(8)] + ['TailDyn_01', 'TailDyn_02']
    for p in crest(rig):
        c = p.V[np.argsort(p.uv[:, 1])[:4]].mean(0)
        p.W = np.tile(fit.skin.weights(c[None]), (len(p.V), 1))
        out.append(p)
    p = spade()
    p.W = rig.along(p.V, names, .06, [0, -2.36, .565])
    out.append(p)
    for p in crown(rig):
        p.W = rig.one('Head', len(p.V))
        out += fit.pair(p) if p.tag == 'brow' else [p]
    return out


# ---------------------------------------------------------------- movement
MOVE = dict(
    # resting wings (sheet 04 from the side): the arm rises beside the princess, the wrist with its claw is the highest point behind her, the fingers sweep back and down
    fold=dict(E=(.630, .300, 1.370), W=(.575, -.210, 1.706), hand=(-.03, -.85, -.10), digits=[(-.05, -.99, .03), (-.06, -.90, -.38), (-.08, -.64, -.74)],
              arm_n=(-.45, -.10, .8), fore_n=(-.9, 0, .30), hand_n=(-.98, 0, -.1), digit_n=(-.98, 0, -.1), sag=-3.5, gather=(.32, .36), thumb=(.30, .45, .85)),
    # in the dive the fingers close to an arrow beside the princess
    stoop=dict(E=(.68, .31, 1.27), W=(.725, .895, 1.335), hand=(-.02, -.985, .17), digits=[(-.02, -.96, .27), (-.05, -.99, .08), (-.08, -.99, -.12)],
               arm_n=(.53, .69, .49), fore_n=(-.45, .10, .89), hand_n=(-.62, .12, .77), digit_n=(-.62, .12, .77), sag=-4.0, gather=(.40, .50)),
    beat=dict(up=(40, 8, -30, -18, 14, 36), back=(2, -4, -10, 4, 10, 8), twist=(-2, -12, -6, 8, 14, 6), elbow=(4, 0, 6, 38, 50, 22), wrist=(4, 0, 10, 56, 74, 30), close=(0, -.05, .05, .50, .74, .25),
              bend=(4, 6, 0, -8, -6, 2), hand=(16, 10, -8, -14, -14, 2), flex=(2, 24, 12, -12, -16, -6), slot=(0,) * 6, wash=(-4, 8, 5, -4, -8, -6)),
    height=1.40, fast_height=1.30, heave=.055, pivot=(0, .33, .85),
    ears=5.0, wind=.6, neck=tuple('Neck_0%d' % i for i in range(1, 6)), neck_slow=(-8, -6, -3, 1, 5), neck_fast=(-17, -13, -8, 0, 9), neck_call=(4, 4, 2, 0, -2),
    tail=tuple('Tail_%02d' % (i + 1) for i in range(8)), tail_slow=(-22, -21, -17, -11, -5, 1, 5, 8), tail_fast=(-9, -9, -8, -6, -4, -2, 1, 3), tail_wave=(8, 13),
    # no forelegs; the legs hang relaxed in slow flight and trail in fast flight
    front=(), rear_slow=(14, -60, -30, -22), rear_fast=(-34, -88, -86, -90), rear_call=(46, -18, 30, 26), rear_foot=('RearFoot', 35.0, -60.0), curl=(30, 38), grip=.88,
    toes=[('RearToe' + n, np.cross(k, UP)) for n, k in zip(('Inner', 'Mid', 'Outer', 'Back'), [t[2] for t in TOES])])


def motions(rig):
    from ..flight import Flyer
    f = Flyer(rig, WING, MOVE)
    f.clips()
    return f.motions
