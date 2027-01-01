"""Tempest Wyvern: blue, two legs and two bat wings (sheets gate_a_ref_04, option DM1 and sheet 07)."""
import numpy as np
from ..shapes import Shape, Loft, Ellipsoid, rot, unit
from ..rig import Rig
from ..skin import HalfTube, Tube
from ..parts import Part, outward
from ..uvpaint import smoothstep
from ..strokes import pen
from .. import batwing, scales, drake, drakeskin, drakelines
from ..drakehead import Head
from ..drake import spike, tile, limb, toe, arc_at, ridge, PLATE_BOX, HORN_BOX, CLAW_BOX, BAND_BOX, JAW_BOX, SPIKE_BOX, TILE_BOX

ID = 'mount_wyvern'
UP = np.array([0, 0, 1.0])

# ---------------------------------------------------------------- head after its own drawing in DM1: slimmer than the dragon's, a long straight bridge down to a square snout, horns and spikes pale
HEAD = Head(
    [0, 1.366, 1.398], nod=14, sheet=((617, 386), (.152, .114, .083)), eye=(.125, .115, .060), r_eye=.053, socket=(.042, .023, .027), sunk=.0165,
    skull=[(-.110, .090, 0, .071, .072, .076), (-.030, .104, 0, .094, .092, .094), (.050, .110, 0, .099, .100, .100), (.105, .108, 0, .092, .102, .078), (.145, .104, 0, .083, .098, .076), (.190, .088, 0, .074, .084, .080),
           (.245, .070, 0, .067, .064, .046), (.300, .062, 0, .064, .054, .036), (.350, .056, 0, .060, .050, .042), (.390, .054, 0, .056, .049, .038), (.418, .054, 0, .050, .048, .036)],
    bridge=[(.120, .156, 0, .060, .052, .06), (.190, .138, 0, .051, .046, .06), (.255, .120, 0, .045, .042, .05), (.320, .110, 0, .042, .040, .05), (.380, .104, 0, .041, .037, .05), (.408, .102, 0, .039, .036, .045)],
    edge=[(.070, .054, .074, .010, .011, .011), (.115, .041, .071, .012, .013, .013), (.155, .029, .069, .014, .015, .015), (.182, .027, .067, .014, .015, .014), (.225, .039, .062, .013, .014, .013), (.265, .048, .058, .013, .014, .013),
          (.310, .040, .0545, .013, .014, .013), (.350, .033, .051, .013, .014, .014), (.400, .045, .046, .012, .013, .013), (.440, .054, .033, .012, .013, .013)],
    brow=[(.243, .127, .038, .013, .009, .012), (.206, .136, .050, .018, .012, .014), (.160, .146, .062, .021, .013, .016), (.110, .151, .073, .022, .014, .018), (.055, .151, .081, .022, .014, .021), (-.010, .160, .084, .025, .020, .028)],
    bone=[(.262, .072, .051, .009, .011, .011), (.205, .070, .067, .013, .014, .014), (.150, .062, .082, .016, .016, .016), (.080, .066, .094, .019, .019, .018), (-.005, .060, .101, .022, .024, .024)],
    pad=[(.13, .052, .070, .016, .018, .018), (.17, .050, .066, .0155, .018, .018), (.21, .050, .061, .014, .016, .016), (.25, .054, .056, .012, .014, .014)],
    cheek=((.010, .050, .061), (.050, .086, .064)), nostril=((.408, .094, .040), (.019, .036, .025)), hook=((.424, .050, 0), (.036, .026, .028)), snout=((.416, .084, 0), (.044, .030, .044)), slit=(.418, .092),
    jaw=[(-.055, -.040, .078, .040, .060), (.010, -.036, .092, .052, .050), (.070, -.024, .088, .070, .058), (.120, -.022, .080, .063, .052), (.160, -.022, .074, .054, .040), (.200, -.018, .068, .053, .036), (.250, -.010, .061, .055, .036),
         (.295, -.010, .055, .051, .029), (.345, -.009, .049, .040, .025), (.386, -.006, .041, .043, .022), (.414, .000, .032, .043, .016)],
    seam=((0, .067, .113, .155, .180, .204, .232, .254, .270, .292, .313, .335, .354, .377, .397, .422, .438, .55), (20, 20, 14, 5.6, 4.2, 5.1, 6.7, 7.2, 7.2, 5.9, 4.6, 3.6, 3.1, 3.8, 4.3, 5.2, 5.5, 5)),
    horns=(([(.062, .118, .058, .027, .027, .028), (.022, .157, .080, .049, .049, .053), (-.030, .182, .098, .052, .053, .054), (-.095, .197, .122, .047, .049, .048), (-.155, .206, .146, .041, .042, .041), (-.215, .2130, .165, .035, .035, .034), (-.270, .2205, .181, .0275, .028, .027),
             (-.318, .2355, .194, .0195, .020, .019), (-.358, .2565, .203, .0105, .0105, .0105), (-.390, .281, .208, 0, 0, 0)], 6),),
    crest=dict(up=((.253, .137, .045), (.239, .153, .049), (.217, .168, .053), (.179, .180, .060), (.137, .181, .072), (.083, .182, .086), (.040, .182, .097), (.010, .182, .104)),
               ridge=((.256, .130, .052), (.236, .140, .067), (.190, .157, .080), (.140, .162, .093), (.090, .160, .104), (.040, .162, .113), (.010, .165, .117)),
               low=((.250, .124, .052), (.222, .119, .065), (.200, .124, .073), (.175, .132, .082), (.140, .136, .092), (.116, .1345, .1015), (.095, .134, .1045), (.060, .138, .109), (.030, .150, .112)),
               plates=((.256, .190, .148), (.202, .146, .106), (.158, .104, .072)), rise=(.020, .006)),
    nose_horn=None, ear=None, fork=((.278, .0235, .0066, .0082, .0100, .0080), (.310, .0245, .0120, .0066, .0078, .0062), (.338, .0285, .0195, .0046, .0052, .0044), (.362, .0350, .0265, 0, 0, 0)),
    # the horn of the cheek with the point of the cheekbone below it, broad points on the forehead; two big spikes at the corner of the jaw, two small ones before them and a pair below the chin
    spikes=[(-.004, .092, .096, .196, .030, (-1, .00, .46), .60), (.030, .056, .104, .092, .019, (-1, .06, .26), .50)],
    crown=(),
    spurs=[(-.006, -.008, .090, .088, .027, (-1, .02, .44), .68), (.022, -.046, .088, .102, .033, (-1, -.32, .38), .66), (.060, -.066, .076, .056, .021, (-.78, -.68, .32), .72), (.100, -.063, .064, .038, .016, (-.68, -.72, .22), .8)],
    chin=([(.384, -.012, .022, .024, .026), (.404, -.030, .015, .015, .020), (.420, -.053, .0048, .0048, .0062)], [(.352, -.022, .018, .020, .021), (.346, -.036, .0115, .0115, .0135), (.337, -.049, .0042, .0042, .0052)]),
    teeth=(((.418, .013, .0062), (.407, .025, .0092), (.387, .016, .0076), (.361, .034, .0106, 1), (.330, .022, .0092), (.307, .019, .0090, 1), (.285, .018, .0086, 1), (.264, .018, .0086), (.242, .022, .0096, 1), (.221, .014, .0076), (.201, .012, .0068)),
           ((.409, .015, .0070), (.394, .020, .0082), (.370, .038, .0114), (.344, .020, .0092), (.322, .019, .0089), (.299, .018, .0087), (.276, .018, .0084), (.253, .017, .0081), (.231, .015, .0076), (.210, .012, .0066))),
    roof=[(.085, .046, .040, .008, .030), (.115, .038, .048, .018, .050), (.155, .028, .047, .034, .050), (.182, .026, .045, .040, .050), (.225, .036, .040, .036, .050), (.265, .043, .036, .032, .050), (.310, .037, .0325, .032, .050),
          (.350, .031, .0290, .036, .050), (.400, .041, .0235, .028, .050), (.424, .046, .0140, .020, .040)],
    floor=[(.075, .042, .046, .020, .012), (.120, .039, .053, .030, .024), (.160, .030, .050, .030, .028), (.200, .033, .045, .030, .030), (.250, .043, .039, .030, .032), (.295, .039, .034, .030, .030), (.345, .029, .029, .030, .026),
           (.386, .035, .022, .030, .024), (.402, .038, .014, .020, .015)], rim=((.115, .406), (.105, .384)), web=((.030, .060, .104), (.068, .065, .060), .0070),
    tongue=[(.085, .016, .028, .014, .014), (.130, .034, .031, .019, .013), (.175, .040, .028, .020, .013), (.225, .036, .0235, .017, .011), (.265, .027, .0185, .0140, .010), (.292, .0235, .0145, .0120, .0088), (.306, .0235, .0070, .0080, .0060)],
    lip=((0, .08, .16, .245, .33, .45), (.078, .078, .068, .056, .049, .033)), lips=(.30, .26, .34),
    plain=True, look=dict(lines=drakelines.WYVERN, gums=(.80, .59, .60), palate=(.66, .44, .47), floor=(.66, .44, .46), throat=(.26, .145, .17), web=(.82, .63, .64), muzzle=(.91, .90, .87), corner=(.044, .052), crown={'rows': ((0, 0), (.56, .030), (1.12, 0)), 'from': .26, 'to': -.12, 'size': ((-.12, .10, .20, .26), (.074, .070, .052, .036))}))
hp, hd, hq = HEAD.hp, HEAD.hd, HEAD.hq

# ---------------------------------------------------------------- body: a deep keel that rises in one curve to breast and throat, a slim waist over the legs
TRUNK = Loft([[0, -.30, .775, .108, .105, .100], [0, -.12, .800, .148, .138, .098], [0, .06, .812, .160, .150, .088], [0, .24, .818, .176, .166, .110], [0, .42, .828, .208, .190, .178],
              [0, .60, .866, .240, .200, .270], [0, .755, .944, .236, .192, .314], [0, .878, 1.050, .190, .170, .262], [0, .972, 1.148, .146, .146, .196], [0, 1.046, 1.236, .120, .130, .148],
              [0, 1.118, 1.318, .108, .124, .126], [0, 1.204, 1.394, .099, .122, .102], [0, 1.280, 1.452, .088, .106, .080]], cap=(.05, .05))
BREAST = Ellipsoid([0, .838, .846], [.174, .180, .206], rot([1, 0, 0], -24))
BOSS = Ellipsoid([.150, .788, 1.050], [.112, .148, .110], rot([1, 0, 0], -14))       # shoulder that the wing grows out of
HROWS = [[.120, -.145, .835, .122, .220, .210], [.205, -.078, .718, .150, .186, .215], [.284, .012, .600, .130, .172, .125], [.306, .076, .495, .100, .112, .085], [.317, -.030, .408, .074, .084, .080],
         [.324, -.150, .330, .054, .065, .060], [.328, -.172, .236, .047, .051, .050], [.330, -.130, .150, .049, .050, .052]]
HLEG = Loft(HROWS, cap=(.08, .03))
UPPER, LOWER = limb(HROWS, 3, (.08, .03))
THIGH = Ellipsoid([.256, -.092, .682], [.124, .156, .205], rot([1, 0, 0], 28))
CALF = Ellipsoid([.303, -.030, .445], [.083, .074, .110], rot([1, 0, 0], -50))          # its head swells inwards and back below the thigh, then it runs thin to the heel (back view of sheet 04)
HEEL = Ellipsoid([.324, -.196, .312], [.054, .046, .052], rot([1, 0, 0], -20))
HFOOT = Loft([[.330, -.102, .136, .058, .060], [.332, -.058, .088, .073, .052], [.334, -.008, .057, .086, .042]], cap=(.03, .03))
HROOT = np.array([.334, -.032, .054])
HTOES = ((-34, .222), (-1, .272), (33, .232))                 # direction (inwards negative) and length from the middle of the foot
HTOE = [toe(HROOT, a, l, 1.16) for a, l in HTOES]
# a small fourth toe on the inner side points backwards
_d = unit([-.50, -.86, 0])
SPUR = Loft([[*(HROOT + _d * .040 + [0, 0, .030]), .034, .036], [*(HROOT + _d * .085 + [0, 0, .014]), .028, .029], [*(HROOT + _d * .125 + [0, 0, -.008]), .022, .022]], cap=(.02, .018)), HROOT + _d * .125 + [0, 0, -.008], _d
TAILP = np.array([[0, -.22, .782, .136], [0, -.42, .726, .123], [0, -.64, .658, .108], [0, -.90, .608, .093], [0, -1.16, .616, .078], [0, -1.42, .666, .063], [0, -1.66, .714, .049], [0, -1.86, .716, .037], [0, -2.00, .690, .026]])
TAIL = Loft(TAILP, cap=(.05, .014))

WING = batwing.BatWing([.224, .785, 1.128], 15, S=(0, 0), E=(.62, -.28), W=(1.17, .08), digits=[(-8, 1.51, 52), (20, 1.26, 40), (46, 1.05, 26), (74, .90, 12)], cuff=True, bow=2.0,
                       arm=[(-.060, .138, .127, .116, .099), (-.042, .110, .110, .097, .084), (.014, .102, .100, .094, .080), (.092, .097, .094, .090, .074), (.33, .087, .095, .080, .075), (.62, .058, .070, .055, .055), (.90, .064, .083, .060, .059), (1.12, .060, .077, .056, .054),
                            (1.45, .049, .057, .045, .044), (1.78, .042, .045, .037, .037), (1.97, .048, .049, .040, .040)], scallop=(.215, .22, .23), thumb=(.12, .80, .34),
                       edge=dict(hole=[(4, .230, -.235), (5, .238, -.335), (5, .195, -.445), (6, .065, -.560)], feet=[(6, .160, .045, .895), (7, .168, -.055, .917)], rise=.016, rim=.0070, arc=((6, .42), (24, .42), (7, 7, 8, 9, None)), bones=[(.05, -.73), (.32, -.60), (.64, -.55), (.99, -.37), (.572, -.444)]), palm=(.160, .052, .023), finger=(.0245, .0215, .0225, .0145, 0), ribs=3, web=(.905, .975, .60, .65))
WING.lay['reach'] = (-.02, .22)                          # the arm rises out of the shoulder in a long curve
TOES = HTOE + [SPUR]


def body():
    s = Shape(0.05)
    s.add(TRUNK)
    s.add(BREAST, .12).add(BOSS, .08)
    s.add(UPPER, .07).add(LOWER, .075).add(THIGH, .06).add(CALF, .065).add(HEEL, .030).add(HFOOT, .03)
    for t, _, _ in TOES:
        s.add(t, .013)
    s.add(TAIL, .07)
    HEAD.add(s)
    return s


def detail(P):
    """Finer triangles in the head and in the toes, and where the outline bends: along the keel, in front of the knee and behind the heel."""
    t = .0295 + np.maximum(P[:, 2] - .075, 0) * .6 + np.maximum(np.abs(P[:, 1] - .06) - .13, 0) * .5       # toes
    w = .046 + np.maximum(np.linalg.norm(P - WING.at(.03, 0), axis=1) - .10, 0) * .6
    a, b, _, R, _, _ = TRUNK.local(P)
    keel = .062 + np.maximum(np.hypot(a, b + R[:, 2]) - .035, 0) * .6
    bend = [.036 + np.maximum(np.linalg.norm(P - q, axis=1) - .050, 0) * .5 for q in ([.306, .180, .500], [.324, -.235, .325])]
    return np.min([HEAD.detail(P), t, w, keel, *bend], 0)


MESH = dict(h0=.012, chord=.0080, lo=.0165, hi=.110, iters=7, pins=[[0, -2.012, .688], *HEAD.pins()] + [p + d * .019 for _, p, d in HTOE] + [SPUR[1] + SPUR[2] * .015], held=HEAD.held())


# ---------------------------------------------------------------- skeleton
def skeleton():
    r = Rig()
    r.bone('Root', None, [0, 0, 0])
    r.chain(['Pelvis', 'Spine_01', 'Spine_02', 'Spine_03', 'Chest', 'Neck_01', 'Neck_02', 'Neck_03', 'Neck_04', 'Neck_05', 'Head'], 'Root',
            [[0, -.10, .81], [0, .05, .82], [0, .22, .84], [0, .42, .875], [0, .62, .945], [0, .785, 1.030], [0, .886, 1.108], [0, .966, 1.192], [0, 1.044, 1.272], [0, 1.124, 1.346], hp(-.028, -.005)], hp(.25, .05))
    r.bone('SaddleAnchor', 'Spine_02', ANCHOR, (0, 0, 1), socket=True)
    r.pair('Stirrup', 'Spine_02', STIRRUP, (0, 0, 1), socket=True)
    r.bone('PassengerSnatchAnchor', 'Pelvis', [0, -.22, 1.02], (0, 0, 1), socket=True)
    HEAD.bones(r, 'Neck_05', rein=(.0500, .0231, .1040))
    r.pair('Scapula', 'Chest', [.15, .66, 1.02], (.1, .15, -.95))
    r.chain(['RearThigh', 'RearShin', 'RearHock', 'RearPastern'], 'Pelvis', [[.178, -.088, .785], [.303, .082, .520], [.323, -.168, .318], [.329, -.146, .165]], [.332, -.072, .062], pair=True)
    r.pair('RearFoot', 'RearPastern', [.333, -.054, .052])
    for n, k in (('Inner', 0), ('Mid', 1), ('Outer', 2)):
        d = HTOE[k][2]
        r.pair('RearToe' + n, 'RearFoot', HTOE[k][1] - d * .085 + [0, 0, .012], d, x=np.cross(d, UP))
    r.pair('RearToeBack', 'RearFoot', SPUR[1] - SPUR[2] * .060 + [0, 0, .014], SPUR[2], x=np.cross(SPUR[2], UP))
    T = [[0, -.27, .772], [0, -.46, .708], [0, -.68, .642], [0, -.92, .602], [0, -1.17, .616], [0, -1.42, .668], [0, -1.64, .711], [0, -1.82, .718]]
    r.chain(['Tail_%02d' % (i + 1) for i in range(8)], 'Pelvis', T, [0, -1.95, .702])
    r.chain(['TailDyn_01', 'TailDyn_02'], 'Tail_08', [[0, -1.95, .702], [0, -2.10, .655]], [0, -2.33, .570])
    WING.add_bones(r)
    return r.finish()


def zones():
    names = ('Inner', 'Mid', 'Outer', 'Back')
    return [
        HalfTube('trunk', [TRUNK, BREAST, BOSS], ['Pelvis', 'Spine_01', 'Spine_02', 'Spine_03', 'Chest'] + ['Neck_0%d' % i for i in range(1, 6)], soft=.030, joint=.5, width=.72),
        *HEAD.zones(),
        Tube('hleg', [HLEG, THIGH, CALF, HEEL], ['RearThigh_R', 'RearShin_R', 'RearHock_R', 'RearPastern_R'], soft=.045, joint=.42, width=.62, seam=-90),
        Tube('hfoot', [HFOOT], ['RearPastern_R', 'RearFoot_R'], soft=.020, joint=.4, width=.40, seam=180),
        *[Tube('htoe%d' % i, [TOES[i][0]], ['RearToe%s_R' % names[i]], soft=.012, width=.18, seam=180) for i in range(4)],
        HalfTube('tail', [TAIL], ['Tail_%02d' % (i + 1) for i in range(8)] + ['TailDyn_01'], soft=.040, joint=.5, width=.27),
    ]


FLANK = (-.16, .16), (.40, .70), .70                       # where the front of the thigh stays with the flank: along the body, in height, and how much


def special(V, W, g, rig):
    """The front of the thigh stays with the flank; only what lies below the gap of the mouth follows the jaw."""
    k = W[:, rig.jidx['RearThigh_R']] * smoothstep(*FLANK[0], V[:, 1]) * smoothstep(*FLANK[1], V[:, 2]) * FLANK[2]
    W[:, rig.jidx['RearThigh_R']] -= k
    W[:, rig.jidx['Spine_01']] += .6 * k
    W[:, rig.jidx['Pelvis']] += .4 * k
    return HEAD.jaw_weights(V, W, rig)


close = HEAD.close
outline = HEAD.ink
on_skin = drake.Hide(body)


# ---------------------------------------------------------------- hard parts
def claws():
    out = []
    for i, (_, p, d) in enumerate(TOES):
        l, r = ((.102, .0225) if i < 3 else (.070, .0175))
        out.append(spike(p + d * .002 + [0, 0, .004], unit(d + [0, 0, .20]), l, r, (0, 0, -1), .52, .92, 5, 3, CLAW_BOX, tag='hclaw%d' % i))
    for p, d, l, r, bone, back in WING.claws(dict(thumb=(.168, .039), tips=(.105, .0172))):
        out.append(spike(p, d, l, r, back, .80 if 'Thumb' in bone else .22, 1.0, *((5, 3) if 'Thumb' in bone else (4, 2)), CLAW_BOX, tag='w:' + bone))
    p, n = on_skin(np.array([.328, -.245, .338]))        # the heel ends in a small pale point (sheet 04)
    out.append(spike(p - n * .010, unit([.08, -.80, .60]), .052, .019, (0, 0, 1), .22, .60, 4, 2, PLATE_BOX, tag='w:RearShin_R+RearHock_R'))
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
LID_BOXES = [(.062, .026), (.062, .040)]                   # patches of the skin's texture for the eyelids


def lid_look(k, v, u):
    return drakeskin.lid_look(k, v, u, BLUE)


#        grey, then what it leaves of the palette's red, green and blue
BLUE = ((.25, .29, .33, .43), (.50, .47, .515, .61), (.72, .63, .67, .73), (.87, .785, .805, .84), (.95, .90, .91, .925), (1.0, 1.0, 1.0, 1.0))
PALE = ((.25, .38, .38, .44), (.55, .66, .655, .70), (.86, .945, .94, .945), (1.0, 1.0, 1.0, 1.0))
SPLIT = -.28                                              # the plates of belly and tail meet here
_T, _L = TRUNK.arc[-1], TAIL.arc[-1]
BELLY = scales.Belly(TRUNK, 1, wide=((0, 33), (.42, 36), (.66, 57), (_T - .95, 60), (_T - .55, 52), (_T - .30, 50), (_T, 54)), step=((0, .056), (_T - 1.0, .076), (_T - .60, .072), (_T - .12, .046), (_T, .042)),
                     vee=((0, .016), (_T - 1.05, .026), (_T - .75, .052), (_T - .35, .042), (_T, .018)), zero=arc_at(TRUNK, SPLIT))
UNDER = scales.Belly(TAIL, -1, wide=((0, 34), (.10, 36), (.32, 50), (.5, 52), (_L - .25, 46), (_L, 34)), step=((0, .056), (.7, .048), (_L, .030)), vee=((0, .016), (_L, .008)), zero=arc_at(TAIL, SPLIT), down=1)


def around(P):
    """Place on a leg: degrees around it from its rear line, + inwards, and the same in metres."""
    C, R = np.vstack([HLEG.C, HFOOT.C])[::-1], np.vstack([HLEG.rad, HFOOT.rad])[::-1]
    x, y, rx, ry = (np.interp(P[:, 2], C[:, 2], c) for c in (C[:, 0], C[:, 1], R[:, 0], R[:, 1:].mean(1)))
    g = np.arctan2((x - P[:, 0]) / rx, (y - P[:, 1]) / ry)
    return np.degrees(g), g * .5 * (rx + ry)


FRONT = (.08, .14, .45, .56, .70, .84), (24, 80, 88, 102, 130, 140)          # where the pale skin of a leg ends in front, in degrees from the rear line, by height


def pale(P, N):
    """How much a place belongs to the pale skin of a leg: the inner side of the thigh, below the thigh the back as well."""
    g, z = around(P)[0], P[:, 2]
    rim = smoothstep(-1.5, 1.5, g - np.interp(z, (.12, .30, .46, .525, .545), (-20, -14, -6, -2, 20))) * smoothstep(-1.5, 1.5, np.interp(z, *FRONT) - g)
    top = np.interp(P[:, 1], (-.12, .02), (.785, .70))                                                       # before the thigh the flank is blue down to the plates
    return rim * smoothstep(-.018, -.004, np.minimum(TRUNK.dist(P), TAIL.dist(P)) - np.minimum(UPPER.dist(P), LOWER.dist(P))) * smoothstep(.01, -.01, z - top) * np.maximum(smoothstep(.30, .08, N[:, 0]), smoothstep(.56, .54, z))          # nothing of it shows from the side


def groin(P, N):
    """The skin between the legs, beside the plates: pale as well."""
    x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
    return smoothstep(.10, .30, -N[:, 2]) * smoothstep(.45, .36, N[:, 0]) * smoothstep(.20, .12, y) * smoothstep(-.48, -.38, y) * smoothstep(0, -.045, x - np.interp(y, (-.06, .08), (.20, .145))) * smoothstep(.80, .77, z)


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
    W[:, 0] = HEAD.under(P)        # the fold of the throat is pale
    W[:, 2] = smoothstep(.150, .070, P[:, 2]) * (np.abs(P[:, 0]) > .09) * (np.abs(P[:, 1]) < 1.2)
    k = HEAD.chin(P) * (P[:, 1] > 1.10)
    W *= 1 - k[:, None]
    W[:, 1] = k
    return W


def flow(P):
    return scales.flow(P, [(TRUNK, -1, (0, 0, -.10)), (HLEG, 1, (0, 0, 0)), (TAIL, 1, (0, 0, 0))], hp(.42, .05), hp(.13, .06), (.15, .28), blend=.045)


def calm(P):
    """How firmly the scales are drawn: on neck, shoulders, thighs and back; the planes between them stay quiet."""
    a, b, _, R, arc, _ = TRUNK.local(P)
    top = np.degrees(np.arctan2(np.abs(a) / R[:, 0], b / np.where(b >= 0, R[:, 1], R[:, 2])))
    k = np.max([smoothstep(.09, .0, s.dist(P)) for s in (THIGH, BOSS)], 0)
    k = np.maximum(k, .85 * smoothstep(-.13, -.04, np.where(P[:, 1] > SPLIT, BELLY.place(P)[4], UNDER.place(P)[4])))        # a clean edge against the plates
    return np.maximum(k, np.maximum(smoothstep(70, 30, top) * (P[:, 1] > SPLIT), np.maximum(smoothstep(.98, 1.12, P[:, 2]), .7 * (P[:, 1] <= SPLIT))))


def spacing(P):
    """Distance of the scales: large on neck, shoulders and thighs, small towards feet and the end of the tail."""
    s = .040 + .014 * smoothstep(.09, -.02, THIGH.dist(P))
    s = np.where((P[:, 1] > .7) & (P[:, 2] > 1.0), np.interp(P[:, 2], [1.0, 1.15, 1.40], [.046, .044, .034]), s)
    s = np.where(P[:, 1] < SPLIT, np.interp(-P[:, 1], [.28, 1.0, 1.95], [.044, .036, .020]), s)
    s = np.minimum(s, .0190 + .062 * np.maximum(P[:, 2] - .15, 0) + 9 * (np.abs(P[:, 0]) < .09))
    return np.minimum(s, .042 + .20 * np.maximum(np.linalg.norm(P - WING.o, axis=1) - .12, 0))


def muscles(P):
    """Greys of the pale skin of the legs, after the front and the back view of sheet 04: grey in the shade, with a lit calf, a lit heel and a lit
    edge along the front of the thigh, each with a firm rim; thin lines under the calf and beside the sinew of the heel."""
    (t, g), z = around(P), P[:, 2]
    low = smoothstep(.545, .525, z)
    spot = lambda g0, z0, a, b, turn=0.0: np.hypot(((g - g0) * np.cos(turn) + (z - z0) * np.sin(turn)) / a, ((z - z0) * np.cos(turn) - (g - g0) * np.sin(turn)) / b)
    heel = spot(.006, .306, .030, .027)
    lit = np.max([smoothstep(1.06, .90, spot(.004, .432, .036, .050, .18)), smoothstep(1.10, .88, spot(.012, .372, .015, .046, -.10)), smoothstep(1.08, .90, heel)], 0) * low
    rim = np.interp(z, *FRONT) - t                                                                          # degrees from the front edge
    lit = np.maximum(lit, smoothstep(20, 15, rim) * smoothstep(.46, .52, z) * smoothstep(.80, .70, z))
    T = .745 - .055 * smoothstep(.40, .10, z) + .155 * lit                                                # stone grey: white ones look like stockings from behind
    T *= 1 - .18 * low * smoothstep(.450, .490, z) * (t < 70)                                            # shade of the thigh on the calf
    T *= 1 - .15 * low * smoothstep(1.0, 1.15, heel) * smoothstep(1.75, 1.25, heel) * (z < .306)          # below the heel
    for line, wide, a in (([(-.040, .418), (-.030, .384), (-.012, .352)], .0024, .34), ([(.046, .420), (.040, .386), (.030, .350)], .0024, .34),
                          ([(-.026, .262), (-.020, .215), (-.024, .165)], .0020, .42), ([(.030, .258), (.024, .212), (.028, .165)], .0020, .42), ([(-.020, .152), (.002, .146), (.024, .153)], .0018, .40)):
        T *= 1 - a * pen(line, g, z, wide, .0014)
    return T * (1 - .17 * pen([(.060, .720), (.078, .640), (.092, .560)], rim * .0024, z, .0016, .0075))  # the muscle on the inner side of the thigh, a soft shade


LOOK = dict(hint=lambda R: .72 - .64 * calm(R), sharp=(1.35, .30), size=(2.08, 1.42), facet=.04, line=.0075)      # the drawing of the scales


def hem(c, half, smooth):
    """The last scales before the pale skin of a leg or the plates of the belly hang over it with their points; without them the blue would end like the hem of trousers."""
    scales.fringe(c, half, spacing, flow, smooth, lambda R: zone(R) * [0, 0, 1, 1], head=HEAD, bold=lambda R: np.maximum(.22 + .78 * calm(R), .9), turn=5, tone=.875, firm=.82, dark=.24, shadow=.007, **dict(LOOK, hint=0.0))


def plated(P, N=None):
    """1 on the plates of throat, belly and tail."""
    t = P[:, 1] <= SPLIT
    rim = np.where(t, UNDER.place(P)[4], BELLY.place(P)[4])
    return smoothstep(-.003, .003, rim) * np.where(t, 1.0, HEAD.below(P) > .5) * (HLEG.dist(P) > np.minimum(TRUNK.dist(P), TAIL.dist(P)) - .010)


def plates(c, side, half):
    """Smooth pale skin on the inner side of the legs, and belly plates from the throat to the end of the tail."""
    y = c.P[:, 1]
    k = c.coarse(lambda Q, N: np.maximum(pale(Q, N), groin(Q, N)))[:, None]
    c.mask[:] = c.mask * (1 - k) + k * [1, 0, 0, 0]
    i = np.flatnonzero(k[:, 0] > .01)
    c.tone[i] = c.tone[i] * (1 - k[i]) + k[i] * muscles(c.P[i])[:, None]
    hem(c, half, pale)
    free = c.coarse(lambda Q, _: HEAD.below(Q))
    grey = dict(ink=(.44, .44, .44), side=(.62, .62, .62))
    side = side & (np.abs(c.P[:, 0]) < np.interp(y, (-.28, .10, .26, .34), (.110, .125, .200, .400)))        # between the legs they stay clear of the thighs
    scales.belly(c, BELLY, (y > SPLIT) & side & (free > .01), fade=free, **grey)
    scales.belly(c, UNDER, (y <= SPLIT) & side, **grey)
    hem(c, half, plated)


def paint_body(c, shape, half):
    drakeskin.paint_skin(c, shape, half, HEAD, [t[0] for t in TOES], (HFOOT,), (HLEG, THIGH, CALF, HEEL, HFOOT), (TRUNK, BREAST, TAIL), zone, flow, spacing, lambda c, side: plates(c, side, half), WING,
                         hip=((HLEG, THIGH), (TRUNK, TAIL)), bold=lambda R: .22 + .78 * calm(R), main=BLUE, pale=PALE, tone=.87, ink=.82, **LOOK)


def paint_accents(res=1024):
    return scales.horn_sheet(HORN_BOX, PLATE_BOX, CLAW_BOX, res, rings=6, wave=.6, firm=.62, root=(.80, .78, .79), low=(.72, .71, .75), tip=(1.0, .99, .97), claw_tip=(.70, .68, .69), line=(.50, .47, .48), dark=(.60, .56, .58),
                             band=BAND_BOX, brow=((.70, .72, .78), (.52, .54, .62)), jaw=(JAW_BOX, (.87, .86, .84), (.80, .80, .80)))         # the brow is as blue as the crest: the second colour of the sheet is its own


def paint_oral():
    return drakeskin.paint_tongue(base=(.82, .58, .58), light=(.93, .72, .70), dark=(.54, .32, .35))


def paint_mane():
    return scales.spike_sheet(SPIKE_BOX, tile=TILE_BOX, arrow=True)


def paint_wings():
    skin = dict(warm=1.0, least=.50, gold=.45, vein=(.56, .64, .76), arm=.86, round=.16, fingers=.97, plates=.25, hue=BLUE)
    return WING.paint(dict(fold=MOVE['fold'], scales=dict(line=.0040, firm=.78), top=dict(skin, glow=.62, rim=.05), low=dict(skin, least=.62, glow=.72, rim=.04), ink=np.array([.27, .30, .40])))


# ---------------------------------------------------------------- saddle and bridle
ANCHOR = np.array([0, .330, 1.080])
STIRRUP = np.array([.330, .406, .518])                  # hangs as far below the seat as on the horses, so that the princess sits as on them
GIRTH = .392                                           # below the stirrup leathers, so that the flap hides its ends
# breastplate: places and heights at the side below the wings, then angles (0 = middle of the breast) and heights in front
# the lower corner of the pad behind the rider is cut away, for the thigh begins there
PAD = ((493, None), (490, 360), (486.5, 372), (484, 385), (482, 400), (482, 413), (486, 429), (495, 439), (508, 443), (531, 443.5), (551, 442), (562, 437.5), (569, 430), (574, 419), (579, 404), (584, 387), (586.5, 371), (585, None))
STRAP = ((.484, .897), (.545, .900), (.64, .905), (.74, .908), (.83, .905)), (62, 46, 31, 16, 0), (.898, .872, .842, .812, .788)


def tack(fit):
    from ..saddlery import Saddler
    t = Saddler(fit, ID, (.383, 1.041), .745, style={'pad': 20, 'pad line': PAD}, columns=((478, 499.5), (540, 540), (600, 600)), slant=21)
    t.seat()
    t.nudge((0, .523, 1.061), (0, -.003, -.007))              # opens the front edge of the seat, which is folded sharply over these withers
    for place, by in (((0, .526, 1.076), (0, -.018, .005)), ((.036, .523, 1.067), (0, -.018, .008)), ((.065, .512, 1.057), (0, -.010, .008))):
        t.nudge(place, by)                                   # and the foot of the pommel, which stands ahead of that edge
    t.girth(GIRTH)
    t.stirrups(STIRRUP, .396)
    # breastplate: from under the flap over the pad and below the wings to a medal on the breast, and from there along the keel to the girth
    side = fit.cast([[0, y, z] for y, z in STRAP[0]], [1, 0, 0])[0]
    b, z = np.radians(STRAP[1]), np.array(STRAP[2])
    front = fit.cast(np.stack([0 * b, 0 * b + .78, z], 1), np.stack([np.sin(b), np.cos(b), 0 * b], 1))[0]
    t.belt('breast', np.vstack([side, front]), ((0.0, .085, 1.0), (.0120, .0225, .0225)), look='edged', rows=13, thick=.0055, scale=.42, middle=(False, True), over=t.saddle.pads, floor=((0.0, .05, .09, .15), (.0100, .0140, .0170, .004)), drawn=dict(buckle=.27, studs=.046))
    t.disc('dee', side[0] + [0, .006, 0], .0125, .0060, 7, look='knob', lift=.0160)       # a golden button holds its end on the flap
    a = np.radians([3, 26, 52, 78])                      # from the breast around to the belly
    below = fit.cast([0, .76, .78], np.stack([0 * a, np.cos(a), -np.sin(a)], 1))[0]
    belly = fit.cast([[0, y, .78] for y in (.70, .60, .50, GIRTH + .02)], [0, 0, -1])[0]
    t.keel('chest', np.vstack([below, belly]), .0160, lift=.0015, scale=.40, ahead=.006)
    t.plate('medal', front[-1] + [0, 0, .004], 'shield', .0047, look='gem')
    names = HEAD.bridle(t, fit, nose=((.124, .054), (.166, .058), (.210, .067), (.252, .086), (.280, .113)), stone=.0033)
    return t.parts({k: 'breast' for k in ('breast', 'medal', 'chest', 'dee')} | names)


def crest(fit):
    """Arrow-shaped plates over the whole back from the nape to the tail: from behind a row of dark chevrons, from the side swept-back points (sheet 04); each one lies over the next.
    Before and behind the saddle, whose place stays free, they grow small."""
    out = []
    arrow = ((-1, .62, -.02), (-.50, .61, .17), (0, 1.16, 1.0), (.50, .61, .17), (1, .62, -.02))               # the sides lie on the next plate, only the ridge stands up as a point
    a0, a1 = TRUNK.arc[-1] - .005, TRUNK.arc[-1] - .690
    above = WING.cover(fit.skin)                              # before the saddle the skin of the wings reaches up to the spine
    neck = [(TRUNK, a, -1, l, h, w) for a, l, h, w in zip(np.linspace(a0, a1, 8), (.150, .154, .158, .160, .158, .152, .142, .126), (.044, .051, .056, .055, .046, .033, .022, .013), (56, 57, 56, 54, 49, 38, 29, 25))]
    back = [(TRUNK, arc_at(TRUNK, y), -1, l, h, w) for y, l, h, w in ((-.040, .130, .013, 29), (-.130, .152, .022, 37))]
    y0 = arc_at(TAIL, -.235)
    tail = [(TAIL, y0 + (TAIL.arc[-1] - .20 - y0) * k ** .94, 1, l, h, w) for k, l, h, w in zip(np.linspace(0, 1, 15), np.linspace(.172, .132, 15), np.linspace(.032, .019, 15), np.linspace(42, 54, 15))]
    for i, (line, arc, sg, l, h, w) in enumerate(neck + back + tail):
        def at(x, q):
            c, t, u, r = ridge(line, arc + sg * q * l)
            a = np.radians(w * x)
            R = line.rad[np.argmin(np.abs(line.arc - arc)), 0]
            return on_skin(c + 1.10 * (u * r * np.cos(a) + np.array([R, 0, 0]) * np.sin(a)))
        out.append(tile(at, h, arrow, first=line is TRUNK and arc in (a0, back[0][1]), mid=.52 if i in (4, 5, 6, 7, 8, 10) else None, above=above))          # around the saddle and over the hips the back isn't even
    return out


def crown():
    """The broad points on the forehead, in the blue of the crest."""
    out = []
    for f, l, h, w in ((.128, .165, .046, .046), (.000, .150, .044, .052)):
        out.append(tile(lambda x, q: on_skin(hp(f - q * l, .240, w * x)), h, ((-1, .60, .0), (-.46, .74, .22), (0, 1.0, 1.0), (.46, .74, .22), (1, .60, .0)), first=True, tag='crown'))
    return out


def spade():
    """Arrow at the end of the tail: four barbs that sweep forward, the outer ones broad, the upper and lower one narrow."""
    a, d = np.array([0, -2.005, .688]), unit([0, -.940, -.340])
    x, u = np.array([1.0, 0, 0]), np.cross([1.0, 0, 0], d)
    V, uv = [a + d * .38], [(.12, .98)]
    barbs = ((x, .092), (u, .060), (-x, .092), (-u, .060))
    for ring, (at, grow, inner) in enumerate(((-.030, 1.0, .026), (.14, .62, .028))):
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
    for p in crest(fit):
        c = p.V[np.argsort(p.uv[:, 1])[:4]].mean(0)
        p.W = np.tile(fit.skin.weights(c[None]), (len(p.V), 1))
        out.append(p)
    p = spade()
    p.W = rig.along(p.V, names, .06, [0, -2.33, .570])
    out.append(p)
    for p in crown():
        p.W = rig.one('Head', len(p.V))
        out.append(p)
    return out


# ---------------------------------------------------------------- movement
REST_N = (-.876, -.482, .12)                          # where the upper side of the resting hand looks: to the body and back
REST = batwing.fan(REST_N, (20, 8, 26, 45, 66))        # palm and fingers: how far they hang below the horizontal
MOVE = dict(
    # resting wings (sheet 04): the arm rises beside the princess, the wrist with its claw is the highest point, the fingers open outwards and hang in a bow like the ribs of an umbrella
    fold=dict(E=(.640, .245, 1.495), W=(.765, .035, 2.030), hand=REST[0], digits=REST[1:], arm_n=(-.72, -.56, .16), fore_n=(-.80, -.58, .0), hand_n=REST_N, digit_n=REST_N, sag=-3.5, gather=(1.06, 1.06, 1.06), thumb=(.10, .45, .85)),
    # in the dive the fingers close to an arrow beside the princess
    stoop=dict(E=(.68, .31, 1.27), W=(.729, .960, 1.346), hand=(-.02, -.985, .17), digits=[(-.02, -.96, .27), (-.04, -.985, .13), (-.06, -.998, -.01), (-.08, -.99, -.13)],
               arm_n=(.53, .69, .49), fore_n=(-.45, .10, .89), hand_n=(-.62, .12, .77), digit_n=(-.62, .12, .77), sag=-4.0),
    beat=dict(up=(40, 8, -30, -18, 14, 36), back=(2, -4, -10, 4, 10, 8), twist=(-2, -12, -6, 8, 14, 6), elbow=(4, 0, 6, 38, 50, 22), wrist=(4, 0, 10, 56, 74, 30), close=(0, -.05, .05, .50, .74, .25),
              bend=(4, 6, 0, -8, -6, 2), hand=(16, 10, -8, -14, -14, 2), flex=(2, 24, 12, -12, -16, -6), slot=(0,) * 6, wash=(-4, 8, 5, -4, -8, -6)),
    height=1.40, fast_height=1.30, heave=.055, pivot=(0, .33, .85),
    ears=5.0, wind=.6, neck=tuple('Neck_0%d' % i for i in range(1, 6)), neck_slow=(-8, -6, -3, 1, 5), neck_fast=(-17, -13, -8, 0, 9), neck_call=(4, 4, 2, 0, -2),
    tail=tuple('Tail_%02d' % (i + 1) for i in range(8)), tail_slow=(-22, -21, -17, -11, -5, 1, 5, 8), tail_fast=(-9, -9, -8, -6, -4, -2, 1, 3), tail_wave=(8, 13),
    # no forelegs; the legs hang relaxed in slow flight and trail in fast flight
    front=(), rear_slow=(14, -60, -30, -22), rear_fast=(-34, -88, -86, -90), rear_call=(46, -18, 30, 26), rear_foot=('RearFoot', 35.0, -60.0), curl=(30, 38), grip=.88,
    toes=[('RearToe' + n, np.cross(k, UP)) for n, k in zip(('Inner', 'Mid', 'Outer', 'Back'), [t[2] for t in TOES])])

WING.move = MOVE


def motions(rig):
    from ..flight import Flyer
    f = Flyer(rig, WING, MOVE)
    f.clips()
    return f.motions
