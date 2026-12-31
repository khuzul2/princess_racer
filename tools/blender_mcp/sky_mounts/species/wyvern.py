"""Tempest Wyvern: blue, two legs and two bat wings (sheets gate_a_ref_04, option DM1 and sheet 07)."""
import numpy as np
from ..shapes import Shape, Loft, Ellipsoid, rot, unit
from ..rig import Rig
from ..skin import HalfTube, Tube
from ..parts import Part, outward
from ..uvpaint import smoothstep
from .. import batwing, scales, drake, drakeskin
from ..drakehead import Head
from ..drake import spike, toe, arc_at, ridge, PLATE_BOX, HORN_BOX, CLAW_BOX, SPIKE_BOX

ID = 'mount_wyvern'
UP = np.array([0, 0, 1.0])

# ---------------------------------------------------------------- head: slimmer than the dragon's, a straight bridge down to a square snout, pale horns and jaw spikes
HEAD = Head(
    [0, 1.366, 1.398], nod=14, bite=4.5, eye=(.150, .099, .0725), r_eye=.0435, gaze=(.70, .70, .02), socket=(.049, .033, .028),
    skull=[(-.100, .080, 0, .072, .066, .072), (-.028, .094, 0, .094, .076, .090), (.048, .094, 0, .100, .080, .094), (.122, .084, 0, .086, .072, .088), (.185, .067, 0, .071, .058, .081), (.250, .050, 0, .065, .048, .055),
           (.318, .043, 0, .061, .042, .056), (.382, .040, 0, .058, .040, .056), (.430, .038, 0, .050, .038, .052)],
    bridge=[(.110, .121, 0, .058, .042, .05), (.185, .104, 0, .049, .035, .05), (.255, .089, 0, .044, .030, .045), (.325, .081, 0, .043, .027, .045), (.390, .078, 0, .043, .026, .045), (.430, .072, 0, .038, .023, .04)],
    brow=[(.256, .094, .050, .018, .011, .012), (.207, .118, .070, .028, .014, .015), (.142, .138, .088, .036, .017, .019), (.070, .152, .098, .036, .020, .024), (-.018, .156, .096, .031, .022, .030)],
    bone=[(.248, .057, .052, .010, .011, .011), (.168, .051, .073, .014, .013, .013), (.080, .046, .092, .017, .016, .016), (-.010, .041, .101, .021, .022, .021)],
    cheek=((.008, .035, .061), (.048, .080, .062)), nostril=((.400, .076, .033), (.024, .044, .023)), slit=(.413, .080), hook=((.444, .020, 0), (.036, .026, .033)),
    jaw=[(-.052, -.036, .077, .035, .058), (.015, -.048, .090, .045, .062), (.085, -.053, .083, .048, .056), (.158, -.047, .068, .045, .048), (.232, -.042, .056, .045, .046), (.305, -.041, .049, .042, .046), (.370, -.043, .044, .042, .050),
         (.420, -.043, .038, .040, .050)],
    horns=(([(.030, .148, .080, .042, .041, .041), (-.022, .170, .097, .043, .042, .042), (-.095, .188, .118, .037, .036, .036), (-.175, .208, .140, .029, .029, .029), (-.250, .238, .156, .021, .021, .021), (-.318, .284, .162, .012, .012, .012),
             (-.370, .346, .160, 0, 0, 0)], 6),),
    plates=(), nose_horn=None,
    # pale spikes behind the cheek where the dragon has its ear, more on the corner of the jaw and two below the chin
    spikes=[(-.012, .054, .088, .200, .030, (-1, .24, .42)), (-.002, .006, .090, .165, .028, (-1, -.04, .46))],
    crown=[], spurs=[(.004, -.030, .082, .088, .024, (-1, -.10, .42)), (.014, -.072, .082, .100, .025, (-1, -.46, .36)), (.060, -.094, .070, .054, .016, (-1, -.62, .26)), (.112, -.094, .058, .034, .012, (-1, -.90, .2)),
                     (.346, -.088, .019, .028, .012, (-.55, -1, .15)), (.392, -.086, 0, .046, .018, (-.45, -1, 0))],
    teeth=(((.408, .027, .036, .0100), (.352, .046, .052, .0125), (.300, .050, .018, .0078), (.262, .053, .024, .0088), (.222, .057, .016, .0076), (.182, .062, .014, .0072)),
           ((.392, .024, .026, .0088), (.342, .034, .040, .0110), (.290, .040, .016, .0074), (.242, .045, .018, .0076), (.195, .051, .014, .0070))),
    tongue=[(.050, -.010, .044, .014, .013), (.160, -.002, .046, .016, .013), (.265, .001, .037, .014, .010), (.335, .002, .025, .010, .008), (.368, .006, .017, .008, .007)], fork=.050, ear=None,
    lip=((0, .08, .16, .245, .33, .44), (.074, .072, .062, .052, .048, .036)), lips=(.30, .26, .34), rim=dict(wide=(1.16, 1.03), dark=.62, rim=(.18, .16, .22), shade=(.50, .50, .60)),
    look=dict(crown=((-.1, .05, .15, .22, .30), (.134, .143, .148, .140, .130)), crown_end=.235, diamond=.034, folds=((.300, .30), (.262, .34)),
              creases=((((.200, .088, .058), (.245, .066, .062), (.300, .056, .062), (.350, .052, .061)), .50, .0034), (((.070, .062, .102), (.120, .046, .094), (.180, .042, .082), (.235, .038, .070)), .34, .0038))))
BROWS = [(.262, .098, .053, .088, .024, .016), (.212, .124, .073, .098, .027, .017), (.152, .145, .091, .102, .028, .017), (.086, .159, .102, .074, .026, .015)]       # angular plates along the edge of the brow, blue like the crest
hp, hd, hq = HEAD.hp, HEAD.hd, HEAD.hq

# ---------------------------------------------------------------- body: a deep keel that rises in one curve to breast and throat, a slim waist over the legs
TRUNK = Loft([[0, -.30, .775, .108, .105, .108], [0, -.12, .800, .150, .138, .134], [0, .06, .812, .166, .150, .142], [0, .24, .818, .184, .166, .168], [0, .42, .828, .212, .190, .212],
              [0, .60, .866, .238, .200, .262], [0, .755, .944, .232, .192, .292], [0, .878, 1.050, .190, .170, .250], [0, .972, 1.148, .150, .146, .196], [0, 1.046, 1.236, .124, .130, .158],
              [0, 1.118, 1.318, .111, .124, .138], [0, 1.204, 1.394, .101, .122, .106], [0, 1.280, 1.452, .088, .106, .080]], cap=(.05, .05))
BREAST = Ellipsoid([0, .846, .872], [.172, .168, .200], rot([1, 0, 0], -20))
BOSS = Ellipsoid([.144, .786, 1.026], [.106, .144, .106], rot([1, 0, 0], -14))       # shoulder that the wing grows out of
HLEG = Loft([[.120, -.130, .835, .122, .220, .210], [.205, -.065, .720, .150, .215, .212], [.284, .055, .592, .130, .152, .148], [.306, .078, .495, .102, .112, .106], [.316, -.030, .408, .080, .084, .090],
             [.323, -.162, .328, .061, .067, .076], [.327, -.176, .236, .050, .052, .056], [.330, -.130, .150, .049, .050, .053]], cap=(.08, .03))
THIGH = Ellipsoid([.256, -.022, .682], [.124, .182, .205], rot([1, 0, 0], 28))
CALF = Ellipsoid([.314, .008, .452], [.078, .092, .102], rot([1, 0, 0], -48))
HFOOT = Loft([[.330, -.102, .136, .058, .060], [.332, -.058, .088, .073, .052], [.334, -.008, .057, .086, .042]], cap=(.03, .03))
HROOT = np.array([.334, -.032, .054])
HTOES = ((-34, .222), (-1, .272), (33, .232))                 # direction (inwards negative) and length from the middle of the foot
HTOE = [toe(HROOT, a, l, 1.16) for a, l in HTOES]
# a small fourth toe on the inner side points backwards
_d = unit([-.50, -.86, 0])
SPUR = Loft([[*(HROOT + _d * .040 + [0, 0, .030]), .034, .036], [*(HROOT + _d * .085 + [0, 0, .014]), .028, .029], [*(HROOT + _d * .125 + [0, 0, -.008]), .022, .022]], cap=(.02, .018)), HROOT + _d * .125 + [0, 0, -.008], _d
TAILP = np.array([[0, -.22, .782, .136], [0, -.42, .726, .123], [0, -.64, .658, .108], [0, -.90, .608, .093], [0, -1.16, .616, .078], [0, -1.42, .666, .063], [0, -1.66, .714, .049], [0, -1.86, .716, .037], [0, -2.00, .690, .026]])
TAIL = Loft(TAILP, cap=(.05, .014))

WING = batwing.BatWing([.224, .785, 1.128], 15, S=(0, 0), E=(.62, -.28), W=(1.17, .08), digits=[(-8, 1.36, 52), (20, 1.24, 40), (46, 1.04, 26), (74, .90, 12)],
                       arm=[(-.026, .054, .060, .059, .049), (.078, .078, .080, .075, .063), (.33, .074, .092, .068, .067), (.62, .060, .072, .056, .056), (.90, .066, .084, .061, .060), (1.12, .062, .078, .057, .056),
                            (1.45, .050, .058, .046, .045), (1.78, .043, .046, .038, .039), (1.97, .049, .050, .041, .041)],
                       edge=[(.195, -.225), (.330, -.375), (.47, -.55), (.74, -.73), (.85, -.69), (1.03, -.67), (1.20, -.72)], palm=(.160, .052, .023), finger=(.0245, .0215, .0225, .0145, 0), ribs=5)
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
    t = .0295 + np.maximum(P[:, 2] - .075, 0) * .6 + np.maximum(np.abs(P[:, 1] - .06) - .13, 0) * .5       # toes
    w = .046 + np.maximum(np.linalg.norm(P - WING.at(.03, 0), axis=1) - .10, 0) * .6
    return np.min([HEAD.detail(P), t, w], 0)


MESH = dict(h0=.012, chord=.0080, lo=.0165, hi=.110, iters=7, pins=[[0, -2.012, .688]] + [p + d * .019 for _, p, d in HTOE] + [SPUR[1] + SPUR[2] * .015])


# ---------------------------------------------------------------- skeleton
def skeleton():
    r = Rig()
    r.bone('Root', None, [0, 0, 0])
    r.chain(['Pelvis', 'Spine_01', 'Spine_02', 'Spine_03', 'Chest', 'Neck_01', 'Neck_02', 'Neck_03', 'Neck_04', 'Neck_05', 'Head'], 'Root',
            [[0, -.10, .81], [0, .05, .82], [0, .22, .84], [0, .42, .875], [0, .62, .945], [0, .785, 1.030], [0, .886, 1.108], [0, .966, 1.192], [0, 1.044, 1.272], [0, 1.124, 1.346], hp(-.028, -.005)], hp(.25, .05))
    r.bone('SaddleAnchor', 'Spine_02', ANCHOR, (0, 0, 1), socket=True)
    r.pair('Stirrup', 'Spine_02', STIRRUP, (0, 0, 1), socket=True)
    r.bone('PassengerSnatchAnchor', 'Pelvis', [0, -.22, 1.02], (0, 0, 1), socket=True)
    HEAD.bones(r, 'Neck_05')
    r.pair('Scapula', 'Chest', [.15, .66, 1.02], (.1, .15, -.95))
    r.chain(['RearThigh', 'RearShin', 'RearHock', 'RearPastern'], 'Pelvis', [[.178, -.088, .785], [.303, .082, .520], [.323, -.168, .318], [.329, -.146, .165]], [.332, -.072, .062], pair=True)
    r.pair('RearFoot', 'RearPastern', [.333, -.054, .052])
    for n, k in (('Inner', 0), ('Mid', 1), ('Outer', 2)):
        d = HTOE[k][2]
        r.pair('RearToe' + n, 'RearFoot', HTOE[k][1] - d * .085 + [0, 0, .012], d, x=np.cross(d, UP))
    r.pair('RearToeBack', 'RearFoot', SPUR[1] - SPUR[2] * .060 + [0, 0, .014], SPUR[2], x=np.cross(SPUR[2], UP))
    T = [[0, -.27, .772], [0, -.46, .708], [0, -.68, .642], [0, -.92, .602], [0, -1.17, .616], [0, -1.42, .668], [0, -1.64, .711], [0, -1.82, .718]]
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
        l, r = ((.102, .0225) if i < 3 else (.070, .0175))
        out.append(spike(p + d * .002 + [0, 0, .004], unit(d + [0, 0, .20]), l, r, (0, 0, -1), .52, .92, 5, 3, CLAW_BOX, tag='hclaw%d' % i))
    for p, d, l, r, bone, back in WING.claws(dict(thumb=(.170, .032), tips=(.130, .0165))):
        out.append(spike(p, d, l, r, back, .34 if 'Thumb' in bone else .26, 1.0, *((5, 3) if 'Thumb' in bone else (4, 2)), CLAW_BOX, tag='w:' + bone))
    p, n = on_skin(np.array([.330, -.245, .345]))        # a pale spur on the hock
    out.append(spike(p - n * .010, unit([.08, -1, .30]), .085, .026, (0, 0, 1), .22, .60, 4, 2, PLATE_BOX, tag='w:RearShin_R+RearHock_R'))
    return out


def solids():
    return HEAD.horns(on_skin) + HEAD.teeth(on_skin) + HEAD.tongue() + HEAD.eyes() + claws()


def bone_of(p):
    """Name of the bone that carries a hard part (+X side)."""
    t = p.tag
    if t.startswith('w:'):                                # a spur over a joint follows both bones, like the skin below it
        return tuple(t[2:].split('+')) if '+' in t else t[2:]
    if t[1:5] == 'claw':
        return 'RearToe%s_R' % ('Inner', 'Mid', 'Outer', 'Back')[int(t[-1])]
    return HEAD.carried.get(t, 'Head')


# ---------------------------------------------------------------- colours
LIDS, LID_TONE, LID_RIM = ((0, 0, 0, 0), (0, 0, 0, 0)), ((186, 194, 208), (200, 206, 216)), (.16, .24)
#        grey, then what it leaves of the palette's red, green and blue
BLUE = ((.25, .29, .33, .43), (.50, .47, .515, .61), (.72, .63, .67, .73), (.87, .785, .805, .84), (.95, .90, .91, .925), (1.0, 1.0, 1.0, 1.0))
PALE = ((.25, .38, .38, .44), (.55, .66, .655, .70), (.86, .945, .94, .945), (1.0, 1.0, 1.0, 1.0))
SPLIT = -.28                                              # the plates of belly and tail meet here
_T, _L = TRUNK.arc[-1], TAIL.arc[-1]
BELLY = scales.Belly(TRUNK, 1, wide=((0, 50), (_T - 1.30, 58), (_T - .95, 60), (_T - .55, 52), (_T - .30, 50), (_T, 54)), step=((0, .056), (_T - 1.0, .076), (_T - .60, .072), (_T - .12, .046), (_T, .042)),
                     vee=((0, .016), (_T - 1.05, .026), (_T - .75, .052), (_T - .35, .042), (_T, .018)), zero=arc_at(TRUNK, SPLIT))
UNDER = scales.Belly(TAIL, -1, wide=((0, 50), (.5, 52), (_L - .25, 46), (_L, 34)), step=((0, .056), (.7, .048), (_L, .030)), vee=((0, .016), (_L, .008)), zero=arc_at(TAIL, SPLIT), down=1)


def pale(P):
    """How much a place belongs to the pale inner side of a leg."""
    a, b, _, R, arc, _ = HLEG.local(P)
    a, b = a / R[:, 0], b / np.where(b >= 0, R[:, 1], R[:, 2])
    k = (-.97 * a - .24 * b) / np.maximum(np.hypot(a, b), 1e-6)
    return smoothstep(.56, .86, k) * smoothstep(.17, .25, P[:, 2]) * smoothstep(-.02, .03, TRUNK.dist(P) - HLEG.dist(P))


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
    W[:, 3] *= 1 - smoothstep(-.02, .06, f) * smoothstep(1.26, 1.34, P[:, 2])
    W[:, 0] = HEAD.under(P) * (np.abs(P[:, 0]) < .07)        # the fold of the throat is pale
    W[:, 2] = smoothstep(.150, .070, P[:, 2]) * (np.abs(P[:, 0]) > .09) * (np.abs(P[:, 1]) < 1.2)
    k = pale(P) * (np.abs(P[:, 0]) > .06)
    W *= 1 - k[:, None]
    W[:, 0] += k
    k = HEAD.chin(P) * (P[:, 1] > 1.10)
    W *= 1 - k[:, None]
    W[:, 1] = k
    return W


def flow(P):
    return scales.flow(P, [(TRUNK, -1, (0, 0, -.10)), (HLEG, 1, (0, 0, 0)), (TAIL, 1, (0, 0, 0)), (STUMP, 1, (0, -.45, 0))], hp(.42, .05), hp(.13, .06), (.15, .28), blend=.045)


def calm(P):
    """How firmly the scales are drawn: on neck, shoulders, thighs and back; the planes between them stay quiet."""
    a, b, _, R, arc, _ = TRUNK.local(P)
    top = np.degrees(np.arctan2(np.abs(a) / R[:, 0], b / np.where(b >= 0, R[:, 1], R[:, 2])))
    k = np.max([smoothstep(.09, .0, s.dist(P)) for s in (THIGH, BOSS)], 0)
    return np.maximum(k, np.maximum(smoothstep(70, 30, top) * (P[:, 1] > SPLIT), np.maximum(smoothstep(.98, 1.12, P[:, 2]), .7 * (P[:, 1] <= SPLIT))))


def spacing(P):
    """Distance of the scales: large on neck, shoulders and thighs, small towards feet and the end of the tail."""
    s = .040 + .014 * smoothstep(.09, -.02, THIGH.dist(P))
    s = np.where((P[:, 1] > .7) & (P[:, 2] > 1.0), np.interp(P[:, 2], [1.0, 1.15, 1.40], [.046, .044, .034]), s)
    s = np.where(P[:, 1] < SPLIT, np.interp(-P[:, 1], [.28, 1.0, 1.95], [.044, .036, .020]), s)
    s = np.minimum(s, .0190 + .062 * np.maximum(P[:, 2] - .15, 0) + 9 * (np.abs(P[:, 0]) < .09))
    return np.minimum(s, .040 + .20 * np.maximum(STUMP.dist(P), 0))


def plates(c, side):
    """Belly plates from the throat to the end of the tail."""
    y = c.P[:, 1]
    free = c.coarse(lambda Q, _: HEAD.below(Q))
    grey = dict(ink=(.44, .44, .44), side=(.62, .62, .62))
    scales.belly(c, BELLY, (y > SPLIT) & side & free, **grey)
    scales.belly(c, UNDER, (y <= SPLIT) & side, **grey)


def paint_body(c, shape, half):
    drakeskin.paint_skin(c, shape, half, HEAD, [t[0] for t in TOES], (HFOOT,), (HLEG, THIGH, CALF, HFOOT), (TRUNK, BREAST, TAIL), zone, flow, spacing, plates,
                         bold=lambda R: .22 + .78 * calm(R), hint=lambda R: .72 - .64 * calm(R), main=BLUE, pale=PALE, sharp=(1.35, .30), size=(2.08, 1.42))


def paint_accents(res=1024):
    return scales.horn_sheet(HORN_BOX, PLATE_BOX, CLAW_BOX, res, rings=9, wave=.10, firm=.55, root=(.70, .68, .69), tip=(1.0, .99, .97), claw_tip=(.66, .64, .65), line=(.50, .47, .48), dark=(.60, .56, .58))


def paint_mane():
    return scales.spike_sheet(SPIKE_BOX)


def paint_wings():
    skin = dict(warm=1.0, least=.50, gold=.45, vein=(.56, .64, .76), arm=.92, round=.24, lines=.50, hue=BLUE)
    return WING.paint(dict(top=dict(skin, glow=.62, rim=.05), low=dict(skin, least=.62, glow=.72, rim=.04), ink=np.array([.27, .30, .40])))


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
    t.nudge((0, .523, 1.061), (0, -.003, -.007))              # opens the front edge of the seat, which is folded sharply over these withers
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
    t.keel('chest', np.vstack([below, belly]), .0160, lift=.0015, scale=.40, ahead=.006)
    t.plate('medal', front[-1] + [0, 0, .004], 'shield', .0047, look='gem')
    names = HEAD.bridle(t, fit, cheek=((.080, .030), (.066, .060), (.040, .082), (.004, .092), (-.030, .103), (-.060, .122)), poll=((.070, 0), (.036, 0), (0, 0)),
                        nose=((.099, .018), (.150, .028), (.204, .044), (.248, .068), (.274, .096)), bridge=.290, band=((.128, 0), (.121, .020), (.112, .040), (.104, .058)), stone=.0033)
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
    for f, u, l, r, lean in ((.040, .150, .088, .0118, .60), (-.022, .154, .116, .0150, .74), (-.126, .127, .126, .0230, .56)):      # the strap behind the horns runs below the second one
        out.append(spike(hp(f, u, 0), hd(-1, lean), l, r, HEAD.u, .05, 2.0, 4, 2, SPIKE_BOX, 'mane', 'crown'))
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
REST_N = (-.876, -.482, .12)                          # where the upper side of the resting hand looks: to the body and back
REST = batwing.fan(REST_N, (20, 8, 26, 45, 66))        # palm and fingers: how far they hang below the horizontal
MOVE = dict(
    # resting wings (sheet 04): the arm rises beside the princess, the wrist with its claw is the highest point, the fingers open outwards and hang in a bow like the ribs of an umbrella
    fold=dict(E=(.631, .261, 1.276), W=(.723, .078, 1.900), hand=REST[0], digits=REST[1:], arm_n=(-.45, -.10, .8), fore_n=(-.86, -.35, .10), hand_n=REST_N, digit_n=REST_N, sag=-3.5, gather=(.90, .90), thumb=(.10, .45, .85)),
    # in the dive the fingers close to an arrow beside the princess
    stoop=dict(E=(.68, .31, 1.27), W=(.729, .960, 1.346), hand=(-.02, -.985, .17), digits=[(-.02, -.96, .27), (-.04, -.985, .13), (-.06, -.998, -.01), (-.08, -.99, -.13)],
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
