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

# ---------------------------------------------------------------- head: a low wedge with a narrow, pointed snout
HEAD = drake.Head(
    [0, 1.325, 1.408], nod=16, size=1.08, eye=(.106, .037, .056), r_eye=.0375, gaze=(.74, .68, .03), droop=2.0, pale=-.026,
    skull=[(-.095, .020, 0, .074, .062, .070), (-.025, .026, 0, .096, .078, .076), (.050, .024, 0, .095, .075, .073), (.125, .010, 0, .082, .064, .062), (.195, -.006, 0, .064, .052, .052), (.258, -.022, 0, .047, .041, .042),
           (.308, -.036, 0, .031, .030, .032)],
    cheek=((.000, -.036, .066), (.044, .090, .054)),
    brow=[(.196, .028, .028, .019, .012, .012), (.150, .043, .053, .032, .015, .014), (.100, .063, .071, .040, .018, .016), (.045, .080, .077, .038, .019, .020), (-.028, .080, .062, .030, .016, .030)],
    nostril=((.268, -.002, .026), (.017, .030, .018)), slit=(.277, .006), hook=((.322, -.052, 0), (.023, .022, .024)),
    jaw=[(-.055, -.088, .074, .036, .052), (.030, -.094, .077, .042, .051), (.115, -.098, .067, .044, .045), (.185, -.102, .056, .044, .040), (.245, -.106, .041, .042, .037), (.285, -.108, .031, .038, .034)],
    lip=((-.03, .05, .14, .22, .31), (.075, .073, .061, .047, .034)),
    teeth=(((.294, .0325, .036, .0082), (.254, .0455, .032, .0082), (.215, .044, .024, .0072), (.176, .049, .024, .0076), (.134, .054, .020, .0070)), ((.268, .027, .030, .0080), (.232, .036, .022, .0070), (.194, .041, .024, .0076), (.152, .048, .020, .0068))),
    gums=((.10, .31), (-.043, -.050), (-.062, -.076)), tongue=[(.010, -.058, .036, .013, .012), (.085, -.049, .036, .015, .012), (.160, -.049, .030, .013, .010), (.212, -.051, .021, .009, .008), (.243, -.050, .014, .006, .006)], fork=.050,
    horns=(([(-.010, .056, .052, .045, .042, .042), (-.055, .084, .074, .042, .040, .040), (-.120, .110, .106, .036, .035, .035), (-.190, .130, .140, .029, .029, .029), (-.255, .158, .164, .021, .021, .021), (-.310, .204, .174, .012, .012, .012),
             (-.348, .262, .168, 0, 0, 0)], 6),),
    plates=(), nose_horn=None, chin=(.258, -.128, .046, .016), cheeks=(), socket=(.048, .036, .026), sink=.013,
    spurs=((.030, -.140, .052, .062, .015, (-.92, -.42, .30)), (.100, -.140, .044, .050, .013, (-.88, -.52, .22)), (.170, -.138, .034, .040, .011, (-.84, -.60, .18))),
    rim=dict(rim=(.20, .18, .24), shade=(.50, .50, .60)), lips=(.32, .30, .38))
FRILL = ((-.040, -.040, .084), (.42, .14, .90), ((58, .070), (34, .275), (16, .115), (4, .215), (-14, .092), (-28, .150), (-48, .068), (-62, .098), (-86, .044)))      # place, way out, angle and length of notches and points
hp, hd, hq = HEAD.hp, HEAD.hd, HEAD.hq

# ---------------------------------------------------------------- body
TRUNK = Loft([[0, -.30, .765, .110, .105, .110], [0, -.12, .785, .155, .140, .140], [0, .06, .800, .172, .155, .155], [0, .24, .815, .186, .160, .170], [0, .42, .842, .210, .165, .205],
              [0, .60, .890, .236, .160, .250], [0, .745, .955, .226, .168, .258], [0, .875, 1.055, .174, .158, .208], [0, .970, 1.165, .134, .134, .152], [0, 1.055, 1.270, .109, .116, .120],
              [0, 1.145, 1.350, .098, .104, .104], [0, 1.240, 1.392, .092, .094, .096]], cap=(.05, .05))
BREAST = Ellipsoid([0, .790, .848], [.170, .176, .202])
BOSS = Ellipsoid([.141, .800, .991], [.106, .147, .105], rot([1, 0, 0], -14))       # shoulder that the wing grows out of
HLEG = Loft([[.110, -.110, .810, .10, .20, .19], [.186, -.068, .710, .128, .200, .200], [.252, .006, .570, .116, .142, .100], [.258, .010, .475, .090, .116, .072], [.250, -.098, .380, .069, .086, .080],
             [.247, -.180, .290, .061, .071, .068], [.247, -.172, .185, .056, .063, .060]], cap=(.08, .03))
THIGH = Ellipsoid([.230, -.050, .655], [.114, .168, .182], rot([1, 0, 0], 24))
HFOOT = Loft([[.248, -.150, .152, .059, .062], [.251, -.100, .094, .074, .054], [.254, -.040, .058, .084, .041]], cap=(.03, .03))
HROOT = np.array([.254, -.070, .054])
HTOES = ((-31, .205), (-1, .250), (29, .215))                 # direction (inwards negative) and length from the middle of the foot
HTOE = [toe(HROOT, a, l, 1.12) for a, l in HTOES]
# a small fourth toe on the inner side points backwards
_d = unit([-.55, -.84, 0])
SPUR = Loft([[*(HROOT + _d * .040 + [0, 0, .030]), .034, .036], [*(HROOT + _d * .085 + [0, 0, .014]), .028, .029], [*(HROOT + _d * .125 + [0, 0, -.008]), .022, .022]], cap=(.02, .018)), HROOT + _d * .125 + [0, 0, -.008], _d
TAILP = np.array([[0, -.22, .775, .138], [0, -.42, .718, .126], [0, -.64, .650, .111], [0, -.90, .602, .095], [0, -1.16, .614, .079], [0, -1.42, .668, .063], [0, -1.66, .714, .049], [0, -1.86, .716, .037], [0, -2.00, .690, .026]])
TAIL = Loft(TAILP, cap=(.05, .014))

WING = batwing.BatWing([.22, .80, 1.080], 15, S=(0, 0), E=(.64, -.28), W=(1.15, .06), digits=[(8, 1.20, -11), (36, 1.14, -9), (68, 1.00, -7)],
                       arm=[(-.026, .034, .038, .048, .034), (.10, .060, .075, .058, .046), (.33, .056, .067, .053, .054), (.62, .051, .061, .048, .049), (.90, .051, .064, .047, .048), (1.12, .047, .057, .043, .044),
                            (1.45, .042, .048, .037, .038), (1.78, .039, .042, .034, .035), (1.97, .043, .043, .036, .036)],
                       edge=[(.180, -.158), (.366, -.250), (.49, -.49), (.74, -.74), (.85, -.70), (1.03, -.68), (1.19, -.73)], ribs=7, finger=(.0215, .0200, .0215, .0130, 0))
# the shoulder runs on into the arm of the wing
STUMP = Loft([[*WING.at(-.12, .024, -.034), .113, .092, .100], [*WING.at(-.03, .020, -.008), .081, .074, .072], [*WING.at(.030, -.003, .000), .068, .060, .050], [*WING.at(.062, -.019, .001), .053, .046, .038]],
             side=(0, -1, 0), cap=(.02, .014))
TOES = HTOE + [SPUR]


def body():
    s = Shape(0.05)
    s.add(TRUNK)
    s.add(BREAST, .10).add(BOSS, .08).add(STUMP, .06)
    s.add(HLEG, .07).add(THIGH, .06).add(HFOOT, .03)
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
            [[0, -.10, .80], [0, .05, .81], [0, .22, .83], [0, .42, .855], [0, .62, .92], [0, .80, 1.02], [0, .900, 1.110], [0, .990, 1.215], [0, 1.080, 1.305], [0, 1.175, 1.368], hp(-.080, -.055)], hp(.20, -.03))
    r.bone('SaddleAnchor', 'Spine_02', ANCHOR, (0, 0, 1), socket=True)
    r.pair('Stirrup', 'Spine_02', STIRRUP, (0, 0, 1), socket=True)
    r.bone('PassengerSnatchAnchor', 'Pelvis', [0, -.22, 1.02], (0, 0, 1), socket=True)
    HEAD.bones(r, 'Neck_05')
    r.pair('Scapula', 'Chest', [.15, .66, 1.00], (.1, .15, -.95))
    r.chain(['RearThigh', 'RearShin', 'RearHock', 'RearPastern'], 'Pelvis', [[.165, -.090, .77], [.254, .035, .500], [.246, -.178, .288], [.247, -.160, .135]], [.250, -.100, .055], pair=True)
    r.pair('RearFoot', 'RearPastern', [.251, -.090, .050])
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
        Tube('hleg', [HLEG, THIGH], ['RearThigh_R', 'RearShin_R', 'RearHock_R', 'RearPastern_R'], soft=.045, joint=.42, width=.62, seam=-90),
        Tube('hfoot', [HFOOT], ['RearPastern_R', 'RearFoot_R'], soft=.020, joint=.4, width=.40, seam=180),
        *[Tube('htoe%d' % i, [TOES[i][0]], ['RearToe%s_R' % names[i]], soft=.012, width=.18, seam=180) for i in range(4)],
        HalfTube('tail', [TAIL], ['Tail_%02d' % (i + 1) for i in range(8)] + ['TailDyn_01'], soft=.040, joint=.5, width=.27),
    ]


FLANK = (-.16, .16), (.40, .70), .70                       # where the front of the thigh stays with the flank: along the body, in height, and how much


def special(V, W, g, rig):
    """The root of the wing follows the arm, the front of the thigh stays with the flank; only what lies below the gap of the mouth follows the jaw."""
    k = (smoothstep(-.05, .11, (V - WING.o) @ WING.ex) * g[:, 0])[:, None]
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
    out.append(spike([.248, -.226, .318], unit([.06, -1, .42]), .105, .023, (0, 0, 1), .22, .65, 4, 2, PLATE_BOX, tag='w:RearShin_R'))
    return out


def solids():
    return HEAD.horns(on_skin) + [HEAD.frill(*FRILL)] + HEAD.teeth() + HEAD.tongue() + HEAD.eyes() + claws()


def bone_of(p):
    """Name of the bone that carries a hard part (+X side)."""
    t = p.tag
    if t.startswith('w:'):
        return t[2:]
    if t[1:5] == 'claw':
        return 'RearToe%s_R' % ('Inner', 'Mid', 'Outer', 'Back')[int(t[-1])]
    return HEAD.carried.get(t, 'Head')


# ---------------------------------------------------------------- colours
INK, LIDS, LID_TONE = (.40, .40, .48), ((0, 0, 0, 0), (0, 0, 0, 0)), ((196, 200, 212), (176, 180, 196))
SPLIT = -.28                                              # the plates of belly and tail meet here
_T, _L = TRUNK.arc[-1], TAIL.arc[-1]
BELLY = scales.Belly(TRUNK, 1, wide=((0, 48), (_T - 1.25, 60), (_T - .85, 67), (_T - .45, 62), (_T, 58)), step=((0, .056), (_T - .95, .074), (_T - .60, .072), (_T - .10, .046), (_T, .042)),
                     vee=((0, .016), (_T - 1.05, .026), (_T - .75, .056), (_T - .35, .044), (_T, .020)), zero=arc_at(TRUNK, SPLIT))
UNDER = scales.Belly(TAIL, -1, wide=((0, 48), (.5, 52), (_L - .25, 46), (_L, 34)), step=((0, .056), (.7, .048), (_L, .030)), vee=((0, .016), (_L, .008)), zero=arc_at(TAIL, SPLIT), down=1)
GUARD = scales.Belly(HLEG, -1, wide=((0, 44), (.42, 50), (.60, 58), (1.0, 66)), step=((0, .074), (.30, .062), (.50, .040), (1.0, .026)), vee=((0, .030), (.35, .022), (.55, .008), (1.0, .004)), zero=.34, down=1, turn=34)


def pale(P):
    """How much a place belongs to the pale inner side of a leg."""
    a, b, _, R, arc, _ = HLEG.local(P)
    a, b = a / R[:, 0], b / np.where(b >= 0, R[:, 1], R[:, 2])
    k = (-.80 * a - .60 * b) / np.maximum(np.hypot(a, b), 1e-6)
    return smoothstep(.45, .80, k) * smoothstep(.13, .19, P[:, 2]) * smoothstep(-.02, .02, TRUNK.dist(P) - HLEG.dist(P))


def zone(P):
    """Colour weights (cream, muzzle, feet, dark blue of the back) of the scales."""
    W = np.zeros((len(P), 4))
    a, b, _, R, arc, _ = TRUNK.local(P)
    top = np.degrees(np.arctan2(np.abs(a) / R[:, 0], b / np.where(b >= 0, R[:, 1], R[:, 2])))
    a, b, _, R, arc, _ = TAIL.local(P)
    top = np.where(P[:, 1] < SPLIT, np.degrees(np.arctan2(np.abs(a) / R[:, 0], -b / np.where(b >= 0, R[:, 1], R[:, 2]))), top)       # this line has its `up` below
    leg = HLEG.dist(P) - np.minimum(TRUNK.dist(P), TAIL.dist(P))
    W[:, 3] = .80 * smoothstep(58, 16, top) * smoothstep(-.02, .03, leg)
    f, u, x = hq(P)
    head = smoothstep(.10, .16, np.linalg.norm(P - hp(.02, 0), axis=1) / HEAD.s - .10)
    W[:, 3] = np.maximum(W[:, 3] * head, .50 * smoothstep(.040, .080, u) * smoothstep(-.16, -.06, f) * (P[:, 1] > 1.1))
    W[:, 2] = smoothstep(.150, .070, P[:, 2]) * (np.abs(P[:, 0]) > .09) * (np.abs(P[:, 1]) < 1.2)
    k = pale(P) * (np.abs(P[:, 0]) > .06)
    W *= 1 - k[:, None]
    W[:, 0] = k
    k = HEAD.chin(P) * (P[:, 1] > 1.10)
    W *= 1 - k[:, None]
    W[:, 1] = k
    return W


def flow(P):
    return scales.flow(P, [(TRUNK, -1, (0, 0, -.10)), (HLEG, 1, (0, 0, 0)), (TAIL, 1, (0, 0, 0)), (STUMP, 1, (0, -.45, 0))], hp(.38, -.03), hp(.10, 0), (.17, .30))


def spacing(P):
    """Distance of the scales: large on neck, shoulders and thighs, small on the face and towards feet and tail."""
    f, u, h = hq(P)
    s = np.full(len(P), .043)
    s = np.where(P[:, 1] < SPLIT, np.interp(-P[:, 1], [.35, 1.0, 1.95], [.043, .034, .018]), s)
    s = np.minimum(s, .0175 + .060 * np.maximum(P[:, 2] - .15, 0) + 9 * (np.abs(P[:, 0]) < .09))
    s = np.minimum(s, .026 + .20 * np.maximum(STUMP.dist(P), 0))
    return np.minimum(s, .0145 + .110 * np.maximum(HEAD.away(P) - .11, 0))


def plates(c, side):
    """Belly plates from the throat to the end of the tail, guards on the front of the legs."""
    y = c.P[:, 1]
    free = c.coarse(lambda Q, _: HEAD.below(Q))
    grey = dict(ink=(.52, .50, .54), side=(.52, .52, .60))
    scales.belly(c, BELLY, (y > SPLIT) & side & free & (c.coarse(lambda Q, _: HEAD.chin(Q)) < .5), **grey)
    scales.belly(c, UNDER, (y <= SPLIT) & side, **grey)
    leg = c.coarse(lambda Q, _: np.where((np.minimum(TRUNK.dist(Q), TAIL.dist(Q)) - np.minimum(HLEG.dist(Q), THIGH.dist(Q)) > .012) & (HLEG.dist(Q) < .05) & (Q[:, 2] > .196), 1.0, 0.0)) > .5
    scales.belly(c, GUARD, leg, weights=(0, 0, 0, 0), tone=.95, ink=(.40, .42, .52), side=(.46, .46, .56))


def paint_body(c, shape, half):
    drake.paint_skin(c, shape, half, HEAD, [t[0] for t in TOES], (HFOOT,), (HLEG, THIGH, HFOOT), (TRUNK, BREAST, TAIL), zone, flow, spacing, plates, INK, (.50, .50, .58), (.42, .42, .50))


def paint_accents(res=1024):
    return scales.horn_sheet(HORN_BOX, PLATE_BOX, CLAW_BOX, res, root=(.66, .64, .65), tip=(1.0, .99, .97), claw_tip=(.66, .64, .65), line=(.50, .47, .48), dark=(.60, .56, .58))


def paint_mane():
    return scales.spike_sheet(SPIKE_BOX, FIN_BOX, HEAD.fin_[2])


def paint_wings():
    skin = dict(warm=1.0, least=.50, gold=.45, vein=(.56, .64, .76))
    return WING.paint(dict(top=dict(skin, glow=.62), low=dict(skin, least=.62, glow=.72), ink=np.array([.27, .30, .40])))


# ---------------------------------------------------------------- saddle and bridle
ANCHOR = np.array([0, .330, 1.080])
STIRRUP = np.array([.330, .306, .652])


def tack(fit):
    from ..saddlery import Saddler
    t = Saddler(fit, ID, (.383, 1.041), .765, style=dict(pad=20), columns=((478, 499.5), (540, 540), (600, 600)), slant=21)
    t.seat()
    t.girth(.280)
    t.stirrups(STIRRUP, .335)
    t.billet(.430, .370)
    # breastplate: from the pad below the wings to a medal on the breast
    side = fit.cast([[0, y, z] for y, z in STRAP[0]], [1, 0, 0])[0]
    b, z = np.radians(STRAP[1]), np.array(STRAP[2])
    front = fit.cast(np.stack([0 * b, 0 * b + .80, z], 1), np.stack([np.sin(b), np.cos(b), 0 * b], 1))[0]
    t.belt('breast', np.vstack([side, front]), .0225, look='edged', rows=12, thick=.0055, scale=.36, middle=(False, True), over=t.saddle.pads, floor=((0.0, .05, .11), (.0185, .0170, .004)))
    t.plate('medal', front[-1] + [0, 0, .004], 'shield', .0047, look='gem')
    names = HEAD.bridle(t, fit, **BRIDLE)
    return t.parts({k: 'breast' for k in ('breast', 'medal')} | names)


# breastplate: places and heights at the side below the wings, then angles (0 = middle of the breast) and heights in front
STRAP = ((.545, .885), (.64, .888), (.75, .893), (.85, .895)), (62, 46, 31, 16, 0), (.890, .865, .836, .806, .782)
BRIDLE = dict(nose=(.206, -.006), cheek=((.202, -.022), (.160, -.022), (.118, -.024), (.080, -.028), (.052, -.034)))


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


def crown():
    """Sharp plates over the brow, in front of the bridle, and a row of broad ones between the horns."""
    out = []
    for f, u, x, l, r in ((.180, .056, .042, .074, .0150), (.143, .074, .060, .084, .0190), (.106, .092, .074, .076, .0205)):
        c, n = on_skin(hp(f, u, x))
        d = hd(-1, .06, .20)
        d = unit(d - n * (d @ n))
        out.append(spike(c - n * .007, unit(d + n * .15), l * HEAD.s, r * HEAD.s, n, .06, 1.5, 4, 2, SPIKE_BOX, 'mane', 'brow'))
    for f, u, l, r in ((.010, .104, .084, .0105), (-.072, .101, .116, .0150), (-.116, .086, .118, .0240)):
        out.append(spike(hp(f, u - .016, 0), hd(-1, .62), l * HEAD.s, r * HEAD.s, HEAD.u, .05, 2.0, 4, 2, SPIKE_BOX, 'mane', 'crown'))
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
    for p in crown():
        p.W = rig.one('Head', len(p.V))
        out += fit.pair(p) if p.tag == 'brow' else [p]
    return out


# ---------------------------------------------------------------- movement
MOVE = dict(
    # resting wings (sheet 07): elbow high, wrist low ahead of the leg, fingers fanned up and back; the rider's place stays free
    fold=dict(E=(.505, .272, 1.410), W=(.575, .180, .830), hand=(-.09, -.80, .58), digits=[(-.12, -.94, .31), (-.09, -.82, .56), (-.05, -.64, .77)],
              arm_n=(.9, .44, .04), fore_n=(.98, .1, 0), hand_n=(.99, 0, 0), digit_n=(.99, 0, 0), sag=-3.5, gather=(.32, .36)),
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
